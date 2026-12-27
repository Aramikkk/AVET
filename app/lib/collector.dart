import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:avet/core/control.dart';
import 'package:avet/data/flows.dart';
import 'package:avet/data/history.dart';
import 'package:avet/state/broken.dart';
import 'package:avet/state/slow_auto.dart';
import 'package:avet/state/collector_pace.dart';
import 'package:avet/state/engine.dart' show Engine, RuleSettings;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The statistics while the app is closed (or out of sight): the VPN service starts this on a Flutter engine of its own
/// and it keeps the session's picture as the screen does: the time since the start, the ping answers, the connections'
/// flows and the history of the traffic and the ping. It hands over to the screen when that comes back (the service asks
/// it to [flush], then stops it), and the screen takes the files up where this left them.
@pragma('vm:entry-point')
Future<void> collectorMain(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final collector = _Collector(args.isEmpty ? '' : args.first);
  const MethodChannel('avet/collector').setMethodCallHandler((call) async {
    if (call.method == 'flush') {
      collector.stop();
    }
    if (call.method == 'screen') collector.screen(call.arguments == true);
    return true;
  });
  await collector.run();
}

class _Collector {
  _Collector(this.dir);

  final String dir;
  Control? _control;
  final _pace = CollectorPace();
  String _secret = '';
  final flows = FlowTracker();
  late final HistoryStore history = HistoryStore(File('$dir/history.json'))
    ..load();
  DateTime since = DateTime.now();
  List<int?> pings = [];
  RuleSettings rules = const RuleSettings();
  bool _stopped = false;
  final _slowAuto = SlowAuto();
  String? _lastSlowSource;
  bool _probing = false;
  bool _asking = false;
  bool _answered = false;
  HttpClient? _probeClient;
  String _probeUrl = '';
  bool _probeWarm = true;
  String? _lastActiveTag;
  StreamSubscription<({int up, int down})>? _traffic;
  Timer? _trafficRetry;
  final List<Timer> _timers = [];

  /// the probes lost in a row, and when Auto was last made to look again because of them
  int _lostInRow = 0;
  DateTime _rescuedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// the looks Auto was made to take for the same silent server: after two it is left (as the screen does, see
  /// Engine._leaveSilent); the servers left, and when
  int _rescues = 0;
  String? _rescuedFrom;
  final Map<String, DateTime> _bad = {};

  // what the probes did since the last line of the diagnostic log
  int _probes = 0, _lost = 0, _sum = 0, _max = 0;
  DateTime _noted = DateTime.now();

  String? _runningSecret() {
    for (final name in const ['resume.json', 'last_start.json']) {
      try {
        final f = File('$dir/$name');
        if (!f.existsSync()) continue;
        final s = (jsonDecode(f.readAsStringSync()) as Map)['secret'];
        if (s is String && s.isNotEmpty) return s;
      } catch (_) {}
    }
    return null;
  }

  Future<void> run() async {
    final secret = _runningSecret();
    _say('up dir=$dir secret=${secret != null}');
    if (secret == null) return;
    _secret = secret;
    _control = Control(secret);
    try {
      rules = RuleSettings.fromJson(
        jsonDecode(File('$dir/rules.json').readAsStringSync()) as Map,
      );
    } catch (_) {}
    _loadSession();
    _watchTraffic();
    // (started with the screen already off: the service tells only of changes)
    try {
      final on = await const MethodChannel(
        'avet/collector',
      ).invokeMethod<bool>('screenOn');
      if (on == false) _pace.screen(false);
    } catch (_) {}
    _timers.addAll([
      Timer.periodic(
        const Duration(seconds: 2),
        (_) => unawaited(_connections()),
      ),
      Timer.periodic(const Duration(seconds: 3), (_) => unawaited(_probeOnce())),
      Timer.periodic(const Duration(seconds: 10), (_) => save()),
      Timer.periodic(const Duration(minutes: 5), (_) => _note()),
      Timer(const Duration(seconds: 30), _note),
    ]);
  }

  void stop() {
    if (_stopped) return;
    _stopped = true;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    _trafficRetry?.cancel();
    _trafficRetry = null;
    final sub = _traffic;
    _traffic = null;
    if (sub != null) unawaited(sub.cancel());
    _probeClient?.close(force: true);
    _probeClient = null;
    save(force: true);
  }

  void _loadSession() {
    try {
      final f = File('$dir/session.json');
      if (!f.existsSync()) return;
      final j = jsonDecode(f.readAsStringSync()) as Map;
      if (j['secret'] != _secret) return;
      since = DateTime.fromMillisecondsSinceEpoch((j['since'] as num).toInt());
      pings = [
        for (final p in (j['pings'] as List? ?? const []))
          p == null ? null : (p as num).toInt(),
      ];
      flows.restore((j['flows'] as Map?) ?? const {});
      _answered = pings.any((p) => p != null);
    } catch (_) {
      flows.reset();
    }
  }

  /// The screen went off (the rounds are made rarely) or came on (at their usual pace, the first ping at once).
  void screen(bool on) {
    _pace.screen(on);
    _slowAuto.reset();
    if (!on) return;
    // (the connection kept from before the sleep may be dead: a ping over it would count a loss that was none)
    _probeClient?.close(force: true);
    _probeClient = null;
    _lostInRow = 0;
    unawaited(_probeOnce());
  }

  void save({bool force = false}) {
    if (!force && (_stopped || !_pace.due('save', DateTime.now()))) return;
    try {
      File('$dir/session.json').writeAsStringSync(
        jsonEncode({
          'secret': _secret,
          'since': since.millisecondsSinceEpoch,
          'pings': pings,
          'flows': flows.toJson(),
        }),
      );
    } catch (_) {}
    history.save(force: force);
  }

  /// A line of the diagnostic log: the probes of the last minutes and what the flows moved.
  void _note() {
    final answered = _probes - _lost;
    final text =
        'sample: ${DateTime.now().difference(_noted).inMinutes}min probes=$_probes lost=$_lost '
        'avg=${answered > 0 ? (_sum / answered).round() : '-'}ms max=${_max}ms '
        'vpn=${flows.vpnBytes}B direct=${flows.directBytes}B flows=${flows.flows.length} '
        'conn_err=$_connErrors';
    _probes = _lost = _sum = _max = 0;
    _noted = DateTime.now();
    _say(text);
  }

  int _connErrors = 0;
  String _connFirstError = '';

  void _say(String text) {
    try {
      const MethodChannel(
        'avet/collector',
      ).invokeMethod<void>('diag', {'text': text}).catchError((_) {});
    } catch (_) {}
  }

  void _watchTraffic() {
    final c = _control;
    if (c == null || _stopped) return;
    _trafficRetry?.cancel();
    _trafficRetry = null;
    final old = _traffic;
    _traffic = null;
    if (old != null) unawaited(old.cancel());

    void scheduleRetry() {
      if (_stopped || _trafficRetry != null) return;
      _traffic = null;
      _trafficRetry = Timer(const Duration(seconds: 5), () {
        _trafficRetry = null;
        if (!_stopped) _watchTraffic();
      });
    }

    _traffic = c.traffic().listen(
      (t) {
        if (!_stopped) history.traffic.add(t.up, t.down);
      },
      onError: (_) => scheduleRetry(),
      onDone: scheduleRetry,
      cancelOnError: true,
    );
  }

  Future<void> _connections() async {
    final c = _control;
    if (c == null || _asking || _stopped) return;
    if (!_pace.due('connections', DateTime.now())) return;
    _asking = true;
    try {
      final raw = await c.call('GET', '/connections');
      if (!rules.superLight) flows.update(Conn.parse(raw), DateTime.now());
    } catch (e) {
      _connErrors++;
      if (_connFirstError.isEmpty) {
        _connFirstError = '$e';
        _say('connections: $e');
      }
    } finally {
      _asking = false;
    }
  }

  Future<void> _headOnce(HttpClient client, String url) async {
    final wait = Duration(
      seconds:
          (rules.pingTimeout > rules.pingTimeoutLte
                  ? rules.pingTimeout
                  : rules.pingTimeoutLte)
              .clamp(2, 120),
    );
    final req = await client.headUrl(Uri.parse(url)).timeout(wait);
    final res = await req.close().timeout(wait);
    await res.drain<void>();
  }

  /// The same probe the screen makes: a HEAD request over a kept connection through the tunnel, in ms.
  Future<int?> _httpDelay(String url) async {
    if (_probeClient == null || _probeUrl != url) {
      _probeClient?.close(force: true);
      _probeClient = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15)
        ..idleTimeout = const Duration(seconds: 30)
        ..findProxy = ((_) => 'DIRECT');
      _probeUrl = url;
      _probeWarm = true;
    }
    final client = _probeClient!;
    try {
      // (with the screen off the pings are far apart and the kept connection is closed between them: opened first,
      // or the figure would hold the opening too)
      if (_probeWarm || !_pace.lit) {
        _probeWarm = false;
        try {
          await _headOnce(client, url);
        } catch (_) {}
      }
      final watch = Stopwatch()..start();
      try {
        await _headOnce(client, url);
      } on HttpException {
        watch
          ..reset()
          ..start();
        await _headOnce(client, url);
      }
      final ms = watch.elapsedMilliseconds;
      return ms > 0 ? ms : 1;
    } catch (_) {
      return null;
    }
  }

  Future<void> _probeOnce() async {
    if (_probing || rules.superLight || _stopped) return;
    if (!_pace.due('probe', DateTime.now())) return;
    _probing = true;
    try {
      final c = _control;
      if (c != null && !_stopped) {
        final nowTag = await _activeServer(c);
        if (nowTag != null && _lastActiveTag != null && nowTag != _lastActiveTag) {
          // Reset kept HTTP probe socket when Auto switches server (`interrupt_exist_connections: false`).
          _probeClient?.close(force: true);
          _probeClient = null;
        }
        if (nowTag != null) _lastActiveTag = nowTag;
      }
      final target = Engine.pingTarget(rules);
      var d = await _httpDelay(target);
      d ??= await _httpDelay(target);
      if (_stopped) return;
      if (d != null) _answered = true;
      if (!_answered) return;
      if (c != null && !_stopped && _pace.lit) {
        final source = (d == null || d >= 500)
            ? (_lastSlowSource = _lastActiveTag ?? await _activeServer(c))
            : (_lastSlowSource ?? _lastActiveTag);
        unawaited(
          _slowAuto.check(
            c,
            d,
            url: target,
            source: source,
            log: _say,
            active: () => !_stopped && _control == c,
            temp: () {
              final t = _readTemp();
              if (t == null || DateTime.now().isAfter(t.until)) return null;
              return (tag: t.tag, group: t.auto);
            },
            avoid: (tag) =>
                _bad[tag] != null &&
                DateTime.now().difference(_bad[tag]!) <
                    const Duration(minutes: 10),
            save: (tag, group, until) {
              _writeTemp(tag, until, group);
              _probeClient?.close();
              _probeClient = null;
            },
          ),
        );
      }
      _probes++;
      unawaited(_checkTemp());
      if (d == null) {
        _lost++;
        _lostInRow++;
        unawaited(_rescueIfSilent());
      } else {
        _lostInRow = 0;
        _rescues = 0;
        _sum += d;
        if (d > _max) _max = d;
      }
      history.ping.add(d);
      pings = [...pings, d];
      if (pings.length > Engine.keptPings) {
        pings = pings.sublist(pings.length - Engine.keptPings);
      }
    } finally {
      _probing = false;
    }
  }

  Future<String?> _activeServer(Control c) async {
    try {
      final raw = await c.call('GET', '/proxies/select');
      final chosen = raw is Map ? '${raw['now'] ?? ''}' : '';
      if (chosen.isEmpty) return null;
      if (chosen.startsWith('auto')) {
        final group = await c.call('GET', '/proxies/$chosen');
        final now = group is Map ? '${group['now'] ?? ''}' : '';
        return now.isEmpty ? null : now;
      }
      return chosen;
    } catch (_) {
      return null;
    }
  }

  /// The server in use stopped answering with the screen away (three probes in a row): Auto compares its servers now,
  /// not at its next check minutes away, and leaves for one that answers (as the screen does). Not more often than once
  /// a minute; a server chosen by hand is left as it is.
  Future<void> _rescueIfSilent() async {
    if (_lostInRow < 3) return;
    final now = DateTime.now();
    if (now.difference(_rescuedAt) < const Duration(minutes: 1)) return;
    final c = _control;
    if (c == null) return;
    _rescuedAt = now;
    try {
      final raw = await c.call('GET', '/proxies/select');
      final chosen = raw is Map ? '${raw['now'] ?? ''}' : '';
      // Auto, or a server the app took for a while in its place (it is still Auto's to leave)
      final temp = _readTemp();
      final String auto;
      final String current;
      if (chosen.startsWith('auto')) {
        auto = chosen;
        final group = await c.call('GET', '/proxies/$chosen');
        current = group is Map ? '${group['now'] ?? ''}' : '';
      } else if (temp != null && temp.tag == chosen) {
        auto = temp.auto;
        current = chosen;
      } else {
        return;
      }
      if (current.isNotEmpty && current == _rescuedFrom) {
        _rescues++;
      } else {
        _rescues = 1;
        _rescuedFrom = current;
      }
      if (_rescues >= 2 && current.isNotEmpty) {
        _rescues = 0;
        await _leave(current, auto);
        return;
      }
      _say('ping: silent $_lostInRow probes, $chosen compares now');
      await c.testAll(auto: auto);
    } catch (_) {}
  }

  /// Auto looked twice and stayed on the silent server: the fastest other server of its group that answered lately is
  /// taken for ten minutes (written where the screen finds it too), the silent one is not taken again for as long.
  Future<void> _leave(String silent, String auto) async {
    final c = _control;
    if (c == null || _stopped) return;
    _bad[silent] = DateTime.now();
    markBroken(dir, silent);
    await c.testAll(auto: auto);
    if (_stopped) return;
    final selRaw = await c.call('GET', '/proxies/select');
    final selNow = selRaw is Map ? '${selRaw['now'] ?? ''}' : '';
    if (selNow != auto && selNow != silent) return;
    final proxies =
        ((await c.call('GET', '/proxies'))! as Map)['proxies'] as Map;
    final all = ((proxies[auto] as Map?)?['all'] as List? ?? const [])
        .cast<String>();
    final now = DateTime.now();
    String? pick;
    var best = 1 << 30;
    for (final tag in all) {
      if (tag == silent || tag.startsWith('auto')) continue;
      final at = _bad[tag];
      if (at != null && now.difference(at) < const Duration(minutes: 10)) {
        continue;
      }
      final history = (proxies[tag] as Map?)?['history'] as List?;
      if (history == null || history.isEmpty) continue;
      final last = history.last as Map;
      final d = last['delay'];
      final t = DateTime.tryParse(
        '${last['time']}'.replaceFirstMapped(
          RegExp(r'(\.\d{6})\d+'),
          (m) => m[1]!,
        ),
      );
      if (d is! int || d <= 0 || d >= 65000) continue;
      if (t != null && now.difference(t) > const Duration(minutes: 5)) continue;
      if (d < best) {
        best = d;
        pick = tag;
      }
    }
    if (pick == null) {
      _say('ping: $silent carries nothing, no other server answers');
      return;
    }
    await c.choose(pick);
    _writeTemp(pick, now.add(const Duration(minutes: 10)), auto);
    _say('ping: $silent silent after two looks: $pick chosen for ten minutes');
  }

  ({String tag, DateTime until, String auto})? _readTemp() {
    try {
      final lines = File('$dir/temp_pick').readAsLinesSync();
      if (lines.length < 2) return null;
      return (
        tag: lines[0],
        until: DateTime.fromMillisecondsSinceEpoch(int.parse(lines[1])),
        auto: lines.length > 2 && lines[2].isNotEmpty ? lines[2] : 'auto',
      );
    } catch (_) {
      return null;
    }
  }

  void _writeTemp(String tag, DateTime until, String auto) {
    try {
      File(
        '$dir/temp_pick',
      ).writeAsStringSync('$tag\n${until.millisecondsSinceEpoch}\n$auto');
    } catch (_) {}
  }

  DateTime _tempLooked = DateTime.fromMillisecondsSinceEpoch(0);
  bool _checkingTemp = false;

  /// The while on a server the app took is over: the choice goes back to Auto (looked at every half minute).
  Future<void> _checkTemp() async {
    final now = DateTime.now();
    final c = _control;
    if (_checkingTemp ||
        c == null ||
        _stopped ||
        now.difference(_tempLooked) < const Duration(seconds: 30)) {
      return;
    }
    _tempLooked = now;
    _checkingTemp = true;
    try {
      await reconcileTempPick(
        read: _readTemp,
        liveSelected: () async {
          if (_stopped || c != _control) return null;
          final raw = await c.call('GET', '/proxies/select');
          return raw is Map ? '${raw['now'] ?? ''}' : null;
        },
        clear: () {
          try {
            File('$dir/temp_pick').deleteSync();
          } catch (_) {}
        },
        fallbackAuto: (saved) =>
            (saved != null && saved.startsWith('auto')) ? saved : 'auto',
        chooseAuto: (target) async {
          if (_stopped || c != _control) throw StateError('inactive');
          await c.choose(target);
          _probeClient?.close();
          _probeClient = null;
        },
        log: _say,
      );
    } finally {
      _checkingTemp = false;
    }
  }
}

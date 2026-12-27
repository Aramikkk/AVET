import 'package:avet/core/control.dart';

typedef TempPickRecord = ({String tag, DateTime until, String? auto});

/// Reconciles a temporary server pick against the live core selection instead of cached UI state.
Future<void> reconcileTempPick({
  required TempPickRecord? Function() read,
  required Future<String?> Function() liveSelected,
  required Future<void> Function(String auto) chooseAuto,
  required void Function() clear,
  void Function(String live)? onLive,
  required String Function(String? savedAuto) fallbackAuto,
  void Function(String)? log,
  DateTime? now,
}) async {
  final t = read();
  if (t == null) return;
  final String? live;
  try {
    live = await liveSelected();
  } catch (_) {
    return;
  }
  if (live == null || live.isEmpty) return;
  final cur = read();
  if (cur == null || cur.tag != t.tag) return;
  if (live != cur.tag) {
    clear();
    return;
  }
  onLive?.call(live);
  if ((now ?? DateTime.now()).isBefore(cur.until)) return;
  final target = fallbackAuto(cur.auto);
  try {
    await chooseAuto(target);
  } catch (_) {
    return;
  }
  final after = read();
  if (after != null && after.tag == cur.tag && after.until == cur.until) {
    clear();
  }
  log?.call('ping: the while on ${cur.tag} is over, back to $target');
}

/// Compare only live members of the active Auto group. No polling while healthy.
class SlowAuto {
  int _slow = 0, _verySlow = 0;
  String? _source;
  bool _busy = false;
  final _cooldown = Stopwatch();

  void reset() {
    _slow = _verySlow = 0;
    _source = null;
  }

  bool due(int? ms, String? source) {
    if (source != _source) {
      _source = source;
      _slow = _verySlow = 0;
    }
    if (ms != null && ms < 500) {
      _slow = _verySlow = 0;
      return false;
    }
    if (ms == null) {
      // Standalone silent losses are handled by the silent-rescue path; a timeout right after a slow probe counts
      // as continued degradation so alternating "1800ms -> timeout -> 1800ms" cannot evade both guards.
      if (_slow == 0) return false;
      _slow++;
      _verySlow++;
      final hit = _verySlow >= 2 || _slow >= 3;
      if (hit) _slow = _verySlow = 0;
      return hit;
    }
    _slow++;
    _verySlow = ms >= 1000 ? _verySlow + 1 : 0;
    final hit = ms >= 2000 || _verySlow >= 2 || _slow >= 3;
    if (hit) _slow = _verySlow = 0;
    return hit;
  }

  Future<void> check(
    Control c,
    int? ms, {
    required String url,
    required String? source,
    required bool Function() active,
    required bool Function(String) avoid,
    required void Function(String) log,
    required void Function(String, String, DateTime) save,
    // the server Auto was left for a while (temp_pick) and its Auto: a temporary pick that turns slow too is compared
    // again within the same Auto instead of waiting out its ten minutes
    ({String tag, String group})? Function()? temp,
  }) async {
    if (!due(ms, source) || _busy || !active()) return;
    if (_cooldown.isRunning && _cooldown.elapsed.inSeconds < 30) return;
    _busy = true;
    _cooldown
      ..reset()
      ..start();
    final effectiveMs = ms ?? 5000;
    void note(String reason) =>
        log('slow-auto: ${ms == null ? 'timeout' : '${ms}ms'} $reason');
    try {
      Future<String?> selected() async =>
          ((await c.call('GET', '/proxies/select')) as Map)['now'] as String?;
      final group0 = await selected();
      final t = temp?.call();
      final String group;
      final String? current;
      final Map info;
      final onTemp =
          t != null && t.tag == group0 && t.group.startsWith('auto');
      if (group0 == 'auto' ||
          group0 == 'auto-mobile' ||
          group0 == 'auto-wifi') {
        group = group0!;
        info = await c.call('GET', '/proxies/$group') as Map;
        current = info['now'] as String?;
      } else if (onTemp) {
        group = t.group;
        info = await c.call('GET', '/proxies/$group') as Map;
        current = t.tag;
      } else {
        return note('keep manual or temporary selection');
      }
      final path = '/proxies/$group';
      if (current == null ||
          current.isEmpty ||
          (source != null && source != current)) {
        return note('current server changed');
      }
      final others = (info['all'] as List)
          .whereType<String>()
          .where((s) => s != current && !s.startsWith('auto') && !avoid(s))
          .toSet()
          .toList();
      if (others.isEmpty) return note('no eligible alternative');
      if (!active()) return note('session changed');
      if (others.length > 6) {
        final delays = {
          for (final s in (await c.state(auto: group)).servers)
            s.tag: s.delay ?? 65535,
        };
        others.sort(
          (a, b) => (delays[a] ?? 65535).compareTo(delays[b] ?? 65535),
        );
      }
      final tags = [current, ...others.take(6)];
      final times = await Future.wait(
        tags.map((s) => c.delay(s, url: url, timeoutMs: 3000)),
      );
      int? best;
      for (var i = 1; i < tags.length; i++) {
        final t = times[i];
        if (t != null &&
            t > 0 &&
            t < 500 &&
            (best == null || t < times[best]!)) {
          best = i;
        }
      }
      final old = times.first;
      if (best == null) return note('no alternative below 500ms');
      final next = times[best]!;
      if ((old != null && (old < 500 || next * 2 > old)) ||
          next * 2 > effectiveMs) {
        return note('recovered or gain too small current=$old best=$next');
      }
      final pick = tags[best];
      final latest = await c.call('GET', path) as Map;
      final nowSelected = await selected();
      final unchanged = onTemp
          ? nowSelected == current
          : latest['now'] == current && nowSelected == group;
      if (!unchanged ||
          !(latest['all'] as List).contains(pick) ||
          !active() ||
          avoid(pick)) {
        return note('selection or network changed');
      }
      await c.choose(pick);
      save(pick, group, DateTime.now().add(const Duration(minutes: 10)));
      note(
        '$group ${onTemp ? '(temporary) ' : ''}$current ($old) -> $pick (${next}ms) for 10min',
      );
      _slow = _verySlow = 0;
    } catch (e) {
      note('comparison failed ${e.runtimeType}');
    } finally {
      _busy = false;
    }
  }
}

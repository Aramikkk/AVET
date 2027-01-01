import 'dart:io';
import 'dart:math' show max;

import 'package:avet/data/app_names.dart';

/// One connection as the core lists it.
class Conn {
  const Conn({
    required this.id,
    required this.app,
    required this.host,
    required this.server,
    required this.direct,
    required this.up,
    required this.down,
    this.rule = '',
  });

  final String id;

  /// the app (its package) that opened it; empty when the system did not say
  final String app;

  /// where it goes: the host, or the address
  final String host;

  /// the server it went through (the last outbound but the groups), or "direct"
  final String server;
  final bool direct;
  final int up;
  final int down;

  /// the sing-box rule and payload that matched this connection
  final String rule;

  /// Reads the core's `/connections` list.
  /// this app's own uid (read once from the system's view of this process): its connections are not the user's
  static final String? ownUid = () {
    try {
      final line = File(
        '/proc/self/status',
      ).readAsLinesSync().firstWhere((l) => l.startsWith('Uid:'));
      return RegExp(r'\d+').firstMatch(line)?.group(0);
    } catch (_) {
      return null;
    }
  }();

  static List<Conn> parse(Object? json) {
    final list =
        (json is Map ? json['connections'] : null) as List? ?? const [];
    final out = <Conn>[];
    for (final c in list) {
      if (c is! Map) continue;
      final meta = (c['metadata'] as Map?) ?? const {};
      // the app's own requests (its probes, its speed tests, the geo service) are not the user's traffic: not shown
      final process = '${meta['processPath'] ?? ''}';
      final app = _app(process);
      if (process.startsWith('app.avet') ||
          app == ownUid ||
          _ownPrograms.contains(app.toLowerCase())) {
        continue;
      }
      if (process.contains(r'\')) AppNames.seen(app, process);
      final chains = ((c['chains'] as List?) ?? const [])
          .whereType<String>()
          .toList();
      // the clash way: the node first, the groups after it
      final node = chains.isEmpty ? 'direct' : chains.first;
      final host = '${meta['host'] ?? ''}'.isNotEmpty
          ? '${meta['host']}'
          : '${meta['destinationIP'] ?? ''}';
      final rawRule = '${c['rule'] ?? ''}'.trim();
      final payload = '${c['rulePayload'] ?? ''}'.trim();
      var rule = payload.isNotEmpty && !rawRule.contains(payload)
          ? '$rawRule $payload'.trim()
          : rawRule;
      // sing-box prints full package_name=[...] lists (~5 KB for RU apps); cap while keeping `=> route(...)`
      // intact and never splitting UTF-16 surrogate pairs.
      if (rule.length > 160) {
        final arrow = rule.lastIndexOf('=>');
        var tailStart = (arrow > 0 && rule.length - arrow <= 96)
            ? arrow
            : rule.length - 48;
        if (tailStart < rule.length &&
            (rule.codeUnitAt(tailStart) & 0xFC00) == 0xDC00) {
          tailStart++;
        }
        var headEnd = (157 - (rule.length - tailStart)).clamp(32, 96);
        if (headEnd > 0 && (rule.codeUnitAt(headEnd - 1) & 0xFC00) == 0xD800) {
          headEnd--;
        }
        rule = '${rule.substring(0, headEnd)} … ${rule.substring(tailStart)}';
      }
      out.add(
        Conn(
          id: '${c['id']}',
          app: app,
          host: host,
          server: node,
          direct: node == 'direct',
          up: (c['upload'] as num?)?.toInt() ?? 0,
          down: (c['download'] as num?)?.toInt() ?? 0,
          rule: rule,
        ),
      );
    }
    return out;
  }

  /// the app itself and its core on a computer
  static const _ownPrograms = {'avet.exe', 'avet-core.exe'};

  /// The app out of what the core gives: a package name, a path, or "Name (10276)" for a shared uid, which is kept as
  /// the uid alone (the system gives the name for it).
  static String _app(String raw) {
    if (raw.isEmpty) return '';
    final uid = RegExp(r'\((\d+)\)\s*$').firstMatch(raw)?.group(1);
    if (uid != null) return uid;
    // (a computer's path has its own slashes)
    final slash = max(raw.lastIndexOf('/'), raw.lastIndexOf(r'\'));
    return slash >= 0 ? raw.substring(slash + 1) : raw;
  }
}

/// A line of the picture of the topology: this app, to this site, through this server (or direct).
class FlowKey {
  const FlowKey(this.app, this.host, this.server);

  final String app;
  final String host;
  final String server;

  @override
  bool operator ==(Object other) =>
      other is FlowKey &&
      other.app == app &&
      other.host == host &&
      other.server == server;

  @override
  int get hashCode => Object.hash(app, host, server);
}

class FlowLine {
  FlowLine(this.key);

  final FlowKey key;

  /// bytes moved since the session began
  int bytes = 0;

  /// the speed over the last reading, bytes a second
  double speed = 0;

  /// open connections of this line now
  int open = 0;

  /// connections of this line since the session began (open or closed)
  int connections = 0;

  /// the last matched sing-box rule and payload for this line
  String rule = '';

  /// when the line last moved something
  DateTime lastMoved = DateTime.fromMillisecondsSinceEpoch(0);
}

final _aiRuleRe = RegExp(
  r'anthropic|openai|chatgpt|gemini|claude|perplexity|deepseek',
  caseSensitive: false,
);
final _ruSiteRuleRe = RegExp(
  r'(^|[^a-z0-9])(ru|su|xn--p1ai)($|[^a-z0-9-])|yandex|sber|tbank|gosuslugi|vk\.',
  caseSensitive: false,
);

/// Short Russian label explaining why a flow took its route.
String formatRouteRule(
  String raw, {
  required bool direct,
  required String server,
}) {
  final r = raw.trim();
  final lower = r.toLowerCase();
  if (lower.contains('mtalk') ||
      ((lower.contains('port=') || lower.contains('port=[')) &&
          (lower.contains('5228') ||
              lower.contains('5229') ||
              lower.contains('5230')))) {
    return 'Google FCM';
  }
  if (lower.contains('route(site-app-') ||
      server.startsWith('site-app-') ||
      server.startsWith('app-')) {
    return 'Свой сервер прил.';
  }
  if (lower.contains('route(site-') || server.startsWith('site-')) {
    return 'Свой сервер сайта';
  }
  if (!direct &&
      (lower.contains('route(ai-') ||
          server.startsWith('ai-') ||
          lower.contains('ai-chat.') ||
          lower.contains('ai.com') ||
          _aiRuleRe.hasMatch(lower))) {
    return 'ИИ-группа';
  }
  if (lower.contains('ip_is_private')) return 'Локальная сеть';
  if (lower.contains('protocol=quic')) return 'Блокировка QUIC';
  if (lower.contains('rule_set') ||
      lower.contains('=> reject') ||
      server == 'block') {
    return 'Блокировка рекламы';
  }
  if (lower.contains('package_name')) {
    if (!direct) return 'Список приложений';
    if (lower.contains('com.tencent.')) return 'Прямое прил.';
    if (_ruSiteRuleRe.hasMatch(lower) ||
        lower.contains('ru.') ||
        lower.contains('sber') ||
        lower.contains('vtb') ||
        lower.contains('tinkoff') ||
        lower.contains('ozon') ||
        lower.contains('wildberries') ||
        lower.contains('gosuslugi') ||
        lower.contains('max.ru')) {
      return 'Российские прил.';
    }
    return 'Прямое прил.';
  }
  if (lower.contains('process_path') || lower.contains('process_name')) {
    return direct ? 'Прямая программа' : 'Список программ';
  }
  if (direct &&
      lower.contains('domain_suffix') &&
      _ruSiteRuleRe.hasMatch(lower)) {
    return 'Российские сайты';
  }
  if (lower.contains('domain_suffix') ||
      lower.contains('domain_keyword') ||
      lower.contains('domain')) {
    return direct ? 'Прямой сайт' : 'Список сайтов';
  }
  if (lower.contains('ip_cidr')) return 'Диапазон IP';
  if (lower.contains('network_type')) return 'Режим Wi‑Fi';
  if (r.isEmpty || lower == 'final') {
    return direct ? 'Обход по умолчанию' : 'VPN по умолчанию';
  }
  return direct ? 'Прямое правило' : 'Правило VPN';
}

/// What the session's connections moved, by line (app, site, server), by server and through the VPN or direct: worked
/// out from the readings of the connection list (the core forgets a connection when it closes, so each reading adds
/// only what each connection moved since the last).
class FlowTracker {
  /// the most lines kept: after days of a session they ran into thousands, and the pages (and the file they are saved
  /// to every few seconds) grew heavy. A little over it, the smallest closed ones are put together ([rest]).
  static const keptLines = 400;

  /// the site the small lines are put together under (one for each app and server)
  static const rest = 'прочее';

  final flows = <FlowKey, FlowLine>{};

  /// bytes by server (a server's tag, or "direct") since the session began
  final byServer = <String, int>{};
  final seen = <String, int>{};
  final _counted = <String>{};
  int vpnBytes = 0;
  int directBytes = 0;
  DateTime? _last;

  void reset() {
    flows.clear();
    byServer.clear();
    seen.clear();
    _counted.clear();
    vpnBytes = 0;
    directBytes = 0;
    _last = null;
  }

  /// What is kept on disk so that the session goes on after the app has been closed and opened again.
  Map<String, Object?> toJson() => {
    'flows': [
      for (final f in flows.values)
        [
          f.key.app,
          f.key.host,
          f.key.server,
          f.bytes,
          f.connections,
          f.lastMoved.millisecondsSinceEpoch,
          f.rule,
        ],
    ],
    'byServer': byServer,
    'seen': seen,
    'counted': _counted.toList(),
    'vpn': vpnBytes,
    'direct': directBytes,
  };

  /// Takes back what [toJson] kept (a reading that does not fit is ignored: the session then begins again).
  void restore(Map<dynamic, dynamic> j) {
    reset();
    for (final e in (j['flows'] as List? ?? const [])) {
      if (e is! List || e.length < 6) continue;
      final l = e;
      // (the app's own lines kept by an older version: dropped)
      if ('${l[0]}'.startsWith('app.avet') || '${l[0]}' == Conn.ownUid) {
        continue;
      }
      final f = FlowLine(FlowKey('${l[0]}', '${l[1]}', '${l[2]}'))
        ..bytes = (l[3] as num).toInt()
        ..connections = (l[4] as num).toInt()
        ..lastMoved = DateTime.fromMillisecondsSinceEpoch(
          (l[5] as num).toInt(),
        )
        ..rule = (l.length > 6 && l[6] is String) ? l[6] as String : '';
      flows[f.key] = f;
    }
    for (final e in ((j['byServer'] as Map?) ?? const {}).entries) {
      byServer['${e.key}'] = (e.value as num).toInt();
    }
    for (final e in ((j['seen'] as Map?) ?? const {}).entries) {
      seen['${e.key}'] = (e.value as num).toInt();
    }
    for (final id in (j['counted'] as List? ?? const [])) {
      _counted.add('$id');
    }
    vpnBytes = (j['vpn'] as num?)?.toInt() ?? 0;
    directBytes = (j['direct'] as num?)?.toInt() ?? 0;
  }

  /// A reading of the connection list taken at [now].
  void update(List<Conn> conns, DateTime now) {
    final seconds = _last == null
        ? 1.0
        : now.difference(_last!).inMilliseconds / 1000.0;
    _last = now;
    final open = <FlowKey, int>{};
    final gained = <FlowKey, int>{};
    final fresh = <FlowKey, int>{};
    final matchedRules = <FlowKey, String>{};
    final live = <String>{};
    for (final c in conns) {
      live.add(c.id);
      final total = c.up + c.down;
      final delta = total - (seen[c.id] ?? 0);
      seen[c.id] = total;
      final key = FlowKey(c.app, c.host, c.server);
      open[key] = (open[key] ?? 0) + 1;
      if (c.rule.isNotEmpty) matchedRules[key] = c.rule;
      if (_counted.add(c.id)) fresh[key] = (fresh[key] ?? 0) + 1;
      if (delta > 0) {
        gained[key] = (gained[key] ?? 0) + delta;
        byServer[c.server] = (byServer[c.server] ?? 0) + delta;
        c.direct ? directBytes += delta : vpnBytes += delta;
      }
    }
    // a connection that closed is no longer followed (nor remembered as counted: its id does not come again)
    seen.removeWhere((id, _) => !live.contains(id));
    _counted.removeWhere((id) => !live.contains(id));
    for (final key in {...open.keys, ...gained.keys, ...fresh.keys}) {
      final f = flows.putIfAbsent(key, () => FlowLine(key));
      final g = gained[key] ?? 0;
      f.bytes += g;
      f.speed = seconds > 0 ? g / seconds : 0;
      f.open = open[key] ?? 0;
      f.connections += fresh[key] ?? 0;
      final r = matchedRules[key];
      if (r != null && r.isNotEmpty) f.rule = r;
      if (g > 0) f.lastMoved = now;
    }
    for (final f in flows.values) {
      if (!open.containsKey(f.key)) {
        f.open = 0;
        f.speed = 0;
      }
    }
    _bound();
  }

  /// Puts the smallest closed lines together once there are too many: what they moved stays with their app and server.
  void _bound() {
    if (flows.length <= keptLines + 50) return;
    final small = [
      for (final f in flows.values)
        if (f.open == 0 && f.key.host != rest) f,
    ]..sort((a, b) => a.bytes.compareTo(b.bytes));
    for (final f in small.take(flows.length - keptLines)) {
      flows.remove(f.key);
      final key = FlowKey(f.key.app, rest, f.key.server);
      final into = flows.putIfAbsent(key, () => FlowLine(key));
      if (f.rule.isNotEmpty && (into.rule.isEmpty || f.bytes > into.bytes)) {
        into.rule = f.rule;
      }
      into.bytes += f.bytes;
      into.connections += f.connections;
      if (f.lastMoved.isAfter(into.lastMoved)) into.lastMoved = f.lastMoved;
    }
  }
}

/// The lines of one app (or one site) together: what it moved, how, and where.
class FlowGroup {
  FlowGroup(this.key);

  /// the app (or the site)
  final String key;

  int vpnBytes = 0;
  int directBytes = 0;
  int open = 0;
  int connections = 0;
  double speed = 0;

  /// what the other side of the pairing moved: for an app its sites, for a site its apps (bytes by name)
  final others = <String, int>{};

  /// the servers it went through (not "direct")
  final servers = <String>{};

  /// human-readable matched route rules weighted by bytes
  final rules = <String, int>{};

  /// dominant matched rule label for this group
  String? get topRule {
    if (rules.isEmpty) return null;
    String? best;
    var bestW = -1;
    for (final e in rules.entries) {
      if (e.value > bestW) {
        best = e.key;
        bestW = e.value;
      }
    }
    return best;
  }

  int get bytes => vpnBytes + directBytes;

  /// the share of its traffic that went through a server
  double get vpnShare => bytes == 0 ? 0 : vpnBytes / bytes;

  /// the other names, the biggest first
  List<String> get topOthers {
    final list = others.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in list) e.key];
  }
}

extension FlowGroups on FlowTracker {
  /// The lines grouped by app ([byApp]) or by site, the biggest first. [only] keeps the ones that went through a
  /// server ('vpn') or direct ('direct'); null: all.
  List<FlowGroup> groups({required bool byApp, String? only}) {
    final map = <String, FlowGroup>{};
    for (final f in flows.values) {
      final direct = f.key.server == 'direct';
      if (only == 'vpn' && direct) continue;
      if (only == 'direct' && !direct) continue;
      final key = byApp ? f.key.app : f.key.host;
      final g = map.putIfAbsent(key, () => FlowGroup(key));
      direct ? g.directBytes += f.bytes : g.vpnBytes += f.bytes;
      g.open += f.open;
      g.connections += f.connections;
      g.speed += f.speed;
      final other = byApp ? f.key.host : f.key.app;
      g.others[other] = (g.others[other] ?? 0) + f.bytes;
      final ruleLabel = formatRouteRule(
        f.rule,
        direct: direct,
        server: f.key.server,
      );
      g.rules[ruleLabel] = (g.rules[ruleLabel] ?? 0) + (f.bytes > 0 ? f.bytes : 1);
      if (!direct) g.servers.add(f.key.server);
    }
    return map.values.toList()..sort((a, b) => b.bytes.compareTo(a.bytes));
  }
}

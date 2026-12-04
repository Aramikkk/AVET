import 'package:avet/data/server_name.dart';

/// The servers of one place, for the list by countries.
class ServerGroup {
  ServerGroup(this.name, this.flag);

  final String name;
  final String? flag;

  /// the fastest first; those with no answer at the end
  final List<({String tag, int? delay})> servers = [];

  int? get best => servers.isEmpty ? null : servers.first.delay;
}

/// The name a server's place goes by in the list: "Германия 2" and "Доступ - Германия" are Germany, "Франция · Франиця"
/// is France, "LTE-Антиглушилка №6 · запасной" one of the anti-jammers.
String placeOf(String title) {
  var t = title.split(' · ').first;
  if (t.contains(' - ')) t = t.split(' - ').last;
  final cut = t.replaceAll(RegExp(r'\s*(№|#)?\s*\d+$'), '').trim();
  return cut.isEmpty ? title.trim() : cut;
}

bool _answered(int? d) => d != null && d > 0 && d < 65000;

/// [servers] by their places, the place with the fastest server first.
List<ServerGroup> groupServers(Iterable<({String tag, int? delay})> servers) {
  int key(int? d) => _answered(d) ? d! : 1 << 30;
  final groups = <String, ServerGroup>{};
  for (final s
      in servers.toList()
        ..sort((a, b) => key(a.delay).compareTo(key(b.delay)))) {
    final n = ServerName.of(s.tag);
    final name = placeOf(n.title);
    (groups['$name|${n.flag}'] ??= ServerGroup(name, n.flag)).servers.add(s);
  }
  return groups.values.toList()
    ..sort((a, b) => key(a.best).compareTo(key(b.best)));
}

/// "1 сервер", "3 сервера", "11 серверов"
String serversWord(int n) {
  final t = n % 100, o = n % 10;
  if (t >= 11 && t <= 14) return '$n серверов';
  if (o == 1) return '$n сервер';
  if (o >= 2 && o <= 4) return '$n сервера';
  return '$n серверов';
}

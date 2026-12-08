import 'package:avet/config/networks.dart';
import 'package:avet/core/control.dart';
import 'package:avet/data/server_groups.dart';
import 'package:avet/data/server_name.dart';
import 'package:avet/state/engine.dart';

/// A line of the list: a country (its whitelist servers apart, they are another thing to choose) and the fastest of its
/// servers that answered. [delay] is null when none did.
class Country {
  const Country(this.key, this.name, this.flag, this.tag, this.delay);

  final String key;
  final String name;
  final String? flag;
  final String tag;
  final int? delay;
}

/// The key of the list's line a server belongs to. The place is told as AVET's list by countries tells it: "Германия 2"
/// and "Доступ - Германия" are Germany, the numbered anti-jammers are one.
String countryKey(String tag) {
  final n = ServerName.of(tag);
  return '${placeOf(n.title)}|${n.flag}|${n.whitelist}';
}

/// The countries of the network the phone is on, the fastest first, the silent ones after them by name.
List<Country> countriesOf(EngineState s) => _lines(s.shown);

/// On mobile data with whitelist servers: the ordinary ones, to be listed under them (they work where nothing is
/// restricted). Otherwise none: they are in [countriesOf] already.
List<Country> spareCountriesOf(EngineState s) =>
    s.network == 'mobile' && s.shown.any((e) => Networks.isMobileOnly(e.tag))
    ? _lines(s.states.where((e) => !Networks.isMobileOnly(e.tag)))
    : const [];

List<Country> _lines(Iterable<ServerState> servers) {
  int? good(int? d) => d == null || d <= 0 || d >= 65000 ? null : d;
  final best = <String, Country>{};
  for (final e in servers) {
    final n = ServerName.of(e.tag);
    final key = countryKey(e.tag);
    final delay = good(e.delay);
    final was = best[key];
    if (was == null ||
        (delay != null && (was.delay == null || delay < was.delay!))) {
      final name = placeOf(n.title);
      best[key] = Country(
        key,
        n.whitelist ? '$name · БС' : name,
        n.flag,
        e.tag,
        delay,
      );
    }
  }
  return best.values.toList()..sort((a, b) {
    final d = (a.delay ?? 1 << 30).compareTo(b.delay ?? 1 << 30);
    return d != 0 ? d : a.name.compareTo(b.name);
  });
}

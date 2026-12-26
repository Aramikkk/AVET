import 'package:avet/config/networks.dart';
import 'package:avet/data/country_names.dart';

/// A server as the app shows it: its flag, the country's name (and the number where there are several of it), and
/// whether it is a whitelist one ("БС"). Nothing of the provider's wording: "Доступ - Швеция 2 § 15" is "Швеция 2".
class ServerName {
  const ServerName({
    required this.flag,
    required this.title,
    required this.whitelist,
    String? country,
  }) : _country = country;

  final String? _country;

  /// the country alone (of the flag), no number, no way out, no detail: what a list of countries names it by
  String get country => _country ?? title.replaceAll(RegExp(r'\s*\d+$'), '');

  final String? flag;

  /// the country and its number; "БС" is not in it (see [whitelist])
  final String title;
  final bool whitelist;

  /// "Швеция 2 · БС" (the flag left out)
  String get label => whitelist ? '$title · БС' : title;

  /// The name of a server by its tag (the name the subscription gives it), its words with no emoji in them (the flag
  /// is shown by itself).
  static ServerName of(String tag) {
    final n = _of(tag);
    final title = _plain(n.title);
    return ServerName(
      flag: n.flag,
      title: title.isEmpty ? (n._country ?? n.title) : title,
      whitelist: n.whitelist,
      country: n._country == null ? null : _plain(n._country),
    );
  }

  /// The words of a name without the emoji (pictographs, symbols, flags) and the space they leave.
  static String _plain(String s) {
    final kept = <int>[];
    for (final r in s.runes) {
      final emoji =
          (r >= 0x1F000 && r <= 0x1FAFF) ||
          (r >= 0x2600 && r <= 0x27BF) ||
          (r >= 0x2B00 && r <= 0x2BFF) ||
          (r >= 0x2300 && r <= 0x23FF) ||
          (r >= 0xE0000 && r <= 0xE007F) ||
          r == 0xFE0F ||
          r == 0x200D ||
          r == 0x20E3;
      if (!emoji) kept.add(r);
    }
    return String.fromCharCodes(kept)
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .replaceAll(RegExp(r'^[\s\-–—:|·]+|[\s\-–—:|·]+$'), '')
        .trim();
  }

  static ServerName _of(String tag) {
    var name = tag
        .replaceAll('§hide§', '')
        .replaceAll(RegExp(r'\s*§\s*\d+\s*$'), '')
        .trim();
    // (told the same way as the networks tell them apart)
    final whitelist = Networks.isMobileOnly(name);
    name = name
        .replaceAll(RegExp(r'LTE\s*Only\s*(?:-\s*)?', caseSensitive: false), '')
        .replaceAll(RegExp('[⚡️]'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    final runes = name.runes.toList();
    for (var i = 0; i + 1 < runes.length; i++) {
      final a = runes[i] - 0x1F1E6;
      final b = runes[i + 1] - 0x1F1E6;
      if (a >= 0 && a < 26 && b >= 0 && b < 26) {
        final flag = String.fromCharCodes([runes[i], runes[i + 1]]);
        final rest = name.replaceFirst(flag, '').trim();
        final country = countryNamesRu[String.fromCharCodes([a + 65, b + 65])];
        if (country != null) {
          // the Antarctic flag: providers put it on their own automatic choice (a balancer of their servers,
          // "🇦🇶 Автовыбор Белый Список"); it is shown simply as Antarctica, with its flag
          if (a == 0 && b == 16) {
            return ServerName(
              flag: flag,
              title: 'Антарктида',
              whitelist: whitelist,
              country: 'Антарктида',
            );
          }
          // a whitelist server under the Russian flag (where it is let in) that does not say it is in Russia leads to
          // Europe: the European Union, by the name the subscription gives it
          // (one that names where it leads, "→ 🇩🇪", is told by that, see below)
          if (whitelist &&
              String.fromCharCodes([a + 65, b + 65]) == 'RU' &&
              !rest.toLowerCase().contains('росси') &&
              _wayOut(rest, 'RU') == null) {
            // (a provider's marks that its variants are told apart by — snowflake, fire, tree — are not in the font
            // of the figures and showed as nothing: "Обход 1" three times in a list; they are said in words)
            final own = rest
                .replaceAll(RegExp('❄️?'), 'Снег')
                .replaceAll('🔥', 'Огонь')
                .replaceAll('🎄', 'Ёлка')
                .replaceAll(RegExp(r'\s*·\s*БС\s*$'), '')
                .replaceAll(RegExp(r'\s{2,}'), ' ')
                .trim();
            return ServerName(
              flag: '🇪🇺',
              title: own.isEmpty ? 'Евросоюз' : own,
              whitelist: whitelist,
              country: 'Евросоюз',
            );
          }
          final number = RegExp(
            r'[^\d.#]\s(\d{1,2})$',
          ).firstMatch(rest)?.group(1);
          final code = String.fromCharCodes([a + 65, b + 65]);
          final way = _wayOut(rest, code);
          final detail = way == null ? _detail(rest, country) : null;
          final base = number == null ? country : '$country $number';
          return ServerName(
            flag: flag,
            // the server's own words where they say more than the flag: the way out ("Россия → Германия") or what
            // tells it from the others of its country ("Россия 1 · МТС"); the provider's own wording ("Доступ - ...")
            // is left out
            title: way != null
                ? (number == null
                      ? '$country → $way'
                      : '$country → $way $number')
                : detail != null
                ? '$base · $detail'
                : base,
            whitelist: whitelist,
            country: country,
          );
        }
        final dash = rest.indexOf(' - ');
        return ServerName(
          flag: flag,
          title: dash >= 0 ? rest.substring(dash + 3).trim() : rest,
          whitelist: whitelist,
        );
      }
    }
    return ServerName(
      flag: null,
      title: name
          .replaceAll(
            RegExp(
              r'\s*·?\s*(БС|антиглуш[а-яё]*|обход[а-яё]*)',
              caseSensitive: false,
              unicode: true,
            ),
            '',
          )
          .replaceAll(RegExp(r'^[\s\-–—:]+|[\s\-–—:]+$'), '')
          .trim(),
      whitelist: whitelist,
    );
  }

  /// Another country the name leads to ("🇷🇺 → 🇩🇪", "Обход - Германия" under a Russian flag): its name, or null.
  static String? _wayOut(String rest, String code) {
    final runes = rest.runes.toList();
    for (var i = 0; i + 1 < runes.length; i++) {
      final a = runes[i] - 0x1F1E6;
      final b = runes[i + 1] - 0x1F1E6;
      if (a >= 0 && a < 26 && b >= 0 && b < 26) {
        final other = String.fromCharCodes([a + 65, b + 65]);
        if (other != code && countryNamesRu[other] != null) {
          return countryNamesRu[other];
        }
      }
    }
    final lower = rest.toLowerCase();
    for (final e in countryNamesRu.entries) {
      if (e.key == code || e.value.length < 4) continue;
      final at = lower.indexOf(e.value.toLowerCase());
      if (at < 0) continue;
      // a whole word: no letter right before or after it
      final before = at == 0 ? ' ' : lower[at - 1];
      final end = at + e.value.length;
      final after = end >= lower.length ? ' ' : lower[end];
      final letter = RegExp(r'[a-zа-яё]', unicode: true);
      if (!letter.hasMatch(before) && !letter.hasMatch(after)) return e.value;
    }
    return null;
  }

  /// What is left of the name once its country, its number, the whitelist words and the separators are taken out
  /// ("МТС", "Москва"), when the name does not say its country in words; null when nothing worth saying is left.
  static String? _detail(String rest, String country) {
    if (rest.toLowerCase().contains(country.toLowerCase())) return null;
    final left = rest
        .replaceAll(
          RegExp(
            r'обход[а-яё]*|антиглуш[а-яё]*|белы[ей]\s+спис[а-яё]*|(^|\s)бс(\s|$)|lte\s*(only|#)?',
            caseSensitive: false,
            unicode: true,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[-–—|·:,()\[\]→>]+'), ' ')
        .replaceAll(RegExp(r'\s+\d{1,2}$'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    if (left.isEmpty || left.length > 24 || RegExp(r'^\d+$').hasMatch(left)) {
      return null;
    }
    return left;
  }
}

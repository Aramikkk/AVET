/// The countries the user can say they are in: the code, the name, and the name after "в" ("вы в Германии").
class Country {
  const Country(this.code, this.name, this.inName);

  final String code;
  final String name;
  final String inName;

  /// the flag as the emoji the app draws flags from
  String get flag => flagOf(code);
}

String flagOf(String code) => code.length == 2
    ? String.fromCharCodes([
        for (final c in code.toUpperCase().codeUnits) 0x1F1E6 + c - 0x41,
      ])
    : '🌍';

/// Russia first, then by the alphabet.
/// Where much of the internet outside is closed, so everything goes through the VPN and only the country's own zones
/// (these) go direct.
const closedCountries = <String, List<String>>{
  'CN': ['cn', 'xn--fiqs8s'],
  'IR': ['ir', 'xn--mgba3a4f16a'],
  'TM': ['tm'],
  'MM': ['mm'],
};

const countries = [
  Country('RU', 'Россия', 'в России'),
  Country('AU', 'Австралия', 'в Австралии'),
  Country('AT', 'Австрия', 'в Австрии'),
  Country('AZ', 'Азербайджан', 'в Азербайджане'),
  Country('AL', 'Албания', 'в Албании'),
  Country('AR', 'Аргентина', 'в Аргентине'),
  Country('AM', 'Армения', 'в Армении'),
  Country('BY', 'Беларусь', 'в Беларуси'),
  Country('BE', 'Бельгия', 'в Бельгии'),
  Country('BG', 'Болгария', 'в Болгарии'),
  Country('BR', 'Бразилия', 'в Бразилии'),
  Country('GB', 'Великобритания', 'в Великобритании'),
  Country('HU', 'Венгрия', 'в Венгрии'),
  Country('VN', 'Вьетнам', 'во Вьетнаме'),
  Country('DE', 'Германия', 'в Германии'),
  Country('HK', 'Гонконг', 'в Гонконге'),
  Country('GR', 'Греция', 'в Греции'),
  Country('GE', 'Грузия', 'в Грузии'),
  Country('DK', 'Дания', 'в Дании'),
  Country('EG', 'Египет', 'в Египте'),
  Country('IL', 'Израиль', 'в Израиле'),
  Country('IN', 'Индия', 'в Индии'),
  Country('ID', 'Индонезия', 'в Индонезии'),
  Country('IR', 'Иран', 'в Иране'),
  Country('IE', 'Ирландия', 'в Ирландии'),
  Country('ES', 'Испания', 'в Испании'),
  Country('IT', 'Италия', 'в Италии'),
  Country('KZ', 'Казахстан', 'в Казахстане'),
  Country('CA', 'Канада', 'в Канаде'),
  Country('QA', 'Катар', 'в Катаре'),
  Country('CY', 'Кипр', 'на Кипре'),
  Country('KG', 'Киргизия', 'в Киргизии'),
  Country('CN', 'Китай', 'в Китае'),
  Country('LV', 'Латвия', 'в Латвии'),
  Country('LT', 'Литва', 'в Литве'),
  Country('MY', 'Малайзия', 'в Малайзии'),
  Country('MV', 'Мальдивы', 'на Мальдивах'),
  Country('MX', 'Мексика', 'в Мексике'),
  Country('MD', 'Молдавия', 'в Молдавии'),
  Country('MN', 'Монголия', 'в Монголии'),
  Country('MM', 'Мьянма', 'в Мьянме'),
  Country('NL', 'Нидерланды', 'в Нидерландах'),
  Country('NO', 'Норвегия', 'в Норвегии'),
  Country('AE', 'ОАЭ', 'в ОАЭ'),
  Country('PL', 'Польша', 'в Польше'),
  Country('PT', 'Португалия', 'в Португалии'),
  Country('RO', 'Румыния', 'в Румынии'),
  Country('SA', 'Саудовская Аравия', 'в Саудовской Аравии'),
  Country('RS', 'Сербия', 'в Сербии'),
  Country('SG', 'Сингапур', 'в Сингапуре'),
  Country('SK', 'Словакия', 'в Словакии'),
  Country('SI', 'Словения', 'в Словении'),
  Country('US', 'США', 'в США'),
  Country('TJ', 'Таджикистан', 'в Таджикистане'),
  Country('TH', 'Таиланд', 'в Таиланде'),
  Country('TM', 'Туркмения', 'в Туркмении'),
  Country('TR', 'Турция', 'в Турции'),
  Country('UZ', 'Узбекистан', 'в Узбекистане'),
  Country('UA', 'Украина', 'в Украине'),
  Country('FI', 'Финляндия', 'в Финляндии'),
  Country('FR', 'Франция', 'во Франции'),
  Country('HR', 'Хорватия', 'в Хорватии'),
  Country('ME', 'Черногория', 'в Черногории'),
  Country('CZ', 'Чехия', 'в Чехии'),
  Country('CH', 'Швейцария', 'в Швейцарии'),
  Country('SE', 'Швеция', 'в Швеции'),
  Country('LK', 'Шри-Ланка', 'на Шри-Ланке'),
  Country('EE', 'Эстония', 'в Эстонии'),
  Country('KR', 'Южная Корея', 'в Южной Корее'),
  Country('JP', 'Япония', 'в Японии'),
];

/// The country of [code]; one not in the list is shown by its code.
Country countryOf(String code) {
  final c = code.toUpperCase();
  for (final x in countries) {
    if (x.code == c) return x;
  }
  return Country(c, c, 'в другой стране');
}

/// The countries whose name holds [query]; all of them for an empty one.
List<Country> findCountries(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return countries;
  return [
    for (final x in countries)
      if (x.name.toLowerCase().contains(q) || x.code.toLowerCase() == q) x,
  ];
}

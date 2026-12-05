import 'package:avet/data/countries.dart';
import 'package:avet/data/home_cities.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a city is found by the beginning of its name, ё typed as е', () {
    expect(findCities('каз').first.name, 'Казань');
    expect(findCities('орел').first.name, 'Орёл');
    expect(findCities('новгород').map((c) => c.name), [
      'Великий Новгород',
      'Нижний Новгород',
    ]);
  });

  test('abroad: by the city, by the country, the chosen country first', () {
    expect(findCities('ерев').single.country, 'AM');
    expect(findCities('армения').map((c) => c.name), contains('Ереван'));
    expect(findCities('', first: 'AM').first.name, 'Ереван');
    expect(findCities('', first: 'AM').length, homeCities.length);
    expect(cityNamed('Ереван')!.country, 'AM');
    // every country of the routing's choice has one
    final with_ = {for (final c in homeCities) c.country};
    expect([
      for (final c in countries)
        if (!with_.contains(c.code)) c.code,
    ], isEmpty);
  });

  test(
    'an empty query lists all, each once, the Russian ones inside Russia',
    () {
      expect(findCities(' ').length, homeCities.length);
      expect(homeCities.map((c) => c.name).toSet().length, homeCities.length);
      for (final c in homeCities.where((c) => c.country == 'RU')) {
        expect(c.lat, inInclusiveRange(41, 70), reason: c.name);
        expect(c.lon, inInclusiveRange(19, 145), reason: c.name);
      }
    },
  );
}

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

  test('an empty query lists all, each once and inside Russia', () {
    expect(findCities(' ').length, homeCities.length);
    expect(homeCities.map((c) => c.name).toSet().length, homeCities.length);
    for (final c in homeCities) {
      expect(c.lat, inInclusiveRange(41, 70), reason: c.name);
      expect(c.lon, inInclusiveRange(19, 145), reason: c.name);
    }
  });
}

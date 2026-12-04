import 'package:avet/data/server_groups.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the places of the names', () {
    expect(placeOf('Германия 2'), 'Германия');
    expect(placeOf('Доступ - Германия'), 'Германия');
    expect(placeOf('Франция · Франиця'), 'Франция');
    expect(placeOf('LTE-Антиглушилка №6 · запасной'), 'LTE-Антиглушилка');
    expect(placeOf('Обход Ёлка 4'), 'Обход Ёлка');
  });

  test(
    'grouped by place, the fastest place and server first, silent ones last',
    () {
      final g = groupServers([
        (tag: '🇳🇱 Нидерланды 1', delay: 90),
        (tag: '🇩🇪 Германия', delay: null),
        (tag: '🇳🇱 Нидерланды 2', delay: 60),
        (tag: '🇨🇿 Чехия', delay: 70),
      ]);
      expect(g.map((x) => x.name), ['Нидерланды', 'Чехия', 'Германия']);
      expect(g.first.servers.map((s) => s.delay), [60, 90]);
      expect(g.first.best, 60);
    },
  );

  test('the word for a number of servers', () {
    expect(serversWord(1), '1 сервер');
    expect(serversWord(3), '3 сервера');
    expect(serversWord(11), '11 серверов');
    expect(serversWord(71), '71 сервер');
  });
}

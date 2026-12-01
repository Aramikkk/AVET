import 'package:avet/data/server_name.dart';
import 'package:avet/state/engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// The countries' switches decide for each network on its own: switching Russia off for mobile data leaves Wi-Fi as
/// it was, and "the world without Russia and Belarus" only switches those two off in both lists.
void main() {
  test('a country off on mobile data stays as it was on Wi-Fi', () {
    final r = RuleSettings.fromJson({
      'regionV': 2,
      'hidden': <String>[],
      'hiddenLte': <String>[],
    });
    final lteOff = r.copyWith(hiddenLte: ['RU']);
    final back = RuleSettings.fromJson(lteOff.toJson());
    expect(back.hiddenLte, ['RU']);
    expect(back.hidden, isEmpty);
  });

  test(
    '"without Russia and Belarus" switches them off and on in both lists',
    () {
      final r = RuleSettings.fromJson({
        'regionV': 2,
        'hidden': ['SO'],
        'hiddenLte': ['KZ'],
      });
      final off = r.withoutCis(true);
      expect(off.hidden, ['SO', 'RU', 'BY']);
      expect(off.hiddenLte, ['KZ', 'RU', 'BY']);
      expect(off.cisOff, isTrue);
      final on = off.withoutCis(false);
      expect(on.hidden, ['SO']);
      expect(on.hiddenLte, ['KZ']);
      expect(on.cisOff, isFalse);
    },
  );

  test(
    'settings of before: Russia and Belarus, taken out by the old switch, are off on Wi-Fi now',
    () {
      final old = RuleSettings.fromJson({
        'hidden': ['SO'],
        'hiddenLte': ['KZ'],
      });
      expect(old.hidden, ['SO', 'RU', 'BY']);
      expect(old.hiddenLte, ['KZ']);
      // and once stored, nothing is added again
      final again = RuleSettings.fromJson(
        old.copyWith(hidden: ['SO']).toJson(),
      );
      expect(again.hidden, ['SO']);
    },
  );

  test(
    'mobile data: the whitelist and the spare servers of a country are switched apart',
    () {
      final r = RuleSettings.fromJson({
        'regionV': 2,
        'hidden': <String>[],
        'hiddenLte': <String>[],
        'hiddenSpare': ['RU'],
      });
      expect(
        [r.hiddenLte, r.hiddenSpare],
        [
          <String>[],
          ['RU'],
        ],
      );
      // settings of before: the one list was for both kinds, the spare ones begin as it was
      final old = RuleSettings.fromJson({
        'regionV': 2,
        'hiddenLte': ['RU', 'KZ'],
      });
      expect(old.hiddenSpare, ['RU', 'KZ']);
      expect(old.withoutCis(true).hiddenSpare, ['RU', 'KZ', 'BY']);
    },
  );

  test('a country off in one subscription is not off in another', () {
    final r = RuleSettings.fromJson({
      'regionV': 2,
      'hidden': ['BY'],
      'hiddenLte': <String>[],
      'hiddenSpare': <String>[],
    });
    final sigma = SubInfo('https://sigma.example.org/1')..offLte = ['RU'];
    final atlanta = SubInfo('https://atlanta.example.org/1');
    expect(sigma.offLteOr(r), ['RU']);
    expect(atlanta.offLteOr(r), isEmpty);
    // a subscription with no switches of its own yet follows the general lists of before
    expect(atlanta.offOr(r), ['BY']);
    // and it keeps its own once stored
    final back = SubInfo.fromJson(sigma.toJson());
    expect(
      [back.offLte, back.off],
      [
        ['RU'],
        null,
      ],
    );
  });

  test(
    'a bypass server under the Russian flag that names no Russia is the European Union, by its own name',
    () {
      final eu = ServerName.of('🇷🇺 Обход Европа 1 · БС');
      expect(
        [eu.flag, eu.country, eu.title, eu.whitelist],
        ['🇪🇺', 'Евросоюз', 'Обход Европа 1', true],
      );
      // one that says Russia stays in Russia; an ordinary one is as before
      expect(ServerName.of('🇷🇺 LTE Only - Россия').country, 'Россия');
      expect(ServerName.of('🇷🇺 Москва').country, 'Россия');
    },
  );
}

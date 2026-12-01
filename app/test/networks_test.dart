import 'package:avet/config/config_builder.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/data/server_name.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _s(String tag) => {
  'type': 'vless',
  'tag': tag,
  'server': 'x',
  'server_port': 443,
};

void main() {
  test('whitelist servers are told by their names', () {
    expect(Networks.isMobileOnly('🇷🇺 LTE Only - Россия'), isTrue);
    expect(Networks.isMobileOnly('LTE #1.0'), isTrue);
    expect(Networks.isMobileOnly('Швеция · БС'), isTrue);
    expect(Networks.isMobileOnly('Белые списки - Германия'), isTrue);
    expect(Networks.isMobileOnly('🇧🇬 Доступ - Болгария'), isFalse);
    expect(Networks.isMobileOnly('Бельгия'), isFalse);
    // other providers' words for them
    expect(Networks.isMobileOnly('🇫🇮 Антиглушилка - Финляндия'), isTrue);
    expect(Networks.isMobileOnly('Антиглушилка Швеция 2'), isTrue);
    expect(Networks.isMobileOnly('🇩🇪 Обход - Германия'), isTrue);
    expect(Networks.isMobileOnly('Германия (обход)'), isTrue);
    expect(Networks.isMobileOnly('🇳🇱 Нидерланды Обходной'), isTrue);
    // "белые списки" in every case, and the English one however it is joined
    expect(Networks.isMobileOnly('Для белых списков - Германия'), isTrue);
    expect(Networks.isMobileOnly('Сервер белого списка 2'), isTrue);
    expect(Networks.isMobileOnly('Белый список #2'), isTrue);
    expect(Networks.isMobileOnly('White-list DE'), isTrue);
    expect(Networks.isMobileOnly('white_list NL'), isTrue);
    expect(Networks.isMobileOnly('🇩🇪 Белград'), isFalse);
  });

  test('Wi-Fi gets the regular servers, mobile data the whitelist ones', () {
    final all = [
      _s('Доступ - Германия'),
      _s('LTE Only - Швеция'),
      _s('Доступ - Финляндия'),
      _s('LTE #2.0'),
    ];
    expect(Networks.serversFor(all, NetworkKind.wifi).map((s) => s['tag']), [
      'Доступ - Германия',
      'Доступ - Финляндия',
    ]);
    expect(Networks.serversFor(all, NetworkKind.mobile).map((s) => s['tag']), [
      'LTE Only - Швеция',
      'LTE #2.0',
    ]);
  });

  test('a network with no servers of its own gets all of them', () {
    final regular = [_s('Германия'), _s('Финляндия')];
    expect(Networks.serversFor(regular, NetworkKind.mobile).length, 2);
    final whitelist = [_s('LTE Only - Швеция')];
    expect(Networks.serversFor(whitelist, NetworkKind.wifi).length, 1);
  });

  test(
    'mobile data: the whitelist servers first, the ordinary ones after them as spares, preferred by a wide margin',
    () {
      final all = [
        _s('Доступ - Германия'),
        _s('LTE Only - Швеция'),
        _s('Доступ - Финляндия'),
        _s('LTE #2.0'),
      ];
      final mobile = Networks.mobileWithSpares(all);
      expect(mobile.map((s) => s['tag']), [
        'LTE Only - Швеция',
        'LTE #2.0',
        'Доступ - Германия',
        'Доступ - Финляндия',
      ]);
      // the whitelist ones are the preferred ones of mobile data's Auto: a spare one only when none of them answers
      final config = ConfigBuilder.buildForNetworks(
        wifi: Networks.serversFor(all, NetworkKind.wifi),
        mobile: mobile,
        priority: const ['Доступ - Германия'],
        priorityWifi: 100,
        priorityMobile: Networks.spareMargin,
        priorityMobileTags: const ['LTE Only - Швеция', 'LTE #2.0'],
      );
      final auto = (config['outbounds']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((o) => o['tag'] == ConfigBuilder.autoFor('mobile'));
      expect(auto['priority_tags'], ['LTE Only - Швеция', 'LTE #2.0']);
      expect(auto['priority_margin'], Networks.spareMargin);
      final wifi = (config['outbounds']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((o) => o['tag'] == ConfigBuilder.autoFor('wifi'));
      expect(wifi['priority_tags'], ['Доступ - Германия']);
      // a subscription without whitelist servers: all of them, as before
      final regular = [_s('Германия'), _s('Финляндия')];
      expect(Networks.mobileWithSpares(regular).length, 2);
    },
  );

  test(
    'a server named "антиглушилка" or "обход" shows as its country with "БС"',
    () {
      final a = ServerName.of('🇫🇮 Антиглушилка - Финляндия');
      expect(
        [a.title, a.whitelist, a.label],
        ['Финляндия', true, 'Финляндия · БС'],
      );
      final b = ServerName.of('🇩🇪 Обход - Германия');
      expect([b.title, b.whitelist], ['Германия', true]);
      final c = ServerName.of('Обход - Латвия');
      expect([c.title, c.whitelist], ['Латвия', true]);
      expect(ServerName.of('🇩🇪 Доступ - Германия').whitelist, isFalse);
    },
  );

  test(
    'mobile data: the spare servers only of the subscriptions whose switch lets them',
    () {
      final all = [
        _s('LTE Only - Швеция'),
        _s('Доступ - Германия'),
        _s('Другая - Польша'),
      ];
      final mobile = Networks.mobileWithSpares(
        all,
        spare: (tag) => tag.startsWith('Другая'),
      );
      expect(mobile.map((s) => s['tag']), [
        'LTE Only - Швеция',
        'Другая - Польша',
      ]);
    },
  );

  test(
    'a bypass server under a Russian flag is told by where it leads or by its own words',
    () {
      String title(String tag) => ServerName.of(tag).title;
      // the way out, by a second flag or by the name of a country
      expect(title('🇷🇺 → 🇩🇪 Обход'), 'Россия → Германия');
      expect(title('🇷🇺 Обход - Финляндия 2'), 'Россия → Финляндия 2');
      // its own words, when it does not name a country
      // (a bypass server that names no country is the European Union, by its own name: see region_test)
      expect(title('🇷🇺 Обход МТС 1'), 'Обход МТС 1');
      expect(title('🇷🇺 Москва'), 'Россия · Москва');
      // nothing to add: as before
      expect(title('🇷🇺 Обход 3'), 'Обход 3');
      expect(title('🇩🇪 Доступ - Германия'), 'Германия');
      expect(title('🇫🇮 LTE Only - Финляндия + ТМОБ'), 'Финляндия');
      expect(title('🇸🇪 Доступ - Швеция 2 § 15'), 'Швеция 2');
      // the lists of countries name the country alone
      expect(ServerName.of('🇷🇺 → 🇩🇪 Обход').country, 'Россия');
      expect(ServerName.of('🇷🇺 Обход МТС 1').country, 'Евросоюз');
    },
  );
}

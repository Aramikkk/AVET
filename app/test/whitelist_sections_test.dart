import 'dart:convert';

import 'package:avet/config/networks.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/subscription/fetch.dart';
import 'package:avet/subscription/links.dart';
import 'package:flutter_test/flutter_test.dart';

/// Remnawave's panels tell the whitelist servers by a description ("Для LTE (белые списки)") and by a section header
/// ("━━ ОБХОД ━━"), not by the servers' names: the app has to see them as whitelist ones all the same.
void main() {
  String b64(String s) => base64.encode(utf8.encode(s));
  const id = '11111111-2222-3333-4444-555555555555';
  String link(String host, int port, String name, String description) =>
      'vless://$id@$host:$port?security=none&type=tcp#${Uri.encodeComponent(name)}?serverDescription=${b64(description)}';

  test(
    'links: the section and the description make the bypass servers whitelist ones',
    () {
      final body = [
        link('127.0.0.1', 1, '━━ ОСНОВНЫЕ ━━', 'Для WiFi'),
        link('de.example.org', 443, '🇩🇪 Германия', 'Для WiFi (не тратит ГБ)'),
        link('127.0.0.1', 1, '━━ ОБХОД ━━', 'Для LTE (белые списки)'),
        link('fi.example.org', 443, '🇫🇮 Финляндия', 'Для LTE (белые списки)'),
        // a server under the section with no description of its own
        'vless://$id@se.example.org:443?security=none&type=tcp#${Uri.encodeComponent('🇸🇪 Швеция')}',
      ].join('\n');
      final servers = Links.parseSubscription(body);
      final real = [
        for (final s in servers)
          if (!SubscriptionFetch.isDecoyServer(s)) '${s['tag']}',
      ];
      expect(real, [
        '🇩🇪 Германия',
        '🇫🇮 Финляндия · БС',
        '🇸🇪 Швеция · БС',
      ]);
      expect(real.map(Networks.isMobileOnly), [false, true, true]);
    },
  );

  test('Clash: the proxies of a whitelist group are whitelist ones', () {
    const body =
        '''
proxies:
  - name: "🇩🇪 Германия"
    type: vless
    server: de.example.org
    port: 443
    uuid: $id
  - name: "🇫🇮 Финляндия"
    type: vless
    server: fi.example.org
    port: 443
    uuid: $id
proxy-groups:
  - name: "Обход БС"
    type: select
    proxies:
      - "🇫🇮 Финляндия"
  - name: "→ Remnawave"
    type: select
    proxies:
      - "🇩🇪 Германия"
      - "🇫🇮 Финляндия"
''';
    final tags = [for (final s in Links.parseSubscription(body)) '${s['tag']}'];
    expect(tags, ['🇩🇪 Германия', '🇫🇮 Финляндия · БС']);
  });

  test(
    'JSON configs: a config with no server is a header, the ones after it are under it',
    () {
      Map<String, Object?> config(String remarks, {String? host}) => {
        'remarks': remarks,
        'outbounds': [
          if (host == null)
            {'tag': 'proxy', 'protocol': 'freedom'}
          else
            {
              'tag': 'proxy',
              'protocol': 'vless',
              'settings': {
                'vnext': [
                  {
                    'address': host,
                    'port': 443,
                    'users': [
                      {'id': id, 'encryption': 'none'},
                    ],
                  },
                ],
              },
              'streamSettings': {'network': 'tcp', 'security': 'none'},
            },
          {'tag': 'direct', 'protocol': 'freedom'},
        ],
      };
      final body = jsonEncode([
        config('━ ОСНОВНЫЕ СЕРВЕРЫ VPN ━'),
        config('🇩🇪 Германия', host: 'de.example.org'),
        config('━━━━ ОБХОД БС ━━━━'),
        config('🇫🇮 Финляндия', host: 'fi.example.org'),
      ]);
      final real = [
        for (final s in Links.parseSubscription(body))
          if (!SubscriptionFetch.isDecoyServer(s)) '${s['tag']}',
      ];
      expect(real, ['🇩🇪 Германия', '🇫🇮 Финляндия · БС']);
    },
  );

  test('the device limit in words of this provider is known as such', () {
    final body = [
      link('0.0.0.0', 1, 'Достигнут предел', 'Для WiFi'),
      link('0.0.0.0', 1, 'количества устройств', 'Для WiFi'),
    ].join('\n');
    expect(
      SubscriptionFetch.messages(body).join(' '),
      'Достигнут предел количества устройств',
    );
  });

  test(
    'a subscription keeps the countries marked as whitelist ones, and keeps all when it moves',
    () {
      final sub = SubInfo(
        'https://old.example.org/abc',
        custom: 'Мой',
        hours: 6,
      )..bs.add('FI');
      final back = SubInfo.fromJson((sub..spares = false).toJson());
      expect(back.bs, ['FI']);
      expect(back.spares, isFalse);
      expect(
        SubInfo.fromJson(SubInfo('https://x.example.org/1').toJson()).spares,
        isNull,
      );
      final moved = back.movedTo('https://new.example.org/abc');
      expect(
        [moved.url, moved.custom, moved.hours, moved.bs],
        [
          'https://new.example.org/abc',
          'Мой',
          6,
          ['FI'],
        ],
      );
    },
  );

  test(
    'section headers of a subscription with servers are no words of the provider',
    () {
      final body = [
        link('127.0.0.1', 1, '━━ ОБХОД ━━', 'Для LTE (белые списки)'),
        link('fi.example.org', 443, '🇫🇮 Финляндия', 'Для LTE (белые списки)'),
      ].join(String.fromCharCode(10));
      expect(SubscriptionFetch.messages(body), isEmpty);
    },
  );
}

import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/config/rules.dart';
import 'package:avet/platform/windows_config.dart';
import 'package:avet/routing/routing.dart';
import 'package:avet/subscription/links.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, Object?>> _rules(String config) => [
  for (final r in (jsonDecode(config)['route'] as Map)['rules'] as List)
    Map<String, Object?>.from(r as Map),
];

void main() {
  test('rules of Android apps and networks are made fit for Windows', () {
    final out = windowsConfig(
      jsonEncode({
        'route': {
          'rules': [
            {'action': 'sniff'},
            {
              'package_name': ['app.avet'],
              'domain': ['speed.cloudflare.com'],
              'outbound': 'select',
            },
            {
              'package_name': ['com.instagram.android'],
              'network_type': ['wifi'],
              'outbound': 'site-instagram-wifi',
            },
            {
              'domain_suffix': ['instagram.com'],
              'network_type': ['wifi'],
              'outbound': 'site-instagram-wifi',
            },
            {
              'domain_suffix': ['instagram.com'],
              'network_type': ['cellular'],
              'outbound': 'site-instagram-mobile',
            },
            {
              'package_name_regex': ['^ru\\.'],
              'outbound': 'direct',
            },
            {
              'network_type': ['wifi', 'ethernet', 'other'],
              'action': 'route',
              'outbound': 'direct',
            },
          ],
          'final': 'select',
        },
      }),
    );
    expect(_rules(out), [
      {'action': 'sniff'},
      {
        'domain': ['speed.cloudflare.com'],
        'outbound': 'select',
        'process_path_regex': [r'(?i)(^|[\\/])avet\.exe$'],
      },
      {
        'domain_suffix': ['instagram.com'],
        'outbound': 'site-instagram-wifi',
      },
    ]);
    // "the rest of Wi-Fi goes direct" became what happens to the rest
    expect((jsonDecode(out)['route'] as Map)['final'], 'direct');
  });

  test(
    'nothing of the mobile network is left: neither its groups nor its servers',
    () {
      final out =
          jsonDecode(
                windowsConfig(
                  jsonEncode({
                    'outbounds': [
                      {
                        'type': 'selector',
                        'tag': 'select',
                        'outbounds': [
                          'auto-wifi',
                          'auto-mobile',
                          'Germany',
                          'DE БС',
                        ],
                      },
                      {
                        'type': 'urltest',
                        'tag': 'auto-wifi',
                        'outbounds': ['Germany'],
                      },
                      {
                        'type': 'urltest',
                        'tag': 'auto-mobile',
                        'outbounds': ['DE БС', 'Germany'],
                      },
                      {'type': 'trojan', 'tag': 'Germany'},
                      {'type': 'trojan', 'tag': 'DE БС'},
                      {'type': 'direct', 'tag': 'direct'},
                    ],
                  }),
                ),
              )
              as Map;
      final all = out['outbounds'] as List;
      expect(
        [for (final o in all) (o as Map)['tag']],
        ['select', 'auto-wifi', 'Germany', 'direct'],
      );
      expect((all.first as Map)['outbounds'], ['auto-wifi', 'Germany']);
    },
  );

  test('a subscription of whitelist servers only keeps them', () {
    final out =
        jsonDecode(
              windowsConfig(
                jsonEncode({
                  'outbounds': [
                    {
                      'type': 'selector',
                      'tag': 'select',
                      'outbounds': ['auto-wifi', 'auto-mobile', 'DE БС'],
                    },
                    {
                      'type': 'urltest',
                      'tag': 'auto-wifi',
                      'outbounds': ['DE БС'],
                    },
                    {
                      'type': 'urltest',
                      'tag': 'auto-mobile',
                      'outbounds': ['DE БС'],
                    },
                    {'type': 'trojan', 'tag': 'DE БС'},
                  ],
                }),
              ),
            )
            as Map;
    expect(
      [for (final o in out['outbounds'] as List) (o as Map)['tag']],
      ['select', 'auto-wifi', 'DE БС'],
    );
  });

  final core = File('../core/bin/avet-core.exe');
  test(
    'a full config, made fit, is taken by the core',
    () async {
      final servers = Links.parseSubscription(
        [
          'trojan://p@a.example.com:443#🇩🇪 Germany',
          'trojan://p@b.example.com:443#🇫🇮 Finland LTE only',
          'trojan://p@c.example.com:443#🇺🇸 USA',
        ].join('\n'),
      );
      final names = [for (final s in servers) s['tag']! as String];
      final built = Routing.apply(
        Rules.apply(
          ConfigBuilder.buildForNetworks(
            // (as the app gives them: the ordinary ones to Wi-Fi)
            wifi: Networks.serversFor(servers, NetworkKind.wifi),
            mobile: servers,
            controlSecret: 's',
          ),
          const RuleOptions(
            siteGroups: true,
            siteGroupsLte: true,
            customApps: ['com.example.app'],
            userSites: [(domain: 'example.com', vpn: true)],
            aiGroup: true,
          ),
          wifi: [
            for (final s in Networks.serversFor(servers, NetworkKind.wifi))
              s['tag']! as String,
          ],
          mobile: names,
        ),
        blockedOnly: true,
      );
      final fit = windowsConfig(jsonEncode(built));
      expect(fit, isNot(contains('package_name')));
      expect(fit, isNot(contains('network_type')));
      expect(fit, isNot(contains('-mobile')));
      expect(fit, isNot(contains('LTE only')));
      final dir = Directory.systemTemp.createTempSync('avet');
      final file = File('${dir.path}/c.json')..writeAsStringSync(fit);
      final r = await Process.run(core.absolute.path, [
        'check',
        '-c',
        file.path,
        '-D',
        dir.path,
      ]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    },
    skip: core.existsSync() ? false : 'no core built',
  );
}

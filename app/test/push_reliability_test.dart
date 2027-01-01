import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:avet/config/rules.dart';
import 'package:avet/platform/windows_config.dart';
import 'package:avet/routing/routing.dart';
import 'package:avet/state/slow_auto.dart';
import 'package:avet/subscription/links.dart';
import 'package:flutter_test/flutter_test.dart';

final _servers = Links.parseSubscription(
  [
    'vless://11111111-1111-1111-1111-111111111111@de.example.com:443?security=none#Germany',
    'trojan://p@fi.example.com:443#LTE Only - Finland',
    'ss://YWVzLTI1Ni1nY206cGFzcw==@nl.example.com:8388#Netherlands',
    'hysteria2://pass@se.example.com:443#Sweden',
  ].join('\n'),
);

Map<String, Object?> _base() => ConfigBuilder.buildForNetworks(
  wifi: [_servers[0], _servers[2], _servers[3]],
  mobile: [_servers[1]],
);

List<Map> _rules(Map<String, Object?> c) =>
    ((c['route']! as Map)['rules']! as List).cast<Map>();

void main() {
  test(
    'Routing.apply routes FCM domains and GMS 5228-5230 direct on Wi-Fi before googleProxy',
    () {
      final c = Routing.apply(_base());
      final rules = _rules(c);
      final fcmDomainIdx = rules.indexWhere(
        (r) =>
            r['outbound'] == ConfigBuilder.directTag &&
            (r['domain'] as List?)?.contains('mtalk.google.com') == true,
      );
      final fcmPortIdx = rules.indexWhere(
        (r) =>
            r['outbound'] == ConfigBuilder.directTag &&
            (r['package_name'] as List?)?.contains('com.google.android.gms') ==
                true &&
            (r['port'] as List?)?.contains(5228) == true,
      );
      final fcmAnyAppPortIdx = rules.indexWhere(
        (r) =>
            r['outbound'] == ConfigBuilder.directTag &&
            r['network'] == 'tcp' &&
            r['package_name'] == null &&
            (r['port'] as List?)?.contains(5228) == true,
      );
      final socialIdx = rules.indexWhere(
        (r) =>
            r['outbound'] == ConfigBuilder.selectTag &&
            (r['package_name'] as List?)?.contains('com.whatsapp') == true,
      );
      final googleDomainIdx = rules.indexWhere(
        (r) =>
            r['outbound'] == ConfigBuilder.selectTag &&
            (r['domain_suffix'] as List?)?.contains('google.com') == true,
      );
      final googleAppIdx = rules.indexWhere(
        (r) =>
            r['outbound'] == ConfigBuilder.selectTag &&
            r['package_name_regex'] != null,
      );

      expect(fcmDomainIdx, isNonNegative);
      expect(fcmPortIdx, isNonNegative);
      expect(fcmAnyAppPortIdx, isNonNegative);
      expect(socialIdx, isNonNegative);
      expect(googleDomainIdx, isNonNegative);
      expect(googleAppIdx, isNonNegative);
      expect(fcmDomainIdx, lessThan(googleDomainIdx));
      expect(fcmDomainIdx, lessThan(googleAppIdx));
      expect(fcmPortIdx, lessThan(googleDomainIdx));
      expect(fcmPortIdx, lessThan(googleAppIdx));
      expect(fcmAnyAppPortIdx, greaterThan(socialIdx));
      expect(fcmAnyAppPortIdx, lessThan(googleDomainIdx));
      expect(fcmAnyAppPortIdx, lessThan(googleAppIdx));
      expect(rules[fcmAnyAppPortIdx]['network_type'], [
        'wifi',
        'ethernet',
        'other',
      ]);
      expect(rules[fcmAnyAppPortIdx]['port'], [5228, 5229, 5230]);
      expect(rules[fcmAnyAppPortIdx]['ip_cidr'], Routing.fcmGoogleCidrs);

      final dnsRules = ((c['dns']! as Map)['rules']! as List).cast<Map>();
      expect(
        dnsRules.any(
          (r) =>
              r['server'] == 'local' &&
              (r['domain'] as List?)?.contains('mtalk.google.com') == true &&
              (r['network_type'] as List?)?.contains('wifi') == true,
        ),
        isTrue,
      );

      expect(rules[fcmDomainIdx]['network_type'], [
        'wifi',
        'ethernet',
        'other',
      ]);
      expect(rules[fcmPortIdx]['network_type'], ['wifi', 'ethernet', 'other']);
      expect(rules[fcmPortIdx]['port'], [5228, 5229, 5230]);
      expect((rules[fcmDomainIdx]['domain'] as List), containsAll(fcmDomains));
    },
  );

  test(
    'Routing.apply does not inject FCM direct rules when list and blockedOnly are off',
    () {
      final c = Routing.apply(_base(), list: false, blockedOnly: false);
      final rules = _rules(c);
      expect(
        rules.any(
          (r) => (r['domain'] as List?)?.contains('mtalk.google.com') == true,
        ),
        isFalse,
      );
      expect(
        rules.any(
          (r) =>
              (r['package_name'] as List?)?.contains(
                'com.google.android.gms',
              ) ==
              true,
        ),
        isFalse,
      );
      // Every non-domain 5228-5230 rule surviving on Windows MUST be scoped to Google ip_cidr.
      for (final r in rules) {
        if ((r['port'] as List?)?.contains(5228) == true) {
          expect(r['ip_cidr'], isNotEmpty);
        }
      }
    },
  );

  test(
    'windowsConfig keeps FCM domain rule direct without changing route final and drops GMS rule',
    () {
      final c = Routing.apply(_base());
      final adapted = jsonDecode(windowsConfig(jsonEncode(c))) as Map;
      final route = adapted['route'] as Map;
      final rules = (route['rules'] as List).cast<Map>();

      expect(route['final'], ConfigBuilder.selectTag);
      final fcm = rules.where(
        (r) => (r['domain'] as List?)?.contains('mtalk.google.com') == true,
      );
      expect(fcm.length, 1);
      expect(fcm.first['outbound'], ConfigBuilder.directTag);
      expect(fcm.first.containsKey('network_type'), isFalse);

      expect(
        rules.any(
          (r) =>
              (r['package_name'] as List?)?.contains(
                'com.google.android.gms',
              ) ==
              true,
        ),
        isFalse,
      );
      // Every non-domain 5228-5230 rule surviving on Windows MUST be scoped to Google ip_cidr.
      for (final r in rules) {
        if ((r['port'] as List?)?.contains(5228) == true) {
          expect(r['ip_cidr'], isNotEmpty);
        }
      }
    },
  );

  test(
    'ConfigBuilder.addTcpKeepAlive sets defaults on proxy outbounds and respects exclusions/overrides',
    () {
      final c = _base();
      final outbounds = (c['outbounds']! as List).cast<Map<String, Object?>>();
      outbounds.add({
        'type': 'vless',
        'tag': 'disabled-ka',
        'server': 'x.example.com',
        'server_port': 443,
        'uuid': '22222222-2222-2222-2222-222222222222',
        'disable_tcp_keep_alive': true,
      });
      outbounds.add({
        'type': 'trojan',
        'tag': 'custom-ka',
        'server': 'y.example.com',
        'server_port': 443,
        'password': 'secret',
        'tcp_keep_alive': '45s',
        'tcp_keep_alive_interval': '15s',
      });
      outbounds.add({'type': 'block', 'tag': 'block'});
      outbounds.add({'type': 'dns', 'tag': 'dns-out'});

      ConfigBuilder.addTcpKeepAlive(c);

      for (final o in outbounds) {
        final type = o['type'];
        final tag = o['tag'];
        if (const {
          'selector',
          'urltest',
          'block',
          'dns',
        }.contains(type)) {
          expect(o.containsKey('tcp_keep_alive'), isFalse, reason: '$tag');
          expect(
            o.containsKey('tcp_keep_alive_interval'),
            isFalse,
            reason: '$tag',
          );
        } else if (tag == 'disabled-ka') {
          expect(o.containsKey('tcp_keep_alive'), isFalse);
          expect(o.containsKey('tcp_keep_alive_interval'), isFalse);
        } else if (tag == 'custom-ka') {
          expect(o['tcp_keep_alive'], '45s');
          expect(o['tcp_keep_alive_interval'], '15s');
        } else {
          expect(o['tcp_keep_alive'], '90s', reason: '$tag');
          expect(o['tcp_keep_alive_interval'], '30s', reason: '$tag');
        }
      }
    },
  );

  test('SlowAuto.reset clears consecutive slow counters', () {
    final s = SlowAuto();
    expect(s.due(700, 'de'), isFalse);
    expect(s.due(700, 'de'), isFalse);
    s.reset();
    // After reset, a single 700ms probe must not hit the 3-in-a-row threshold.
    expect(s.due(700, 'de'), isFalse);
    expect(s.due(700, 'de'), isFalse);
    expect(s.due(700, 'de'), isTrue);
  });

  final singbox = Platform.environment['SINGBOX'];
  test(
    'sing-box accepts full config with FCM Wi-Fi rules and TCP keepalive',
    () async {
      final c = Routing.apply(
        Rules.apply(
          _base(),
          const RuleOptions(siteGroups: true, siteGroupsLte: true),
          wifi: ['Germany', 'Netherlands', 'Sweden'],
          mobile: ['LTE Only - Finland'],
        ),
        list: true,
        blockedOnly: true,
      );
      ConfigBuilder.addTcpKeepAlive(c);
      ConfigBuilder.addTcpPing(c);
      final file = File('${Directory.systemTemp.path}/avet-check-push.json')
        ..writeAsStringSync(jsonEncode(c));
      final r = await Process.run(singbox!, ['check', '-c', file.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    },
    skip: singbox == null ? 'SINGBOX not set' : false,
  );
}

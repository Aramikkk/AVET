import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names that go direct are asked of the phone\'s own DNS', () async {
    final config = <String, Object?>{
      'dns': {
        'servers': [
          {
            'type': 'https',
            'tag': 'remote',
            'server': '8.8.8.8',
            'detour': 'select',
          },
          {'type': 'local', 'tag': 'local'},
        ],
        'rules': [
          {'clash_mode': 'Direct', 'server': 'local'},
        ],
        'final': 'remote',
      },
      'route': {
        'rules': [
          {
            'domain_suffix': ['ya.ru', 'sber.ru'],
            'action': 'route',
            'outbound': 'direct',
          },
          {
            'domain': ['api.example.ru'],
            'outbound': 'direct',
          },
          // not by name alone: left out
          {
            'package_name': ['ru.app'],
            'action': 'route',
            'outbound': 'direct',
          },
          {
            'network_type': ['wifi'],
            'action': 'route',
            'outbound': 'direct',
          },
          {
            'domain_suffix': ['blocked.com'],
            'action': 'route',
            'outbound': 'select',
          },
        ],
      },
    };
    ConfigBuilder.localDnsForDirect(config);
    final rules = (config['dns']! as Map)['rules'] as List;
    expect(rules.length, 2);
    final added = rules.last as Map;
    expect(added['server'], 'local');
    expect(added['domain_suffix'], ['ya.ru', 'sber.ru']);
    expect(added['domain'], ['api.example.ru']);
    final singbox = Platform.environment['SINGBOX'];
    if (singbox != null) {
      final full = {
        ...config,
        'outbounds': [
          {'type': 'direct', 'tag': 'direct'},
          {
            'type': 'selector',
            'tag': 'select',
            'outbounds': ['direct'],
          },
        ],
        'route': {
          ...(config['route']! as Map),
          'default_domain_resolver': 'local',
        },
      };
      final f = File('${Directory.systemTemp.path}/avet-localdns.json')
        ..writeAsStringSync(jsonEncode(full));
      final r = await Process.run(singbox, ['check', '-c', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    }
  });
}

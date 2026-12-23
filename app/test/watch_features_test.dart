import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:avet/platform/windows_config.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/subscription/clash.dart';
import 'package:avet/subscription/fetch.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Clash.parse preserves unquoted scientific-like and zero-padded short-id', () {
    const yaml = '''
proxies:
  - name: "DE · Sci"
    type: vless
    server: example.com
    port: 443
    uuid: 11111111-1111-1111-1111-111111111111
    tls: true
    servername: example.com
    reality-opts:
      public-key: abcdef
      short-id: 1234e123
  - name: "NL · Zero"
    type: vless
    server: example.net
    port: 443
    uuid: 22222222-2222-2222-2222-222222222222
    tls: true
    servername: example.net
    reality-opts:
      public-key: abcdef
      short-id: 001234
''';
    final parsed = Clash.parse(yaml);
    expect(parsed.length, 2);
    final r0 = (parsed[0]['tls'] as Map)['reality'] as Map;
    final r1 = (parsed[1]['tls'] as Map)['reality'] as Map;
    expect(r0['short_id'], '1234e123');
    expect(r1['short_id'], '001234');
  });

  test('SubscriptionFetch.hwidFor is deterministic and isolated per host', () {
    final a1 = SubscriptionFetch.hwidFor('deadbeef', 'https://panel-a.example/sub/1');
    final a2 = SubscriptionFetch.hwidFor('deadbeef', 'https://PANEL-A.example/sub/2');
    final b = SubscriptionFetch.hwidFor('deadbeef', 'https://panel-b.example/sub/1');
    expect(a1.length, 32);
    expect(a1, a2);
    expect(a1, isNot(b));
    expect(a1, isNot('deadbeef'));
  });

  test('ConfigBuilder.build sets certificate.store to chrome', () {
    final cfg = ConfigBuilder.build(
      servers: [
        {'type': 'direct', 'tag': 's1'},
      ],
    );
    expect(cfg['certificate'], {'store': 'chrome'});
  });

  test('Engine.applyNetOptions adds IPv6 pre-sniff reject, route_exclude_address, and filters loopback DNS', () {
    final cfg = ConfigBuilder.build(
      servers: [
        {'type': 'direct', 'tag': 's1'},
      ],
    );
    Engine.applyNetOptions(
      cfg,
      const RuleSettings(
        ipv6: 0,
        directDns: '127.0.0.1',
        excludeCidrs: ['10.0.0.0/8', 'bad-cidr', '192.168.50.0/24'],
      ),
    );
    final rules = (cfg['route'] as Map)['rules'] as List;
    expect((rules.first as Map)['ip_version'], 6);
    expect((rules.first as Map)['action'], 'reject');
    expect((rules[1] as Map)['action'], 'sniff');

    final tun = ((cfg['inbounds'] as List).first) as Map;
    expect(tun['route_exclude_address'], ['10.0.0.0/8', '192.168.50.0/24']);

    final local = ((cfg['dns'] as Map)['servers'] as List)
        .firstWhere((e) => (e as Map)['tag'] == 'local') as Map;
    expect(local['type'], 'local');

    expect(Engine.isValidDnsIp('127.0.0.1'), isFalse);
    expect(Engine.isValidDnsIp('::1'), isFalse);
    expect(Engine.isValidDnsIp('0.0.0.0'), isFalse);
    expect(Engine.isValidDnsIp('1.1.1.1'), isTrue);
  });

  test('Engine.applyNetOptions omits IPv6 reject when IPv6 is enabled', () {
    final cfg = ConfigBuilder.build(
      servers: [
        {'type': 'direct', 'tag': 's1'},
      ],
    );
    Engine.applyNetOptions(cfg, const RuleSettings(ipv6: 1));
    final rules = (cfg['route'] as Map)['rules'] as List;
    expect(rules.any((r) => r is Map && r['ip_version'] == 6), isFalse);
  });

  test('windowsConfig converts process_name and app paths to case-insensitive process_path_regex', () {
    final raw = jsonEncode({
      'inbounds': [],
      'outbounds': [],
      'route': {
        'rules': [
          {'process_name': ['Steam.exe'], 'outbound': 'direct'},
          {'package_name': ['app.avet'], 'outbound': 'direct'},
        ],
      },
      'dns': {'rules': []},
    });
    final adapted = jsonDecode(windowsConfig(raw)) as Map;
    final rules = (adapted['route'] as Map)['rules'] as List;
    final r0 = rules[0] as Map;
    final r1 = rules[1] as Map;
    expect(r0.containsKey('process_name'), isFalse);
    expect(r0['process_path_regex'], ['(?i)(^|[\\\\/])Steam\\.exe\$']);
    expect(r1['process_path_regex'], ['(?i)(^|[\\\\/])avet\\.exe\$']);
    final pat = (r0['process_path_regex'] as List).first as String;
    expect(pat.startsWith('(?i)'), isTrue);
    final re = RegExp(pat.substring(4), caseSensitive: false);
    expect(re.hasMatch(r'C:\Program Files\Steam\steam.exe'), isTrue);
    expect(re.hasMatch(r'D:\STEAM.EXE'), isTrue);
  });

  test('Engine.isInsecureServer detects allowInsecure TLS servers', () {
    expect(Engine.isInsecureServer({'tls': {'enabled': true, 'insecure': true}}), isTrue);
    expect(Engine.isInsecureServer({'tls': {'enabled': true, 'insecure': false}}), isFalse);
    expect(Engine.isInsecureServer({'type': 'shadowsocks'}), isFalse);
  });

  test('SubscriptionFetch.fetch sends raw deviceId first and falls back to scoped hwid on split device-limit decoy', () async {
    final seenHwids = <String?>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    const deviceId = 'origdeviceid0123456789abcdef0123';
    final url = 'http://127.0.0.1:${server.port}/sub';
    final scoped = SubscriptionFetch.hwidFor(deviceId, url);
    expect(scoped, isNot(deviceId));

    final decoyBody = base64Encode(
      utf8.encode(
        'vless://11111111-1111-1111-1111-111111111111@0.0.0.0:1#${Uri.encodeComponent('Достигнут предел')}\n'
        'vless://11111111-1111-1111-1111-111111111111@0.0.0.0:1#${Uri.encodeComponent('количества устройств')}\n',
      ),
    );
    final realBody = base64Encode(
      utf8.encode(
        'vless://11111111-1111-1111-1111-111111111111@198.51.100.10:443?security=tls#${Uri.encodeComponent('🇩🇪 Германия')}\n',
      ),
    );

    server.listen((req) {
      final h = req.headers.value('x-hwid');
      seenHwids.add(h);
      req.response.statusCode = 200;
      if (h == deviceId) {
        req.response.write(decoyBody);
      } else if (h == scoped) {
        req.response.write(realBody);
      } else {
        req.response.write(decoyBody);
      }
      req.response.close();
    });

    final got = await SubscriptionFetch.fetch(url, deviceId: deviceId);
    expect(seenHwids.first, deviceId);
    expect(seenHwids, contains(scoped));
    expect(SubscriptionFetch.isDecoy(got.servers), isFalse);
    expect(got.servers.length, 1);
  });
}

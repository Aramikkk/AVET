import 'dart:convert';
import 'dart:io';

import 'package:avet/platform/windows_config.dart';
import 'package:avet/platform/windows_system.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'the speed past the VPN is measured; a source that fails gives way to the next',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        if (req.uri.path == '/gone') {
          req.response.statusCode = 404;
        } else {
          final block = List<int>.filled(1 << 20, 0);
          for (var i = 0; i < 3; i++) {
            req.response.add(block);
          }
        }
        try {
          await req.response.close();
        } catch (_) {}
      });
      final at = 'http://127.0.0.1:${server.port}';
      final speed = await directSpeed(sources: ['$at/gone', '$at/file']);
      expect(speed, isNotNull);
      expect(speed, greaterThan(1));
      expect(await directSpeed(sources: ['$at/gone']), isNull);
      await server.close(force: true);
    },
  );

  test("a file's SHA-256 is read", () async {
    final dir = Directory.systemTemp.createTempSync('avet');
    final file = File('${dir.path}/a b.txt')..writeAsStringSync('abc');
    expect(
      await fileSha256(file.path),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(await fileSha256('${dir.path}/none'), '');
  }, skip: !Platform.isWindows);

  test('Windows tells whether it starts AVET at the logon', () async {
    expect(await autostartOn(), isNotNull);
  }, skip: !Platform.isWindows);

  test(
    'chosen programs become rules by their paths, phone apps are dropped',
    () {
      final out =
          jsonDecode(
                windowsConfig(
                  jsonEncode({
                    'route': {
                      'rules': [
                        {
                          'package_name': [r'C:\Apps\a.exe', 'com.phone.app'],
                          'action': 'route',
                          'outbound': 'direct',
                        },
                      ],
                    },
                  }),
                ),
              )
              as Map;
      expect((out['route'] as Map)['rules'], [
        {
          'action': 'route',
          'outbound': 'direct',
          'process_path_regex': [r'(?i)^C:\\Apps\\a\.exe$'],
        },
      ]);
    },
  );

  test('a door that goes past the VPN is made for the speed test', () {
    final out =
        jsonDecode(
              windowsConfig(
                jsonEncode({
                  'inbounds': [
                    {'type': 'tun', 'tag': 'tun-in'},
                  ],
                  'route': {
                    'rules': [
                      {'action': 'sniff'},
                    ],
                  },
                }),
                directPort: 12399,
              ),
            )
            as Map;
    expect((out['inbounds'] as List).last, {
      'type': 'mixed',
      'tag': 'avet-direct',
      'listen': '127.0.0.1',
      'listen_port': 12399,
    });
    expect(((out['route'] as Map)['rules'] as List).first, {
      'inbound': ['avet-direct'],
      'action': 'route',
      'outbound': 'direct',
    });
  });
}

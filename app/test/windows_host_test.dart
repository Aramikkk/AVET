import 'dart:convert';
import 'dart:io';

import 'package:avet/platform/windows_host.dart';
import 'package:flutter_test/flutter_test.dart';

/// The core built by core/build-windows.sh; the tests are skipped where there is none (not Windows, not built).
const _core = '../core/bin/avet-core.exe';

Future<int> _freePort() async {
  final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = s.port;
  await s.close();
  return port;
}

String _config(int proxy, int control) => jsonEncode({
  'inbounds': [
    {
      'type': 'mixed',
      'tag': 'mixed-in',
      'listen': '127.0.0.1',
      'listen_port': proxy,
    },
  ],
  'outbounds': [
    {
      'type': 'selector',
      'tag': 'select',
      'outbounds': ['auto-wifi', 'direct'],
      'default': 'direct',
    },
    {
      'type': 'urltest',
      'tag': 'auto-wifi',
      'outbounds': ['direct'],
    },
    {'type': 'direct', 'tag': 'direct'},
  ],
  'route': {'final': 'select'},
  'experimental': {
    'clash_api': {
      'external_controller': '127.0.0.1:$control',
      'secret': 'key',
    },
  },
});

Future<Map<String, Object?>> _get(int control, String path) async {
  final client = HttpClient()..findProxy = ((_) => 'DIRECT');
  try {
    final req = await client.getUrl(Uri.parse('http://127.0.0.1:$control$path'));
    req.headers.set('Authorization', 'Bearer key');
    final res = await req.close();
    return jsonDecode(await res.transform(utf8.decoder).join())
        as Map<String, Object?>;
  } finally {
    client.close(force: true);
  }
}

void main() {
  final skip = !Platform.isWindows || !File(_core).existsSync();
  late Directory dir;
  late WindowsHost host;

  setUp(() {
    // (a user's folder may have spaces and Cyrillic in its name)
    dir = Directory.systemTemp.createTempSync('avet хост ');
    host = WindowsHost(
      dir: dir.path,
      core: File(_core).absolute.path,
      version: ('1.0.0', 1),
    );
  });

  tearDown(() async {
    await host.handle('stop', null);
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<Map<Object?, Object?>> status() async =>
      (await host.handle('status', null))! as Map<Object?, Object?>;

  test('the core starts, carries traffic, takes Auto, and stops', () async {
    final proxy = await _freePort();
    final control = await _freePort();
    await host.handle('start', {
      'config': _config(proxy, control),
      'secret': 'key',
      'memoryMb': 500,
    });
    expect((await status())['running'], isTrue);
    expect((await status())['error'], isNull);
    expect((await _get(control, '/proxies/select'))['now'], 'auto-wifi');
    // the keys of the servers do not stay on disk
    expect(File('${dir.path}/run.json').existsSync(), isFalse);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) => r.response
      ..write('through')
      ..close());
    final client = HttpClient()..findProxy = ((_) => 'PROXY 127.0.0.1:$proxy');
    final res = await (await client.getUrl(
      Uri.parse('http://127.0.0.1:${server.port}/'),
    )).close();
    expect(await res.transform(utf8.decoder).join(), 'through');
    client.close(force: true);
    await server.close(force: true);

    await host.handle('stop', null);
    expect((await status())['running'], isFalse);
    await expectLater(_get(control, '/proxies'), throwsA(isA<Exception>()));
  }, skip: skip);

  test('a config the core refuses is said', () async {
    await host.handle('start', {
      'config': '{"inbounds":[{"type":"nothing"}]}',
      'secret': 'key',
      'memoryMb': 0,
    });
    expect((await status())['running'], isFalse);
    expect('${(await status())['error']}', isNotEmpty);
  }, skip: skip);

  test('the control\'s port taken by another program is said', () async {
    final other = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    await host.handle('start', {
      'config': _config(await _freePort(), other.port),
      'secret': 'key',
      'memoryMb': 0,
    });
    expect((await status())['running'], isFalse);
    expect('${(await status())['error']}', contains('занят'));
    await other.close();
  }, skip: skip);

  test('the folder, the version and what a computer has nothing to say of', () async {
    expect(await host.handle('dir', null), dir.path);
    expect(await host.handle('version', null), {'name': '1.0.0', 'code': 1});
    expect(await host.handle('prepare', null), isTrue);
    expect(await host.handle('askBattery', null), isNull);
    expect(await host.handle('batteryFree', null), isTrue);
  });
}

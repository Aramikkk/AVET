import 'dart:io';

import 'package:avet/platform/windows_binding.dart';
import 'package:avet/platform/windows_host.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('what the app says to avet/vpn is answered by the host', () async {
    final dir = Directory.systemTemp.createTempSync('avet').path;
    final host = WindowsHost(dir: dir, core: 'none', version: ('1.2.3', 7));
    final messenger = HostMessenger(
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger,
      host,
    );
    final channel = MethodChannel(
      HostMessenger.channel,
      const StandardMethodCodec(),
      messenger,
    );
    expect(await channel.invokeMethod<String>('dir'), dir);
    expect(await channel.invokeMapMethod<String, Object?>('version'), {
      'name': '1.2.3',
      'code': 7,
    });
    expect(
      (await channel.invokeMapMethod<String, Object?>('status'))!['running'],
      isFalse,
    );
    expect(await channel.invokeMethod<String>('homeCountry'), isNull);
    // the app's journal is written beside its other files
    await channel.invokeMethod<void>('diag', {'text': 'hello'});
    expect(File('$dir/diag.log').readAsStringSync(), contains('app: hello'));
    // a start with no core is an error said, not a crash
    await channel.invokeMethod<void>('start', {
      'config': '{}',
      'secret': 's',
      'memoryMb': 0,
    });
    expect(
      (await channel.invokeMapMethod<String, Object?>('status'))!['error'],
      isNotNull,
    );
  });
}

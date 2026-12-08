import 'dart:io';

import 'package:avet/state/engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a VPN switched on from outside is taken up, not shown as off', () async {
    final dir = Directory.systemTemp.createTempSync('avet_outside');
    var running = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('avet/vpn'), (call) async {
          if (call.method == 'dir') return dir.path;
          if (call.method == 'status') return {'running': running};
          return null;
        });
    final box = ProviderContainer();
    addTearDown(box.dispose);
    final engine = box.read(engineProvider.notifier);
    while (!box.read(engineProvider).ready) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(box.read(engineProvider).phase, Phase.off);

    // the tile in the shade starts the service while the app lives on
    File('${dir.path}/resume.json').writeAsStringSync('{"secret":"s"}');
    running = true;
    await engine.checkConnect();
    expect(box.read(engineProvider).phase, Phase.on);

    // the app's own stop: the service takes a moment to end, and is not taken up again meanwhile
    await engine.stop();
    await engine.checkConnect();
    expect(box.read(engineProvider).phase, Phase.off);
  });
}

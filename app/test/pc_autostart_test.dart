import 'dart:io';

import 'package:avet/state/engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the switch takes up the start with Windows made by the installer',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final dir = Directory.systemTemp.createTempSync('avet_autostart');
      final asked = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('avet/vpn'), (
            call,
          ) async {
            asked.add(call.method);
            if (call.method == 'dir') return dir.path;
            if (call.method == 'status') return {'running': false};
            if (call.method == 'autostartState') return true;
            return null;
          });
      final box = ProviderContainer();
      addTearDown(box.dispose);
      box.read(engineProvider.notifier);
      while (!box.read(engineProvider).rules.pcAutostart) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      // taken up, not made anew
      expect(asked, isNot(contains('autostart')));
    },
  );
}

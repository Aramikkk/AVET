import 'dart:io';

import 'package:avet/ui/home_atlas.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Atlas's home is all on one screen on a phone (no scrolling): a 411x915-point phone (a lower one scrolls).
void main() {
  testWidgets('Atlas fits a phone screen', (tester) async {
    final dir = Directory.systemTemp.createTempSync('avet');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('avet/vpn'), (
          call,
        ) async {
          if (call.method == 'dir') return dir.path;
          if (call.method == 'status') return {'running': false};
          return null;
        });
    tester.view.physicalSize = const Size(411, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: AtlasHome())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    // the whole screen, no list to scroll: the tiles and the chart take the room down to the bar
    expect(find.byType(Scrollable), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

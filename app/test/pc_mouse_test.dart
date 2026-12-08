import 'dart:io';

import 'package:avet/core/control.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/pc_mouse.dart';
import 'package:avet/ui/shell.dart';
import 'package:avet/ui/widgets.dart' show Sheen;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _names = ['🇩🇪 Германия', '🇸🇪 Швеция', '🇳🇱 Нидерланды'];
final _chosen = <String>[];

class _Fake extends Engine {
  @override
  EngineState build() => EngineState(
    ready: true,
    phase: Phase.on,
    rules: const RuleSettings(style: 3),
    subs: [SubInfo('https://example.com/s', title: 'AVET')],
    servers: [
      for (final n in _names)
        {'tag': n, 'type': 'vless', 'server': 'example.com'},
    ],
    states: [for (final (i, n) in _names.indexed) ServerState(n, 40 + i)],
    selected: 'auto',
    autoNow: _names.first,
  );

  @override
  Future<void> choose(String tag, {bool bolt = false}) async =>
      _chosen.add(tag);

  @override
  void watchSwiped(String tag) {}
}

Future<List<String>> _show(WidgetTester tester) async {
  final dir = Directory.systemTemp.createTempSync('avet');
  final left = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('avet/vpn'),
    (call) async => call.method == 'dir' ? dir.path : null,
  );
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'SystemNavigator.pop') left.add(call.method);
      return null;
    },
  );
  tester.view.physicalSize = const Size(1000, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [engineProvider.overrideWith(_Fake.new)],
      child: MaterialApp(
        navigatorKey: navigator,
        builder: (context, child) =>
            PcBack(navigator: navigator, child: child!),
        home: const Shell(),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  return left;
}

Future<void> _backButton(WidgetTester tester) async {
  final press = await tester.startGesture(
    const Offset(500, 200),
    kind: PointerDeviceKind.mouse,
    buttons: kBackMouseButton,
  );
  await press.up();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  // (the one clock of the backgrounds lives as long as the app)
  Sheen.clock.stop();
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.windows);

  testWidgets("the mouse's back goes home, and at home never closes the app", (
    tester,
  ) async {
    final left = await _show(tester);
    // the home tab's own button (the modes are on it only)
    bool atHome() => find.text('Глобально').hitTestable().evaluate().isNotEmpty;
    expect(atHome(), isTrue);
    await tester.tap(find.text('Статистика'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(atHome(), isFalse);
    await _backButton(tester);
    expect(atHome(), isTrue);
    await _backButton(tester);
    expect(left, isEmpty);
    expect(atHome(), isTrue);
    await _end(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the wheel over the card takes the next country', (tester) async {
    _chosen.clear();
    await _show(tester);
    final card = tester.getCenter(
      find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Deck'),
    );
    final wheel = TestPointer(1, PointerDeviceKind.mouse)..hover(card);
    await tester.sendEventToBinding(wheel.scroll(const Offset(0, 100)));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(_chosen, hasLength(1));
    await _end(tester);
    debugDefaultTargetPlatformOverride = null;
  });
}

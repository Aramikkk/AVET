import 'dart:io';

import 'package:avet/core/control.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/home_atlas.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Atlas's wide layouts (a car's screen, a foldable opened) with servers in them: the states the size test does not
/// reach, as it has no engine of its own.
const _names = [
  '🇩🇪 Германия',
  '🇸🇪 Швеция',
  '🇳🇱 Нидерланды',
  '🇫🇷 Франция',
  '🇨🇿 Чехия',
];

List<int> _delays = [40, 50, 60, 70, 80];
bool _sharing = false;

class _Fake extends Engine {
  @override
  EngineState build() => EngineState(
    ready: true,
    phase: Phase.on,
    rules: RuleSettings(sharing: _sharing),
    servers: [
      for (final n in _names)
        {'tag': n, 'type': 'vless', 'server': 'example.com'},
    ],
    states: [for (final (i, n) in _names.indexed) ServerState(n, _delays[i])],
    selected: 'auto',
    autoNow: _names.first,
  );

  void poll(List<int> delays) => state = state.copyWith(
    states: [for (final (i, n) in _names.indexed) ServerState(n, delays[i])],
  );
}

Future<List<String>> _show(WidgetTester tester, Size size) async {
  final dir = Directory.systemTemp.createTempSync('avet');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('avet/vpn'),
        (call) async => call.method == 'dir' ? dir.path : null,
      );
  final problems = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) =>
      problems.add(d.exceptionAsString().split('\n').first);
  addTearDown(() => FlutterError.onError = old);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [engineProvider.overrideWith(_Fake.new)],
      child: const MaterialApp(home: Scaffold(body: AtlasHome())),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  FlutterError.onError = old;
  return problems;
}

Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  testWidgets(
    'the servers beside the card keep their places while the delays move',
    (tester) async {
      _sharing = false;
      await _show(tester, const Size(1280, 600));
      double y(String name) => tester.getTopLeft(find.text(name).first).dy;
      expect(y('Швеция'), lessThan(y('Франция')));
      final engine =
          ProviderScope.containerOf(
                tester.element(find.byType(AtlasHome)),
              ).read(engineProvider.notifier)
              as _Fake;
      engine.poll([40, 90, 60, 45, 80]);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(
        y('Швеция'),
        lessThan(y('Франция')),
        reason: 'a server moved under the finger',
      );
      await _end(tester);
    },
  );

  for (final size in const [
    Size(960, 360),
    Size(915, 411),
    Size(1280, 600),
    Size(700, 740),
  ]) {
    testWidgets('sharing on: nothing runs over at $size', (tester) async {
      _sharing = true;
      expect(await _show(tester, size), isEmpty);
      await _end(tester);
    });
  }
}

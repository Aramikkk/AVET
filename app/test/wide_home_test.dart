import 'dart:io';

import 'package:avet/core/control.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/home_atlas.dart';
import 'package:avet/ui/wordmark.dart';
import 'package:flutter/foundation.dart';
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

/// a subscription just added: the VPN never ran, no server is known as the one in use
bool _fresh = false;
int _toggles = 0;

class _Fake extends Engine {
  @override
  EngineState build() => EngineState(
    ready: true,
    phase: _fresh ? Phase.off : Phase.on,
    rules: RuleSettings(sharing: _sharing),
    servers: [
      for (final n in _names)
        {'tag': n, 'type': 'vless', 'server': 'example.com'},
    ],
    states: _fresh
        ? const []
        : [for (final (i, n) in _names.indexed) ServerState(n, _delays[i])],
    selected: _fresh ? null : 'auto',
    autoNow: _fresh ? null : _names.first,
  );

  @override
  Future<void> toggle() async => _toggles++;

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

  // a computer's window is laid out as the opened foldable at any shape: the card in the middle, not split in halves
  for (final size in const [
    Size(800, 600),
    Size(1000, 760),
    Size(1920, 1040),
  ]) {
    testWidgets('on a computer the card stands in the middle at $size', (
      tester,
    ) async {
      _sharing = false;
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        expect(await _show(tester, size), isEmpty);
        // the card with the servers at its sides: in the middle, growing with the window but not across all of it
        final deck = tester.getRect(
          find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Deck'),
        );
        expect(deck.center.dx, closeTo(size.width / 2, 2));
        expect(deck.width, lessThanOrEqualTo(size.width));
        expect(deck.width, lessThanOrEqualTo(940 * 1.35 + 1));
        if (size.width > 1500) expect(deck.width, greaterThan(1000));
        await _end(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets(
    'on a computer every country stands beside the card before any has answered',
    (tester) async {
      _sharing = false;
      _fresh = true;
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await _show(tester, const Size(1000, 900));
        for (final n in _names) {
          expect(find.text(n.substring(n.indexOf(' ') + 1)), findsWidgets);
        }
        await _end(tester);
      } finally {
        _fresh = false;
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'on a computer with no subscription there is a button to add one',
    (tester) async {
      _sharing = false;
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        expect(await _show(tester, const Size(1000, 760)), isEmpty);
        expect(find.text('Добавить подписку'), findsOneWidget);
        await _end(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('and none on the phone', (tester) async {
    await _show(tester, const Size(700, 740));
    expect(find.text('Добавить подписку'), findsNothing);
    await _end(tester);
  });

  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets('before the first connection the card and its switch are there '
        '($platform)', (tester) async {
      _sharing = false;
      _fresh = true;
      _toggles = 0;
      debugDefaultTargetPlatformOverride = platform;
      try {
        await _show(tester, const Size(700, 740));
        await tester.tap(
          find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Capsule'),
        );
        await tester.pump();
        expect(_toggles, 1);
        await _end(tester);
      } finally {
        _fresh = false;
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('on a computer no network is named under a larger switch', (
    tester,
  ) async {
    _sharing = false;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      expect(await _show(tester, const Size(1000, 953)), isEmpty);
      expect(find.text('Сеть'), findsNothing);
      final capsule = tester.getRect(
        find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Capsule').first,
      );
      expect(capsule.width, greaterThan(140));
      await _end(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('on a computer the mark stands in the header, off the map', (
    tester,
  ) async {
    _sharing = false;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await _show(tester, const Size(1000, 953));
      final mark = tester.getCenter(find.byType(AppWordmark));
      final gear = tester.getCenter(find.byIcon(Icons.settings_rounded).first);
      expect(mark.dy, closeTo(gear.dy, 8));
      expect(mark.dx, closeTo(500, 2));
      await _end(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:avet/data/app_names.dart';
import 'package:avet/data/flows.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/app_icon.dart';
import 'package:avet/ui/topology_page.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Standard valid 1x1 transparent RGBA PNG.
final _tinyPngA = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

/// Second distinct valid 1x1 opaque PNG (just for identity/key tests).
final _tinyPngB = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99,
  0x3D, 0x1D, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
  0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FixedEngine extends Engine {
  _FixedEngine(this._initial, this._flows);

  final EngineState _initial;
  final FlowTracker _flows;

  @override
  FlowTracker get flows => _flows;

  @override
  EngineState build() => _initial;
}

void main() {
  const channel = MethodChannel('avet/vpn');

  late Directory tmpDir;

  setUp(() {
    AppNames.resetForTest();
    tmpDir = Directory.systemTemp.createTempSync('avet_icon_cache_test_');
  });

  Future<void> waitForFile(WidgetTester tester, File f) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 50; i++) {
        if (f.existsSync() && f.lengthSync() > 0) return;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
  }

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    AppNames.resetForTest();
    if (tmpDir.existsSync()) {
      for (var i = 0; i < 10; i++) {
        try {
          tmpDir.deleteSync(recursive: true);
          break;
        } on PathAccessException {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      }
    }
  });

  testWidgets('persists appMeta labels and PNG icons to disk and reloads instantaneously', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        calls.add(call.method);
        if (call.method == 'appMeta') {
          return {
            'labels': {'10284': 'TestApp'},
            'icons': {'10284': Uint8List.fromList(_tinyPngA)},
          };
        }
        return null;
      },
    );

    AppNames.initCache(tmpDir.path);
    expect(AppNames.needs('10284'), isTrue);

    final changed = await tester.runAsync(() => AppNames.resolve(['10284']));
    expect(changed, isTrue);
    expect(calls, ['appMeta']);
    expect(AppNames.label('10284'), 'TestApp');
    expect(AppNames.iconOf('10284'), _tinyPngA);

    // Wait briefly for async disk write to flush.
    final labelsFile = File('${tmpDir.path}/app_cache/labels.json');
    final iconFile = File(
      '${tmpDir.path}/app_cache/icons/b64_${base64Url.encode(utf8.encode('10284'))}.png',
    );
    await tester.runAsync(() async {
      for (var i = 0; i < 40; i++) {
        if (labelsFile.existsSync() && iconFile.existsSync()) break;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(labelsFile.existsSync(), isTrue);
    expect(iconFile.existsSync(), isTrue);
    expect(
      jsonDecode(labelsFile.readAsStringSync()),
      containsPair('10284', 'TestApp'),
    );

    // Simulate cold restart: clear in-memory caches and hydrate from disk with zero channel calls.
    calls.clear();
    AppNames.resetForTest();
    await tester.runAsync(() async {
      AppNames.initCache(tmpDir.path);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    expect(calls, isEmpty);
    expect(AppNames.label('10284'), 'TestApp');
    expect(AppNames.iconOf('10284'), _tinyPngA);
    // Hydrated entries remain eligible for one background refresh per session.
    expect(AppNames.needs('10284'), isTrue);
  });

  testWidgets('repeat resolve with identical data returns false and preserves Uint8List identity', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        if (call.method == 'appMeta') {
          return {
            'labels': {'10284': 'TestApp'},
            'icons': {'10284': Uint8List.fromList(_tinyPngA)},
          };
        }
        return null;
      },
    );

    AppNames.initCache(tmpDir.path);
    expect(await tester.runAsync(() => AppNames.resolve(['10284'])), isTrue);
    final firstRef = AppNames.iconOf('10284');
    expect(firstRef, isNotNull);

    await waitForFile(tester, File('${tmpDir.path}/app_cache/labels.json'));
    await waitForFile(
      tester,
      File(
        '${tmpDir.path}/app_cache/icons/b64_${base64Url.encode(utf8.encode('10284'))}.png',
      ),
    );

    // Simulate next app start hydrating from disk, then resolving identical fresh payload.
    AppNames.resetForTest();
    await tester.runAsync(() async {
      AppNames.initCache(tmpDir.path);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    final hydratedRef = AppNames.iconOf('10284');
    expect(hydratedRef, isNotNull);
    expect(identical(firstRef, hydratedRef), isFalse);

    final changed = await tester.runAsync(() => AppNames.resolve(['10284']));
    expect(changed, isFalse);
    expect(identical(AppNames.iconOf('10284'), hydratedRef), isTrue);
  });

  testWidgets('loadInstalledLabels prefers installedLabels channel method', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        calls.add(call.method);
        if (call.method == 'installedLabels') {
          return {'com.example.alpha': 'Alpha'};
        }
        return null;
      },
    );

    AppNames.initCache(tmpDir.path);
    await tester.runAsync(() => AppNames.loadInstalledLabels());
    await waitForFile(tester, File('${tmpDir.path}/app_cache/labels.json'));
    expect(calls, ['installedLabels']);
    expect(AppNames.label('com.example.alpha'), 'Alpha');
  });

  testWidgets('AppIcon uses canonical ResizeImage width 96 across sizes and distinct keys per app', (
    tester,
  ) async {
    final oldStyle = Palette.style;
    Palette.style = 4;
    addTearDown(() => Palette.style = oldStyle);

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        if (call.method == 'appMeta') {
          return {
            'labels': {'10001': 'App A', '10002': 'App B'},
            'icons': {
              '10001': Uint8List.fromList(_tinyPngA),
              '10002': Uint8List.fromList(_tinyPngB),
            },
          };
        }
        return null;
      },
    );

    await tester.runAsync(() => AppNames.resolve(['10001', '10002']));

    for (final size in [26.0, 38.0, 45.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppIcon('10001', size: size),
          ),
        ),
      );
      final img = tester.widget<Image>(find.byType(Image));
      expect(img.image, isA<ResizeImage>());
      expect((img.image as ResizeImage).width, AppNames.iconCachePx);
      expect(
        find.byKey(const ValueKey('img:10001')),
        findsOneWidget,
      );
    }

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppIcon('10002', size: 38),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('img:10002')), findsOneWidget);
  });

  testWidgets('TopologyPage assigns stable ValueKeys to app and server Positioned nodes', (
    tester,
  ) async {
    final oldStyle = Palette.style;
    Palette.style = 4;
    addTearDown(() => Palette.style = oldStyle);

    final now = DateTime.now();
    final tracker = FlowTracker();
    tracker.update(const [
      Conn(
        id: '1',
        app: 'org.telegram.messenger',
        host: 'api.telegram.org',
        server: '🇩🇪 Германия 1',
        direct: false,
        up: 1024,
        down: 4096,
      ),
      Conn(
        id: '2',
        app: 'com.yandex.browser',
        host: 'yandex.ru',
        server: 'direct',
        direct: true,
        up: 512,
        down: 2048,
      ),
    ], now);

    final engine = _FixedEngine(
      const EngineState(ready: true, phase: Phase.on, rev: 1, homeCountry: 'RU'),
      tracker,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [engineProvider.overrideWith(() => engine)],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(body: TopologyPage()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));

    expect(
      find.byKey(const ValueKey('app:org.telegram.messenger')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('app:com.yandex.browser')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('srv:🇩🇪 Германия 1')), findsOneWidget);
    expect(find.byKey(const ValueKey('srv:direct')), findsOneWidget);
  });
}

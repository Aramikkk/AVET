import 'dart:io';

import 'package:avet/core/control.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/branch_swiper.dart';
import 'package:avet/ui/home_soft.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/stats_page.dart';
import 'package:avet/ui/widgets.dart';
import 'package:avet/ui/wordmark.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _servers = [
  '🇩🇪 Германия',
  '🇸🇪 Швеция',
  '🇳🇱 Нидерланды',
];

class _SoftFakeEngine extends Engine {
  _SoftFakeEngine({
    required this.subsList,
    required this.sinceOffset,
    required this.pingsList,
    required this.currentPing,
  });

  final List<SubInfo> subsList;
  final Duration sinceOffset;
  final List<int?> pingsList;
  final int? currentPing;

  @override
  EngineState build() => EngineState(
    ready: true,
    phase: Phase.on,
    rules: const RuleSettings(style: 4),
    subs: subsList,
    since: DateTime.now().subtract(sinceOffset),
    pings: pingsList,
    servers: [
      for (final s in _servers)
        {'tag': s, 'type': 'vless', 'server': 'example.com'},
    ],
    providers: {
      _servers[0]: 'Sigma VPN',
      _servers[1]: 'ChillGuy VPN',
      _servers[2]: 'VlessTun',
    },
    states: [
      ServerState(_servers[0], currentPing ?? 48),
      ServerState(_servers[1], 72),
      ServerState(_servers[2], 95),
    ],
    selected: 'auto',
    autoNow: _servers[0],
  );
}

void main() {
  testWidgets(
    'SoftHome handles 1, 2 and 3 subscriptions across phone & narrow sizes with zero overflows',
    (tester) async {
      final oldStyle = Palette.style;
      Palette.style = 4;
      addTearDown(() => Palette.style = oldStyle);

      final now = DateTime.now();
      final allSubs = [
        SubInfo('https://1.test', title: 'Sigma VPN', expire: now.add(const Duration(days: 24))),
        SubInfo('https://2.test', title: 'ChillGuy VPN', expire: now.add(const Duration(days: 5))),
        SubInfo('https://3.test', title: 'VlessTun Pro', expire: now.add(const Duration(days: 90))),
      ];

      final sizes = [
        const Size(320, 568),
        const Size(360, 780),
        const Size(411, 915),
        const Size(960, 600),
      ];

      final problems = <String>[];
      final oldErr = FlutterError.onError;
      FlutterError.onError = (d) => problems.add(d.toString());
      addTearDown(() => FlutterError.onError = oldErr);
      addTearDown(tester.view.reset);

      for (final subCount in [1, 2, 3]) {
        for (final size in sizes) {
          for (final scale in [1.0, 1.4]) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  engineProvider.overrideWith(
                    () => _SoftFakeEngine(
                      subsList: allSubs.take(subCount).toList(),
                      sinceOffset: const Duration(hours: 2, minutes: 14, seconds: 39),
                      pingsList: const [42, 48, 52, 165, null, 46],
                      currentPing: 46,
                    ),
                  ),
                ],
                child: MaterialApp(
                  theme: ThemeData.dark(),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: child!,
                  ),
                  home: const Scaffold(body: SoftHome()),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 450));
            expect(find.byIcon(Icons.dark_mode_rounded), findsNothing);
            expect(find.byIcon(Icons.light_mode_rounded), findsNothing);
          }
        }
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    },
  );

  testWidgets(
    'SoftHome online timer shows seconds under 1 min, then only hours and minutes without seconds',
    (tester) async {
      final oldStyle = Palette.style;
      Palette.style = 4;
      addTearDown(() => Palette.style = oldStyle);
      tester.view.physicalSize = const Size(411, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<void> mountWith(Duration elapsed) async {
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(elapsed.inSeconds),
            overrides: [
              engineProvider.overrideWith(
                () => _SoftFakeEngine(
                  subsList: [SubInfo('https://1.test', title: 'Sigma')],
                  sinceOffset: elapsed,
                  pingsList: const [55, 58],
                  currentPing: 58,
                ),
              ),
            ],
            child: const MaterialApp(home: Scaffold(body: SoftHome())),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));
      }

      await mountWith(const Duration(seconds: 42));
      expect(find.text('00:42'), findsOneWidget);

      await mountWith(const Duration(minutes: 17, seconds: 49));
      expect(find.text('17 мин'), findsOneWidget);
      expect(find.textContaining('17:49'), findsNothing);

      await mountWith(const Duration(hours: 3, minutes: 5, seconds: 55));
      expect(find.text('3 ч 5 мин'), findsOneWidget);
      expect(find.textContaining('05:55'), findsNothing);
    },
  );

  testWidgets(
    'SoftPacketScale displays clear ping quality verdicts on dark and light themes',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: Center(
              child: SoftPacketScale(
                pings: [42, 46, 51, 48],
                currentPing: 48,
                lossPercent: 0,
                slowAt: 350,
                active: true,
                accent: Color(0xFFE25B3C),
              ),
            ),
          ),
        ),
      );
      expect(find.text('0% · отличный пинг'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: Center(
              child: SoftPacketScale(
                pings: [160, 185, 190],
                currentPing: 190,
                lossPercent: 0,
                slowAt: 350,
                active: true,
                accent: Color(0xFFE25B3C),
              ),
            ),
          ),
        ),
      );
      expect(find.text('0% · средний пинг'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: Center(
              child: SoftPacketScale(
                pings: [410, null, 430],
                currentPing: 430,
                lossPercent: 33,
                slowAt: 350,
                active: true,
                accent: Color(0xFFE25B3C),
              ),
            ),
          ),
        ),
      );
      expect(find.text('33% потерь · слабая связь'), findsOneWidget);
    },
  );

  testWidgets(
    'BranchSwiper updates continuous position 1:1 during drag and settle',
    (tester) async {
      final pos = ValueNotifier<double>(2.0);
      addTearDown(pos.dispose);
      var currentTab = 2;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 600,
                child: BranchSwiper(
                  index: currentTab,
                  position: pos,
                  onGoto: (i) => setState(() => currentTab = i),
                  children: const [
                    ColoredBox(color: Colors.red),
                    ColoredBox(color: Colors.green),
                    ColoredBox(color: Colors.blue),
                    ColoredBox(color: Colors.orange),
                    ColoredBox(color: Colors.purple),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(pos.value, 2.0);
      final gesture = await tester.startGesture(const Offset(300, 300));
      await gesture.moveBy(const Offset(-120, 0)); // 30% swipe toward tab 3
      await tester.pump();
      expect(pos.value, closeTo(2.3, 0.05));

      await gesture.up();
      await tester.pump();
      // Immediately after lift, position must continue smoothly from ~2.3, NOT jump straight to 3.0!
      expect(pos.value, lessThan(2.5));

      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(currentTab, 3);
      expect(pos.value, closeTo(3.0, 0.01));
    },
  );

  testWidgets(
    'SoftHome wraps AVET in SoftRaised podlozhka, locks typography baselines, and breathes SoftDial smoothly',
    (tester) async {
      final loader = FontLoader('Manrope');
      for (final f in [
        'assets/fonts/Manrope-500.ttf',
        'assets/fonts/Manrope-600.ttf',
        'assets/fonts/Manrope-700.ttf',
        'assets/fonts/Manrope-800.ttf',
      ]) {
        final bytes = File(f).readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();

      final oldStyle = Palette.style;
      Palette.style = 4;
      addTearDown(() => Palette.style = oldStyle);
      tester.view.physicalSize = const Size(411, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final now = DateTime.now();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            engineProvider.overrideWith(
              () => _SoftFakeEngine(
                subsList: [
                  SubInfo(
                    'https://1.test',
                    title: 'Sigma VPN',
                    expire: now.add(const Duration(days: 18)),
                  ),
                  SubInfo(
                    'https://2.test',
                    title: 'ChillGuy VPN',
                    expire: now.add(const Duration(days: 18)),
                  ),
                ],
                sinceOffset: const Duration(hours: 12, minutes: 34, seconds: 10),
                pingsList: const [88, 94, 102, 107],
                currentPing: 107,
              ),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const Scaffold(body: SoftHome()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 480));

      // 1) AppWordmark sits inside its own SoftRaised podlozhka aligned with header controls
      final wordmarkFinder = find.byType(AppWordmark);
      expect(wordmarkFinder, findsOneWidget);
      final wordmarkRaised = find.ancestor(
        of: wordmarkFinder,
        matching: find.byType(SoftRaised),
      );
      expect(wordmarkRaised, findsOneWidget);
      final settingsRaised = find.ancestor(
        of: find.byIcon(Icons.settings_rounded),
        matching: find.byType(SoftRaised),
      );
      expect(
        tester.getCenter(wordmarkRaised).dy,
        closeTo(tester.getCenter(settingsRaised).dy, 0.5),
      );

      // 2) 3-stat trough columns share pixel-locked horizontal row centers despite long vs short values
      final cap1 = tester.getCenter(find.text('В СЕТИ')).dy;
      final cap2 = tester.getCenter(find.text('КАЧЕСТВО')).dy;
      final cap3 = tester.getCenter(find.text('СЕРВЕРЫ')).dy;
      expect(cap1, closeTo(cap2, 0.5));
      expect(cap2, closeTo(cap3, 0.5));

      final val1 = tester.getCenter(find.text('12 ч 34 мин')).dy;
      final val2 = tester.getCenter(find.text('100%')).dy;
      final val3 = tester.getCenter(find.text('3')).dy;
      expect(val1, closeTo(val2, 0.5));
      expect(val2, closeTo(val3, 0.5));

      // 3) Mode tabs ('Раздача', 'Суперлайт', 'Глобально') share identical vertical centers
      final m1 = tester.getCenter(find.text('Раздача')).dy;
      final m2 = tester.getCenter(find.text('Суперлайт')).dy;
      final m3 = tester.getCenter(find.text('Глобально')).dy;
      expect(m1, closeTo(m2, 0.5));
      expect(m2, closeTo(m3, 0.5));

      // 4) SoftFlagMedallion is a 52x52 circular twin aligned horizontally with the 52x52 bolt medallion
      final flagMedallion = find.byType(SoftFlagMedallion);
      expect(flagMedallion, findsOneWidget);
      final flagRect = tester.getRect(flagMedallion);
      expect(flagRect.width, closeTo(52, 0.5));
      expect(flagRect.height, closeTo(52, 0.5));

      // 5) SoftPingDisplay spans the full height of its left-hand neighbors (from РЕЖИМ СЕРВЕРА top to Авто|Выбор bottom)
      final pingDisplay = find.byType(SoftPingDisplay);
      expect(pingDisplay, findsOneWidget);
      final pingRect = tester.getRect(pingDisplay);
      final modeLabelTop = tester.getTopLeft(find.text('РЕЖИМ СЕРВЕРА')).dy;
      final autoToggleBottom = tester
          .getBottomLeft(
            find.ancestor(
              of: find.text('Авто'),
              matching: find.byType(SoftRecessed),
            ),
          )
          .dy;
      expect(pingRect.top, closeTo(modeLabelTop, 2.5));
      expect(pingRect.bottom, closeTo(autoToggleBottom, 2.5));

      // 5b) Atlas-style speed measurement mini-blocks sit symmetrically at top-left and top-right of Bottom Block
      expect(find.text('ЧЕРЕЗ VPN'), findsOneWidget);
      expect(find.text('НАПРЯМУЮ'), findsOneWidget);
      expect(
        tester.getCenter(find.text('ЧЕРЕЗ VPN')).dy,
        closeTo(tester.getCenter(find.text('НАПРЯМУЮ')).dy, 0.5),
      );

      // 6) SoftDial breathes across full 2.6s period cleanly without errors
      for (var i = 0; i < 44; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Toggling VPN Off -> Connecting -> On keeps all Top Block labels at 0.0px shift',
    (tester) async {
      final oldStyle = Palette.style;
      Palette.style = 4;
      addTearDown(() {
        Palette.style = oldStyle;
        tester.view.reset();
      });

      tester.view.physicalSize = const Size(411, 915);
      tester.view.devicePixelRatio = 1;

      Future<Map<String, Offset>> measurePhase(Phase phase) async {
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(phase),
            overrides: [
              engineProvider.overrideWith(
                () => _PhaseFakeEngine(phase: phase),
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: SoftHome()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 500));
        return {
          'loss': tester.getTopLeft(find.text('ПОТЕРИ И СВЯЗЬ')),
          'mode': tester.getTopLeft(find.text('РЕЖИМ СЕРВЕРА')),
          'auto': tester.getCenter(find.text('Авто')),
          'ms': tester.getTopRight(find.text('мс')),
          'online': tester.getCenter(find.text('В СЕТИ')),
        };
      }

      final offPts = await measurePhase(Phase.off);
      final connPts = await measurePhase(Phase.connecting);
      final onPts = await measurePhase(Phase.on);

      for (final k in offPts.keys) {
        expect((connPts[k]! - offPts[k]!).distance, lessThan(0.05));
        expect((onPts[k]! - offPts[k]!).distance, lessThan(0.05));
      }
    },
  );

  testWidgets(
    'SoftHome displays sleeping servers count and settles to 0 continuous frames at rest',
    (tester) async {
      final oldStyle = Palette.style;
      Palette.style = 4;
      addTearDown(() {
        Palette.style = oldStyle;
        tester.view.reset();
      });

      tester.view.physicalSize = const Size(411.4, 960.0);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            engineProvider.overrideWith(() => _SleepingFakeEngine()),
          ],
          child: MaterialApp(
            theme: ThemeData(
              brightness: Brightness.dark,
              useMaterial3: true,
              fontFamily: 'Manrope',
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(0.8925),
              ),
              child: child!,
            ),
            home: const Scaffold(body: SoftHome()),
          ),
        ),
      );
      // Let entrance & initial settle finish: pumpAndSettle must terminate (proving 0 infinite 120Hz tickers at rest!)
      final frames = await tester.pumpAndSettle(
        const Duration(milliseconds: 16),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3),
      );
      expect(frames, lessThan(140));
      expect(find.text('46'), findsOneWidget);
      expect(find.text('из 61 · спят 15'), findsOneWidget);
    },
  );

  testWidgets(
    'SoftHome unfolded panoramic Variant B shows 8 flanking countries, full-width stats, speed wings, and switches on tap',
    (tester) async {
      final oldStyle = Palette.style;
      Palette.style = 4;
      addTearDown(() {
        Palette.style = oldStyle;
        tester.view.reset();
      });

      final problems = <String>[];
      final oldErr = FlutterError.onError;
      FlutterError.onError = (d) => problems.add(d.toString());
      addTearDown(() => FlutterError.onError = oldErr);

      final picked = <String>[];
      final panoramicSizes = [
        const Size(750, 832),
        const Size(750, 748),
        const Size(1280, 800),
        const Size(800, 1280),
      ];
      for (final size in panoramicSizes) {
        for (final scale in [1.0, 1.4]) {
          picked.clear();
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                engineProvider.overrideWith(
                  () => _PanoramicFakeEngine(onChoose: picked.add),
                ),
              ],
              child: MaterialApp(
                theme: ThemeData(
                  brightness: Brightness.dark,
                  useMaterial3: true,
                  fontFamily: 'Manrope',
                ),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: child!,
                ),
                home: const Scaffold(body: SoftHome()),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 500));

          // Active center country + 8 flanking country tiles (9 of 10 shown).
          expect(find.text('Германия'), findsOneWidget);
          expect(find.text('Нидерланды'), findsOneWidget);
          expect(find.text('Швеция'), findsOneWidget);
          expect(find.text('Финляндия'), findsOneWidget);
          expect(find.text('Дания'), findsOneWidget);
          expect(find.text('Норвегия'), findsOneWidget);
          expect(find.text('Франция'), findsOneWidget);
          expect(find.text('Польша'), findsOneWidget);
          expect(find.text('Австрия'), findsOneWidget);
          expect(find.text('Чехия'), findsNothing);

          // Full-width middle stat strip + panoramic speed wings.
          expect(find.text('В СЕТИ'), findsOneWidget);
          expect(find.text('КАЧЕСТВО'), findsOneWidget);
          expect(find.text('СЕРВЕРЫ'), findsOneWidget);
          expect(find.text('ЧЕРЕЗ VPN'), findsOneWidget);
          expect(find.text('НАПРЯМУЮ'), findsOneWidget);

          if (size == const Size(750, 832) && scale == 1.0) {
            await tester.tap(find.text('Нидерланды'));
            await tester.pump(const Duration(milliseconds: 100));
            expect(picked, contains('🇳🇱 Нидерланды'));
          }
        }
      }

      // Car head unit (1280x600): 3-column cockpit with 5 flanking countries on the left + 2 main blocks.
      for (final scale in [1.0, 1.4]) {
        tester.view.physicalSize = const Size(1280, 600);
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              engineProvider.overrideWith(
                () => _PanoramicFakeEngine(onChoose: picked.add),
              ),
            ],
            child: MaterialApp(
              theme: ThemeData(
                brightness: Brightness.dark,
                useMaterial3: true,
                fontFamily: 'Manrope',
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                ),
                child: child!,
              ),
              home: const Scaffold(body: SoftHome()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Германия'), findsOneWidget);
        expect(find.text('Нидерланды'), findsOneWidget);
        expect(find.text('Швеция'), findsOneWidget);
        expect(find.text('Финляндия'), findsOneWidget);
        expect(find.text('Дания'), findsOneWidget);
        expect(find.text('Норвегия'), findsOneWidget);
        expect(find.text('Франция'), findsNothing);
        expect(find.text('В СЕТИ'), findsOneWidget);
        expect(find.text('ЧЕРЕЗ VPN'), findsOneWidget);
      }

      expect(problems, isEmpty, reason: problems.join('\n---\n'));
    },
  );

  testWidgets(
    'SoftHome Variant B keeps modes track above SoftDial and measured speeds overflow-free across all layouts',
    (tester) async {
      final oldStyle = Palette.style;
      final oldSpeed = Engine.speed.value;
      Palette.style = 4;
      addTearDown(() {
        Palette.style = oldStyle;
        Engine.speed.value = oldSpeed;
      });

      final problems = <String>[];
      final oldErr = FlutterError.onError;
      FlutterError.onError = (d) => problems.add(d.toString());
      addTearDown(tester.view.reset);

      try {
        const sizes = [
          Size(320, 480), // compact scrollable (expandCard == false)
          Size(360, 780), // portrait phone (expandCard == true)
          Size(400, 580), // PC compact
          Size(720, 620), // PC laptop (wide)
          Size(800, 610), // tight panoramic height
          Size(960, 360), // short landscape (!sideFits)
          Size(1280, 600), // car cockpit
          Size(1091, 984), // unfolded foldable panoramic
        ];

        final speedStates = [
          (down: null, up: null, direct: null, at: null, running: false),
          (down: null, up: null, direct: null, at: null, running: true),
          (
            down: 212.4,
            up: 67.1,
            direct: 267.9,
            at: DateTime.now(),
            running: false,
          ),
        ];

        for (final spd in speedStates) {
          Engine.speed.value = spd;
          for (final size in sizes) {
            for (final scale in [1.0, 1.4]) {
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1;
              await tester.pumpWidget(
                ProviderScope(
                  overrides: [
                    engineProvider.overrideWith(
                      () => _PanoramicFakeEngine(onChoose: (_) {}),
                    ),
                  ],
                  child: MaterialApp(
                    theme: ThemeData(
                      brightness: Brightness.dark,
                      useMaterial3: true,
                      fontFamily: 'Manrope',
                    ),
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(scale),
                      ),
                      child: child!,
                    ),
                    home: const Scaffold(body: SoftHome()),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 350));

              final modeY = tester.getCenter(find.text('Суперлайт')).dy;
              final dialY = tester.getCenter(find.byType(SoftDial)).dy;
              expect(
                modeY,
                lessThan(dialY),
                reason:
                    'Modes strip must sit above SoftDial at $size x$scale (spd=$spd)',
              );
              expect(find.text('ЧЕРЕЗ VPN'), findsOneWidget);
              expect(find.text('НАПРЯМУЮ'), findsOneWidget);
            }
          }
        }
      } finally {
        FlutterError.onError = oldErr;
      }

      expect(problems, isEmpty, reason: problems.join('\n---\n'));
    },
  );

  testWidgets(
    'RuleSettings.sandM3 persists and SoftHome/StatsPage render cleanly in M3 mode',
    (tester) async {
      const fresh = RuleSettings();
      expect(fresh.sandM3, isTrue);
      expect(fresh.accent, Palette.monoAccent);
      expect(RuleSettings.fromJson(fresh.toJson()).sandM3, isTrue);
      const off = RuleSettings(style: 4, sandM3: false);
      expect(RuleSettings.fromJson(off.toJson()).sandM3, isFalse);

      final prevStyle = Palette.style;
      final prevM3 = SoftTokens.m3;
      final prevMono = SoftTokens.m3Mono;
      final oldErr = FlutterError.onError;
      final problems = <String>[];
      FlutterError.onError = (details) {
        problems.add(details.exceptionAsString());
      };

      try {
        Palette.style = 4;
        SoftTokens.syncM3(
          enabled: true,
          seed: const Color(0xFF777777),
          mono: true,
        );
        final monoDarkBg = SoftTokens.bg(true);
        final monoLightBg = SoftTokens.bg(false);
        final monoDarkSlab = SoftTokens.slab(true);
        final monoLightSlab = SoftTokens.slab(false);
        final monoDarkTonal = SoftTokens.tonalContainer(
          true,
          const Color(0xFFF2F2EE),
        );
        final monoLightTonal = SoftTokens.tonalContainer(
          false,
          const Color(0xFF111111),
        );

        SoftTokens.syncM3(
          enabled: true,
          seed: const Color(0xFFE25B3C),
          mono: false,
        );
        expect(SoftTokens.bg(true), equals(monoDarkBg));
        expect(SoftTokens.bg(false), equals(monoLightBg));
        expect(SoftTokens.slab(true), equals(monoDarkSlab));
        expect(SoftTokens.slab(false), equals(monoLightSlab));
        final terraDarkTonal = SoftTokens.tonalContainer(
          true,
          const Color(0xFFE25B3C),
        );
        final terraLightTonal = SoftTokens.tonalContainer(
          false,
          const Color(0xFFE25B3C),
        );
        expect(terraDarkTonal, isNot(equals(monoDarkTonal)));
        expect(terraLightTonal, isNot(equals(monoLightTonal)));

        SoftTokens.syncM3(
          enabled: true,
          seed: const Color(0xFF9B59B6),
          mono: false,
        );
        expect(SoftTokens.bg(true), equals(monoDarkBg));
        expect(SoftTokens.bg(false), equals(monoLightBg));
        expect(SoftTokens.slab(true), equals(monoDarkSlab));
        expect(SoftTokens.slab(false), equals(monoLightSlab));
        final purpleDarkTonal = SoftTokens.tonalContainer(
          true,
          const Color(0xFF9B59B6),
        );
        final purpleLightTonal = SoftTokens.tonalContainer(
          false,
          const Color(0xFF9B59B6),
        );
        expect(purpleDarkTonal, isNot(equals(terraDarkTonal)));
        expect(purpleLightTonal, isNot(equals(terraLightTonal)));

        // Every visible accent must meet WCAG AA (>= 4.5:1) via accentTint on dark #1F1F1F and light #FFFFFF slabs.
        double contrast(Color a, Color b) {
          final l1 = a.computeLuminance();
          final l2 = b.computeLuminance();
          return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) /
              (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
        }

        for (var i = 0; i < Palette.accents.length; i++) {
          if (Palette.hiddenAccents.contains(i)) continue;
          final isMono = i == Palette.monoAccent || i == Palette.inkAccent;
          SoftTokens.syncM3(
            enabled: true,
            seed: isMono ? const Color(0xFF777777) : Palette.accents[i],
            mono: isMono,
          );
          final dTint = SoftTokens.accentTint(
            true,
            Palette.accentFor(i, 4, true),
          );
          final lTint = SoftTokens.accentTint(
            false,
            Palette.accentFor(i, 4, false),
          );
          expect(
            contrast(dTint, const Color(0xFF1F1F1F)),
            greaterThanOrEqualTo(4.5),
            reason: 'Dark M3 contrast too low for accent #$i (${Palette.accentNames[i]})',
          );
          expect(
            contrast(lTint, Colors.white),
            greaterThanOrEqualTo(4.5),
            reason: 'Light M3 contrast too low for accent #$i (${Palette.accentNames[i]})',
          );
        }

        for (final monoMode in [true, false]) {
          SoftTokens.syncM3(
            enabled: true,
            seed: monoMode
                ? const Color(0xFF777777)
                : const Color(0xFFE25B3C),
            mono: monoMode,
          );
          for (final brightness in [Brightness.dark, Brightness.light]) {
            for (final size in [const Size(390, 844), const Size(740, 820)]) {
              tester.view.devicePixelRatio = 1.0;
              tester.view.physicalSize = size;
              addTearDown(() {
                tester.view.resetPhysicalSize();
                tester.view.resetDevicePixelRatio();
              });
              for (final page in <Widget>[
                const SoftHome(),
                const StatsPage(),
              ]) {
                await tester.pumpWidget(
                  ProviderScope(
                    overrides: [
                      engineProvider.overrideWith(
                        () => _SoftFakeEngine(
                          subsList: [
                            SubInfo(
                              'https://example.com/sub',
                              title: 'SIGMA',
                              expire: DateTime.now().add(
                                const Duration(days: 64),
                              ),
                            ),
                          ],
                          sinceOffset: const Duration(hours: 2),
                          pingsList: const [58, 66, 72, 64],
                          currentPing: 64,
                        ),
                      ),
                    ],
                    child: MaterialApp(
                      theme: ThemeData(
                        brightness: brightness,
                        fontFamily: 'Manrope',
                      ),
                      home: Scaffold(body: page),
                    ),
                  ),
                );
                await tester.pump(const Duration(milliseconds: 250));
              }
            }
          }
        }
      } finally {
        FlutterError.onError = oldErr;
        Palette.style = prevStyle;
        SoftTokens.syncM3(
          enabled: prevM3,
          seed: const Color(0xFF777777),
          mono: prevMono,
        );
      }

      expect(problems, isEmpty, reason: problems.join('\n---\n'));
    },
  );
}

class _PanoramicFakeEngine extends Engine {
  _PanoramicFakeEngine({required this.onChoose});

  final void Function(String tag) onChoose;

  static const _tags = [
    '🇩🇪 Германия',
    '🇳🇱 Нидерланды',
    '🇸🇪 Швеция',
    '🇫🇮 Финляндия',
    '🇩🇰 Дания',
    '🇳🇴 Норвегия',
    '🇫🇷 Франция',
    '🇵🇱 Польша',
    '🇦🇹 Австрия',
    '🇨🇿 Чехия',
  ];

  @override
  EngineState build() {
    final now = DateTime.now();
    return EngineState(
      ready: true,
      phase: Phase.on,
      rules: const RuleSettings(style: 4),
      subs: [SubInfo('https://1.test', title: 'CHILLGUY')],
      since: now.subtract(const Duration(minutes: 4)),
      pings: const [58, 62, 64, 60, 68],
      servers: [
        for (final t in _tags) {'tag': t, 'type': 'vless', 'server': 'eu.test'},
      ],
      states: [
        for (final (i, t) in _tags.indexed) ServerState(t, 50 + i * 5, now),
      ],
      selected: 'auto',
      autoNow: _tags[0],
    );
  }

  @override
  Future<void> choose(String tag, {bool bolt = false}) async {
    onChoose(tag);
  }

  @override
  Future<void> watchSwiped(String tag) async {}
}

class _SleepingFakeEngine extends Engine {
  @override
  EngineState build() {
    final now = DateTime.now();
    final oldAt = now.subtract(const Duration(minutes: 10));
    final tags = [for (var i = 1; i <= 61; i++) '🇳🇱 Нидерланды #$i'];
    return EngineState(
      ready: true,
      phase: Phase.on,
      rules: const RuleSettings(style: 4),
      subs: [SubInfo('https://1.test', title: 'CHILLGUY')],
      since: now.subtract(const Duration(hours: 8, minutes: 21)),
      pings: const [96, 92, 94, 88, 90, 94, 91, 89, 86, 68],
      servers: [
        for (final t in tags) {'tag': t, 'type': 'vless', 'server': 'nl.test'},
      ],
      states: [
        for (var i = 0; i < 46; i++) ServerState(tags[i], 68 + i, now),
        for (var i = 46; i < 61; i++) ServerState(tags[i], 110 + i, oldAt),
      ],
      selected: 'auto',
      autoNow: tags[0],
    );
  }
}

class _PhaseFakeEngine extends Engine {
  _PhaseFakeEngine({required this.phase});
  final Phase phase;

  @override
  EngineState build() => EngineState(
    ready: true,
    phase: phase,
    rules: const RuleSettings(style: 4),
    subs: [SubInfo('https://1.test', title: 'Sigma VPN')],
    since: phase == Phase.on ? DateTime.now() : null,
    pings: phase == Phase.on ? const [58, 62, 64] : const [],
    servers: [
      for (final s in _servers)
        {'tag': s, 'type': 'vless', 'server': 'example.com'},
    ],
    states: phase == Phase.on
        ? [
            ServerState(_servers[0], 64),
            ServerState(_servers[1], 72),
            ServerState(_servers[2], 95),
          ]
        : const [],
    selected: 'auto',
    autoNow: phase == Phase.on ? _servers[0] : null,
  );
}

import 'dart:io';

import 'package:avet/core/control.dart';
import 'package:avet/data/flows.dart';
import 'package:avet/data/history.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/connections_page.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/settings_page.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/stats_page.dart';
import 'package:avet/ui/traffic_page.dart';
import 'package:avet/ui/widgets.dart';
import 'package:avet/ui/wordmark.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestEngine extends Engine {
  _TestEngine(this._initial, this._store);

  final EngineState _initial;
  final HistoryStore _store;

  @override
  EngineState build() {
    history = _store;
    return _initial;
  }

  void push(EngineState next) => state = next;

  @override
  void setRules(RuleSettings rules) {
    state = state.copyWith(rules: rules);
  }
}

void main() {
  group('Brand mark and launcher icon with monoAccent', () {
    tearDown(() {
      Palette.mono = false;
      Palette.red = Palette.accents[0];
    });

    test('AppWordmark.markColor uses dark graphite when neutralMono is active', () {
      // Matches main.dart:420-421 where Palette.mono is always false and neutralMono reflects monoAccent
      Palette.mono = false;
      Palette.red = Palette.monoWhite;
      expect(AppWordmark.markColor(dark: true), AppWordmark.monoMarkDark);
      expect(AppWordmark.markColor(dark: false), AppWordmark.monoMarkLight);

      Palette.red = Palette.monoBlack;
      expect(AppWordmark.markColor(dark: true), AppWordmark.monoMarkDark);
      expect(AppWordmark.markColor(dark: false), AppWordmark.monoMarkLight);

      Palette.red = const Color(0xFF2F7BFF);
      expect(AppWordmark.markColor(dark: true), const Color(0xFF2F7BFF));
      expect(AppWordmark.markColor(dark: false), const Color(0xFF2F7BFF));
    });

    test(
      'Engine.launcherIconFor selects monochrome IconA36 (36) for monoAccent and -1 when tintIcon is off',
      () {
        // Fresh default: style=4, accent=36 (monoAccent), tintIcon=true
        expect(Engine.launcherIconFor(const RuleSettings()), 36);
        // Explicit accent=-1 with style=4 also resolves to monoAccent -> 36
        expect(
          Engine.launcherIconFor(const RuleSettings(style: 4, accent: -1)),
          36,
        );
        // tintIcon=false always uses default icon
        expect(
          Engine.launcherIconFor(
            const RuleSettings(accent: 18, tintIcon: false),
          ),
          -1,
        );
        // Colored accent keeps its own launcher icon alias
        expect(
          Engine.launcherIconFor(const RuleSettings(accent: 18, tintIcon: true)),
          18,
        );
      },
    );
  });

  group('StatsPage clean axis scaling', () {
    test('niceSpeedMax picks crisp round display-unit ceilings', () {
      const kb = 1024.0;
      const mb = 1024.0 * 1024.0;
      expect(niceSpeedMax(0), 2 * kb);
      expect(niceSpeedMax(120 * kb), 200 * kb);
      expect(
        niceSpeedMax(850 * kb),
        1 * mb,
      ); // 1000 KB promotes cleanly to 1.0 MB
      expect(niceSpeedMax(1 * mb), 2 * mb);
      expect(niceSpeedMax(2.02 * mb), 3 * mb);
    });

    test('nicePingMax picks round ceilings divisible cleanly by 2', () {
      expect(nicePingMax(30), 60);
      expect(nicePingMax(80), 100);
      expect(nicePingMax(141), 200);
      expect(nicePingMax(164), 200);
      expect(nicePingMax(500), 600);
      expect(nicePingMax(1100), 1400);
    });

    test('pingChartPeak resists single extreme spikes without flattening normal bars', () {
      expect(pingChartPeak(const []), 60);
      expect(pingChartPeak(const [70, 80, 90]), 120);
      // Normal spread without extreme outlier stays unclipped
      expect(pingChartPeak(const [60, 70, 80, 90, 120, 180]), 240);
      // Screenshot case: 18 x 71ms, one 400ms, one 2900ms spike -> 600ms ceiling
      expect(
        pingChartPeak([...List<int>.filled(18, 71), 400, 2900]),
        600,
      );
      // Single outlier: 19 x 71ms, one 2900ms spike -> 240ms ceiling
      expect(
        pingChartPeak([...List<int>.filled(19, 71), 2900]),
        240,
      );
    });
  });

  group('StatsPage animations and scrubbing', () {
    testWidgets(
      'animates cleanly across empty, bursty 1-slot shifts, scale jumps, and range switches',
      (tester) async {
        final rawNow = DateTime.now();
        final now = DateTime(
          rawNow.year,
          rawNow.month,
          rawNow.day,
          rawNow.hour,
          rawNow.minute,
          30,
        );
        final tmpFile = File('${Directory.systemTemp.path}/avet_stats_test.json');
        final store = HistoryStore(
          tmpFile,
          traffic: TrafficHistory(clock: () => now),
          ping: PingHistory(clock: () => now),
        );
        final eng = _TestEngine(
          EngineState(
            ready: true,
            phase: Phase.on,
            since: now.subtract(const Duration(minutes: 2)),
            pings: const [77, 75, 80, 77],
            down: 0,
            up: 0,
            rules: const RuleSettings(style: 4, sandM3: true),
            selected: 'auto',
            autoNow: '🇩🇪 Германия',
            states: const [ServerState('🇩🇪 Германия', 77)],
          ),
          store,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [engineProvider.overrideWith(() => eng)],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: const Scaffold(body: StatsPage()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Feed bursty traffic with 1-slot shifts and a jump to 2.0 MB/s
        for (var i = 0; i < 6; i++) {
          final at = now.add(Duration(seconds: i + 1));
          final down = i == 5 ? 2048 * 1024 : (i + 1) * 40 * 1024;
          store.traffic.add(15 * 1024, down, at: at);
          final ms = i == 4 ? 141 : 68;
          store.ping.add(ms, at: at);
          eng.push(
            eng.state.copyWith(
              down: down,
              up: 15 * 1024,
              states: [ServerState('🇩🇪 Германия', ms)],
              pings: [...eng.state.pings, ms],
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
        }
        await tester.pumpAndSettle();

        // Switch ranges and verify no exceptions or hanging tickers
        await tester.tap(find.text('10 мин'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('1 мин'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '1 мин header matches visible bars and aligns session loss percentages to the right',
      (tester) async {
        final rawNow = DateTime.now();
        final now = DateTime(
          rawNow.year,
          rawNow.month,
          rawNow.day,
          rawNow.hour,
          rawNow.minute,
          30,
        );
        final tmpFile = File(
          '${Directory.systemTemp.path}/avet_stats_loss_align_test.json',
        );
        final store = HistoryStore(
          tmpFile,
          traffic: TrafficHistory(clock: () => now),
          ping: PingHistory(clock: () => now),
        );

        // Put a different raw value & loss in PingHistory to prove 1 мин reads barSamples (1/3 = 33%).
        store.ping.add(500, at: now);
        store.ping.add(500, at: now.subtract(const Duration(seconds: 1)));
        store.ping.add(null, at: now.subtract(const Duration(seconds: 2)));

        // Add two historical session loss episodes: 1 min (50%) and 2 min (67%).
        final ep1 = now.subtract(const Duration(hours: 5));
        store.ping.add(80, at: ep1);
        store.ping.add(null, at: ep1.add(const Duration(seconds: 5)));

        final ep2 = now.subtract(const Duration(hours: 2));
        store.ping.add(90, at: ep2);
        store.ping.add(null, at: ep2.add(const Duration(seconds: 5)));
        final ep2b = ep2.add(const Duration(minutes: 1));
        store.ping.add(null, at: ep2b);

        final eng = _TestEngine(
          EngineState(
            ready: true,
            phase: Phase.on,
            since: now.subtract(const Duration(hours: 8)),
            // Average = (70*4 + 80)/5 = 72, 0 losses in visible bars.
            pings: const [70, 70, 70, 70, 80],
            rules: const RuleSettings(style: 4, sandM3: true),
            selected: 'auto',
            autoNow: '🇩🇪 Германия',
            states: const [ServerState('🇩🇪 Германия', 80)],
          ),
          store,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [engineProvider.overrideWith(() => eng)],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: const Scaffold(body: StatsPage()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('0 потерь'), findsOneWidget);
        expect(find.textContaining('ср. 72'), findsOneWidget);
        expect(find.text('ПОТЕРИ ЗА СЕССИЮ'), findsOneWidget);
        // ep1, ep2, plus the raw loss injected at `now` = 3 session episodes
        expect(find.text('3'), findsOneWidget);

        final p33 = tester.getTopRight(find.text('33%')).dx;
        final p50 = tester.getTopRight(find.text('50%')).dx;
        final p67 = tester.getTopRight(find.text('67%')).dx;
        expect((p50 - p67).abs(), lessThanOrEqualTo(1.0));
        expect((p50 - p33).abs(), lessThanOrEqualTo(1.0));
        expect(tester.takeException(), isNull);
      },
    );

    for (final reduced in [false, true]) {
      testWidgets(
        'horizontal drag scrubs Speed and Ping charts and settles cleanly (reduceMotion=$reduced)',
        (tester) async {
          final prevReduce = reduceMotionNow;
          reduceMotionNow = reduced;
          addTearDown(() => reduceMotionNow = prevReduce);

          final rawNow = DateTime.now();
          final now = DateTime(
            rawNow.year,
            rawNow.month,
            rawNow.day,
            rawNow.hour,
            rawNow.minute,
            30,
          );
          final tmpFile = File(
            '${Directory.systemTemp.path}/avet_stats_scrub_$reduced.json',
          );
          final store = HistoryStore(
            tmpFile,
            traffic: TrafficHistory(clock: () => now),
            ping: PingHistory(clock: () => now),
          );
          // Populate distinct speed values across the last minute so scrubbing changes the hero text.
          for (var i = 0; i < 60; i++) {
            final at = now.subtract(Duration(seconds: 59 - i));
            store.traffic.add(1024, (i + 1) * 10240, at: at);
          }
          final eng = _TestEngine(
            EngineState(
              ready: true,
              phase: Phase.on,
              since: now.subtract(const Duration(minutes: 5)),
              pings: const [41, 52, 63, 74, 85, 96, 107, 118, 129, 140],
              down: 777 * 1024,
              up: 12 * 1024,
              rules: const RuleSettings(style: 4, sandM3: true),
              selected: 'auto',
              autoNow: '🇩🇪 Германия',
              states: const [ServerState('🇩🇪 Германия', 140)],
            ),
            store,
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [engineProvider.overrideWith(() => eng)],
              child: MaterialApp(
                theme: ThemeData.dark(),
                home: const Scaffold(body: StatsPage()),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final speedChart = find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.painter?.runtimeType.toString() == '_SpeedPainter',
          );
          final pingChart = find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.painter?.runtimeType.toString() == '_PingBars',
          );
          expect(speedChart, findsOneWidget);
          expect(pingChart, findsOneWidget);

          // 1. Tap to enter scrub mode on Speed chart, then drag horizontally
          final sRect = tester.getRect(speedChart);
          await tester.tapAt(Offset(sRect.left + 20, sRect.center.dy));
          await tester.pumpAndSettle();
          final sGesture = await tester.startGesture(
            Offset(sRect.left + 20, sRect.center.dy),
          );
          await tester.pump();
          await sGesture.moveBy(const Offset(80, 0));
          await tester.pump(const Duration(milliseconds: 60));
          expect(find.textContaining('СКОРОСТЬ · -'), findsOneWidget);
          await sGesture.up();
          await tester.pumpAndSettle();
          expect(find.text('СКОРОСТЬ'), findsOneWidget);

          // 2. Tap to enter scrub mode on Ping chart, then drag horizontally
          final pRect = tester.getRect(pingChart);
          await tester.tapAt(Offset(pRect.left + pRect.width * 0.65, pRect.center.dy));
          await tester.pumpAndSettle();
          final pGesture = await tester.startGesture(
            Offset(pRect.left + pRect.width * 0.65, pRect.center.dy),
          );
          await tester.pump();
          await pGesture.moveBy(const Offset(-40, 0));
          await tester.pump(const Duration(milliseconds: 60));
          expect(find.textContaining('ПИНГ · проба '), findsOneWidget);
          await pGesture.up();
          await tester.pumpAndSettle();
          expect(find.text('ПИНГ'), findsOneWidget);
          expect(find.text('140'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('All-tabs Open UI motion', () {
    for (final reduced in [false, true]) {
      testWidgets(
        'SegmentedChoice supports tap and horizontal scrub (reduceMotion=$reduced)',
        (tester) async {
          final prevReduce = reduceMotionNow;
          final prevStyle = Palette.style;
          reduceMotionNow = reduced;
          Palette.style = 4;
          addTearDown(() {
            reduceMotionNow = prevReduce;
            Palette.style = prevStyle;
          });

          var selected = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData.dark(),
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) => Padding(
                    padding: const EdgeInsets.all(16),
                    child: SegmentedChoice(
                      labels: const ['Все', 'VPN', 'Напрямую'],
                      icons: const [Icons.circle, Icons.circle, Icons.circle],
                      selected: selected,
                      onChanged: (i) => setState(() => selected = i),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('VPN'));
          await tester.pumpAndSettle();
          expect(selected, 1);

          final segRect = tester.getRect(find.byType(SegmentedChoice));
          final g = await tester.startGesture(
            Offset(segRect.center.dx, segRect.center.dy),
          );
          await tester.pump();
          await g.moveTo(Offset(segRect.right - 20, segRect.center.dy));
          await tester.pump(const Duration(milliseconds: 50));
          await g.up();
          await tester.pumpAndSettle();
          expect(selected, 2);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'ConnectionsPage switches filters and expands/collapses card top sites cleanly',
      (tester) async {
        final prevStyle = Palette.style;
        Palette.style = 4;
        addTearDown(() => Palette.style = prevStyle);

        final now = DateTime.now();
        final tmpFile = File(
          '${Directory.systemTemp.path}/avet_conn_motion_test.json',
        );
        final store = HistoryStore(tmpFile);
        final eng = _TestEngine(
          EngineState(
            ready: true,
            phase: Phase.on,
            rev: 1,
            open: 2,
            vpnConnections: 2,
            directConnections: 1,
            rules: const RuleSettings(style: 4, sandM3: true),
          ),
          store,
        );
        const k1 = FlowKey(
          'org.telegram.messenger',
          'api.telegram.org',
          '🇩🇪 Germany 1',
        );
        const k2 = FlowKey('ru.oneme.app', 'ws.oneme.ru', 'direct');
        eng.flows.flows[k1] = FlowLine(k1)
          ..bytes = 5 * 1024 * 1024
          ..open = 2
          ..connections = 3
          ..lastMoved = now;
        eng.flows.flows[k2] = FlowLine(k2)
          ..bytes = 2 * 1024 * 1024
          ..open = 0
          ..connections = 1
          ..lastMoved = now;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [engineProvider.overrideWith(() => eng)],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: const Scaffold(body: ConnectionsPage()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(RollTicker), findsNWidgets(3));
        expect(find.text('api.telegram.org'), findsNothing);

        // Tap card to expand top sites
        await tester.tap(find.text('сайтов: 1').first);
        await tester.pumpAndSettle();
        expect(find.text('api.telegram.org'), findsOneWidget);

        // Tap again to collapse
        await tester.tap(find.text('сайтов: 1').first);
        await tester.pumpAndSettle();
        expect(find.text('api.telegram.org'), findsNothing);

        // Switch filters
        await tester.tap(find.text('Сайты'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(SegmentedChoice).last,
            matching: find.text('VPN'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'TrafficPage animates treemap tiles and opens detail sheet on tap',
      (tester) async {
        final prevStyle = Palette.style;
        Palette.style = 4;
        addTearDown(() => Palette.style = prevStyle);

        final now = DateTime.now();
        final tmpFile = File(
          '${Directory.systemTemp.path}/avet_traffic_motion_test.json',
        );
        final store = HistoryStore(tmpFile);
        final eng = _TestEngine(
          EngineState(
            ready: true,
            phase: Phase.on,
            vpnBytes: 25 * 1024 * 1024,
            directBytes: 12 * 1024 * 1024,
            rules: const RuleSettings(style: 4, sandM3: true),
          ),
          store,
        );
        const k1 = FlowKey(
          'org.telegram.messenger',
          'cdn.telegram.org',
          '🇩🇪 Germany 1',
        );
        eng.flows.vpnBytes = 25 * 1024 * 1024;
        eng.flows.directBytes = 12 * 1024 * 1024;
        eng.flows.flows[k1] = FlowLine(k1)
          ..bytes = 25 * 1024 * 1024
          ..open = 1
          ..connections = 4
          ..lastMoved = now;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [engineProvider.overrideWith(() => eng)],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: const Scaffold(body: TrafficPage()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AnimatedPositioned), findsWidgets);
        await tester.tap(find.byType(AnimatedPositioned).first);
        await tester.pumpAndSettle();
        expect(find.text('ТОП САЙТОВ'), findsOneWidget);
        expect(find.text('cdn.telegram.org'), findsOneWidget);

        // Dismiss sheet
        Navigator.of(tester.element(find.text('ТОП САЙТОВ'))).pop();
        await tester.pumpAndSettle();
        expect(find.text('ТОП САЙТОВ'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SettingsPage opens Themes and animates Material 3, accent wheel, and font scale cleanly',
      (tester) async {
        final prevStyle = Palette.style;
        Palette.style = 4;
        addTearDown(() => Palette.style = prevStyle);

        final tmpFile = File(
          '${Directory.systemTemp.path}/avet_settings_motion_test.json',
        );
        final store = HistoryStore(tmpFile);
        final eng = _TestEngine(
          EngineState(
            ready: true,
            phase: Phase.on,
            rules: const RuleSettings(style: 4, sandM3: true),
          ),
          store,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [engineProvider.overrideWith(() => eng)],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: const Scaffold(body: SettingsPage()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Scroll to and open Темы
        final themesRow = find.text('Темы');
        await tester.scrollUntilVisible(themesRow, 200);
        await tester.tap(themesRow);
        await tester.pumpAndSettle();
        expect(find.text('Material 3'), findsOneWidget);

        // Toggle Material 3 switch
        final m3Switch = find.descendant(
          of: find.ancestor(
            of: find.text('Material 3'),
            matching: find.byType(Row),
          ).first,
          matching: find.byType(Switch),
        );
        await tester.tap(m3Switch);
        await tester.pumpAndSettle();
        expect(eng.state.rules.sandM3, isFalse);

        // Open accent wheel, then close it cleanly by tapping its center item
        final unfold = find.byIcon(Icons.unfold_more_rounded);
        await Scrollable.ensureVisible(
          tester.element(unfold),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(unfold);
        await tester.pumpAndSettle();
        expect(find.byType(ListWheelScrollView), findsOneWidget);
        await tester.tap(find.byType(ListWheelScrollView));
        await tester.pumpAndSettle();
        expect(find.byType(ListWheelScrollView), findsNothing);

        // Scroll to and tap 110% font scale preset
        final p110 = find.text('110%');
        await tester.scrollUntilVisible(
          p110,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(p110);
        await tester.pumpAndSettle();
        expect(eng.state.rules.fontScale, closeTo(1.1, 0.001));
        expect(find.byType(RollTicker), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('SoftPress skips haptic feedback when hapticsNow is false', (
      tester,
    ) async {
      final oldHaptics = hapticsNow;
      final oldReduce = reduceMotionNow;
      addTearDown(() {
        hapticsNow = oldHaptics;
        reduceMotionNow = oldReduce;
      });
      reduceMotionNow = false;

      var hapticsCount = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') hapticsCount++;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SoftPress(
              onTap: () => taps++,
              child: const SizedBox(width: 80, height: 48, child: Text('Tap')),
            ),
          ),
        ),
      );

      hapticsNow = false;
      await tester.tap(find.text('Tap'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(hapticsCount, 0);

      hapticsNow = true;
      await tester.tap(find.text('Tap'));
      await tester.pumpAndSettle();
      expect(taps, 2);
      expect(hapticsCount, 1);
    });

    testWidgets(
      'StatsPage charts yield horizontal drag to outer swipe until tapped into scrub mode',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('avet_stats_drag_');
        addTearDown(() => dir.deleteSync(recursive: true));
        var tick = DateTime.now();
        final store = HistoryStore(
          File('${dir.path}/h.json'),
          traffic: TrafficHistory(clock: () => tick),
          ping: PingHistory(clock: () => tick),
        );
        final now = tick;
        for (var i = 20; i >= 1; i--) {
          tick = now.subtract(Duration(seconds: i * 2));
          store.traffic.add(1000 * i, 4000 * i);
        }
        tick = now;
        final eng = _TestEngine(
          EngineState(
            ready: true,
            phase: Phase.on,
            since: now.subtract(const Duration(minutes: 2)),
            pings: List<int?>.filled(20, 65),
          ),
          store,
        );

        var outerDragUpdates = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [engineProvider.overrideWith(() => eng)],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: Scaffold(
                body: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragUpdate: (_) => outerDragUpdates++,
                  child: const StatsPage(),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        final speedChart = find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter?.runtimeType.toString() == '_SpeedPainter',
        );
        expect(speedChart, findsOneWidget);

        // Idle horizontal swipe over the speed chart should propagate to the outer tab swiper.
        await tester.drag(speedChart, const Offset(-120, 0));
        await tester.pump(const Duration(milliseconds: 200));
        expect(outerDragUpdates, greaterThan(0));

        // Tapping enters scrub mode; subsequent horizontal drag should scrub instead of swiping tabs.
        outerDragUpdates = 0;
        await tester.tap(speedChart);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.drag(speedChart, const Offset(-80, 0));
        await tester.pump(const Duration(milliseconds: 200));
        expect(outerDragUpdates, 0);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

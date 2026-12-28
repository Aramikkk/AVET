import 'dart:io';

import 'package:avet/core/control.dart';
import 'package:avet/data/history.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/stats_page.dart';
import 'package:avet/ui/widgets.dart';
import 'package:avet/ui/wordmark.dart';
import 'package:flutter/material.dart';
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
  });

  group('StatsPage animations and scrubbing', () {
    testWidgets(
      'animates cleanly across empty, bursty 1-slot shifts, scale jumps, and range switches',
      (tester) async {
        final now = DateTime.now();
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
  });
}

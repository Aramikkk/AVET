import 'dart:convert';

import 'package:avet/config/config_builder.dart';
import 'package:avet/config/rules.dart';
import 'package:avet/data/flows.dart';
import 'package:avet/routing/data/rule_groups.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/subscription/clash.dart';
import 'package:avet/subscription/links.dart';
import 'package:avet/ui/home_page.dart';
import 'package:avet/ui/home_soft.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/topology_page.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedEngine extends Engine {
  _FixedEngine(this._initial);
  final EngineState _initial;

  @override
  EngineState build() => _initial;

  void bumpRev(int rev) => state = state.copyWith(rev: rev);
}

void main() {
  group('Server tag whitespace normalization', () {
    test('normalizes VLESS fragment with double spaces, tabs and newlines', () {
      const link =
          'vless://11111111-1111-1111-1111-111111111111@example.com:443'
          '?type=tcp&security=none#Germany%20%20%09%0AFrankfurt%20%201';
      final parsed = Links.parseSubscription(link);
      expect(parsed, hasLength(1));
      expect(parsed.first['tag'], 'Germany Frankfurt 1');
    });

    test('normalizes VMess ps whitespace', () {
      final raw = jsonEncode({
        'v': '2',
        'ps': '  Finland \t  Helsinki\n2  ',
        'add': 'fi.example.com',
        'port': '443',
        'id': '11111111-1111-1111-1111-111111111111',
        'aid': '0',
        'net': 'tcp',
        'tls': 'none',
      });
      final link = 'vmess://${base64Encode(utf8.encode(raw))}';
      final parsed = Links.parseSubscription(link);
      expect(parsed, hasLength(1));
      expect(parsed.first['tag'], 'Finland Helsinki 2');
    });

    test('normalizes Clash proxy name whitespace', () {
      const yaml = '''
proxies:
  - name: "  Sweden  \t Stockholm   01 "
    type: ss
    server: se.example.com
    port: 443
    cipher: aes-256-gcm
    password: secret
''';
      final parsed = Clash.parse(yaml);
      expect(parsed, hasLength(1));
      expect(parsed.first['tag'], 'Sweden Stockholm 01');
    });
  });

  group('EngineBackup parse and export', () {
    test('parses v2 bundle with subscriptions', () {
      final raw = jsonEncode({
        'avet_backup': 2,
        'rules': const RuleSettings(strategy: 2, sharePass: 'secret').toJson(),
        'subs': [
          {
            'url': 'https://example.com/sub',
            'custom': 'Sigma',
            'enabled': true,
          },
        ],
      });
      final parsed = EngineBackup.parseBackupJson(raw);
      expect(parsed, isNotNull);
      expect(parsed!.version, 2);
      expect(parsed.rules.strategy, 2);
      expect(parsed.subs, hasLength(1));
      expect(parsed.subs.first['custom'], 'Sigma');
    });

    test('parses legacy v1 plain rules JSON', () {
      final raw = jsonEncode(const RuleSettings(strategy: 1).toJson());
      final parsed = EngineBackup.parseBackupJson(raw);
      expect(parsed, isNotNull);
      expect(parsed!.version, 1);
      expect(parsed.rules.strategy, 1);
      expect(parsed.subs, isEmpty);
    });

    test('rejects invalid or unrelated JSON', () {
      expect(EngineBackup.parseBackupJson('not json'), isNull);
      expect(EngineBackup.parseBackupJson('{"foo":"bar"}'), isNull);
      expect(EngineBackup.parseBackupJson('[]'), isNull);
    });

    test('exportBackupJson strips sharePass and omits URL body while keeping text: body', () {
      final container = ProviderContainer(
        overrides: [
          engineProvider.overrideWith(
            () => _FixedEngine(
              EngineState(
                ready: true,
                rules: const RuleSettings(sharePass: 'my-pass'),
                subs: [
                  SubInfo(
                    'https://example.com/sub',
                    title: 'Main',
                    body: 'vless://huge-cache',
                  ),
                  SubInfo(
                    'text:local1',
                    title: 'Local',
                    body: 'vless://kept-local',
                  ),
                ],
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final engine = container.read(engineProvider.notifier);
      final encoded = engine.exportBackupJson(includeSubs: true);
      final map = jsonDecode(encoded) as Map<String, Object?>;
      expect(map['avet_backup'], 2);
      final rules = map['rules']! as Map<String, Object?>;
      expect(rules.containsKey('sharePass'), isFalse);
      final subs = (map['subs']! as List).cast<Map<String, Object?>>();
      expect(subs, hasLength(2));
      expect(subs[0].containsKey('body'), isFalse);
      expect(subs[1]['body'], 'vless://kept-local');

      final noSubs = jsonDecode(engine.exportBackupJson(includeSubs: false))
          as Map<String, Object?>;
      expect(noSubs.containsKey('subs'), isFalse);
    });
  });

  group('SoftHome failed subscription indicator', () {
    testWidgets('renders amber dot for failing subscription', (tester) async {
      final oldStyle = Palette.style;
      Palette.style = 4;
      addTearDown(() => Palette.style = oldStyle);

      final sub = SubInfo(
        'https://example.com/failing',
        title: 'Sigma',
        expire: DateTime.now().add(const Duration(days: 30)),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            engineProvider.overrideWith(
              () => _FixedEngine(
                EngineState(
                  ready: true,
                  rules: const RuleSettings(style: 4),
                  subs: [sub],
                  subErrors: {sub.url},
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: SoftHome())),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      final texts = tester.widgetList<Text>(find.byType(Text));
      final hasAmberDot = texts.any((t) {
        final span = t.textSpan;
        if (span is! TextSpan) return false;
        bool check(InlineSpan s) {
          if (s is TextSpan) {
            if ((s.text ?? '').contains('●') &&
                s.style?.color == const Color(0xFFE6A23C)) {
              return true;
            }
            return (s.children ?? const []).any(check);
          }
          return false;
        }

        return check(span);
      });
      expect(hasAmberDot, isTrue);
    });
  });

  group('SoftDial smooth ping arc animation', () {
    testWidgets('glides smoothly on abrupt ping jump instead of snapping', (
      tester,
    ) async {
      const startProgress = 1.0 - 100.0 / 420.0;
      const targetProgress = 1.0 - 200.0 / 420.0;

      Widget buildDial(double progress) => MaterialApp(
            home: Scaffold(
              body: Center(
                child: SoftDial(
                  size: 180,
                  on: true,
                  connecting: false,
                  accent: const Color(0xFF3E78D4),
                  progress: progress,
                  onTap: () {},
                ),
              ),
            ),
          );

      double readArcValue() {
        final props = tester
            .state(find.byType(SoftDial))
            .toDiagnosticsNode()
            .getProperties();
        return props.firstWhere((p) => p.name == 'arcValue').value! as double;
      }

      await tester.pumpWidget(buildDial(startProgress));
      await tester.pumpAndSettle();
      expect(readArcValue(), closeTo(startProgress, 0.002));

      await tester.pumpWidget(buildDial(targetProgress));
      await tester.pump(const Duration(milliseconds: 100));
      final at100 = readArcValue();
      expect(at100, lessThan(startProgress));
      expect(at100, greaterThan(0.62));

      await tester.pump(const Duration(milliseconds: 300));
      final at400 = readArcValue();
      expect(at400, greaterThan(0.55));
      expect(at400, lessThan(0.72));

      await tester.pump(const Duration(milliseconds: 600));
      expect(readArcValue(), closeTo(targetProgress, 0.002));
      // Finish the one-shot 1350ms _breathe glow swell and confirm 0 FPS at rest.
      await tester.pump(const Duration(milliseconds: 400));
      expect(await tester.pumpAndSettle(), 1);
    });
  });

  group('TopologyPage calm flow layout', () {
    for (final brightness in [Brightness.dark, Brightness.light]) {
      testWidgets(
        'renders live and idle flows and handles tap in $brightness',
        (tester) async {
          final oldStyle = Palette.style;
          Palette.style = 4;
          addTearDown(() => Palette.style = oldStyle);

          final now = DateTime.now();
          final engine = _FixedEngine(
            EngineState(
              ready: true,
              phase: Phase.on,
              homeCountry: 'RU',
              rules: const RuleSettings(style: 4),
            ),
          );
          const k1 = FlowKey(
            'org.telegram.messenger',
            '149.154.167.151',
            '🇩🇪 Germany 1',
          );
          const k2 = FlowKey('ru.oneme.app', 'i.oneme.ru', 'direct');
          const k3 = FlowKey(
            'com.whatsapp',
            'media-dus1-1.cdn.whatsapp.net',
            '🇫🇮 Finland 1',
          );
          engine.flows.flows[k1] = FlowLine(k1)
            ..bytes = 970000
            ..open = 2
            ..connections = 3
            ..lastMoved = now;
          engine.flows.flows[k2] = FlowLine(k2)
            ..bytes = 1830000
            ..open = 0
            ..connections = 5
            ..lastMoved = now;
          engine.flows.flows[k3] = FlowLine(k3)
            ..bytes = 965000
            ..open = 0
            ..connections = 2
            ..lastMoved = now;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [engineProvider.overrideWith(() => engine)],
              child: MaterialApp(
                theme: ThemeData(brightness: brightness),
                home: const Scaffold(body: TopologyPage()),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.takeException(), isNull);
          expect(find.text('ПОТОКИ СЕЙЧАС'), findsOneWidget);

          // Tap center (middle site capsule area) to select, then tap again to clear.
          final center = tester.getCenter(find.byType(TopologyPage));
          await tester.tapAt(center);
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
          await tester.tapAt(center);
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('renders cleanly across all 5 styles in dark and light modes', (
      tester,
    ) async {
      final oldStyle = Palette.style;
      addTearDown(() => Palette.style = oldStyle);

      for (final style in [0, 1, 2, 3, 4]) {
        Palette.style = style;
        for (final brightness in [Brightness.dark, Brightness.light]) {
          final now = DateTime.now();
          final engine = _FixedEngine(
            EngineState(
              ready: true,
              phase: Phase.on,
              homeCountry: 'RU',
              rules: RuleSettings(style: style),
            ),
          );
          const k1 = FlowKey('org.telegram.messenger', 'tg.org', '🇩🇪 Germany');
          const k2 = FlowKey('ru.oneme.app', 'i.oneme.ru', 'direct');
          engine.flows.flows[k1] = FlowLine(k1)
            ..bytes = 500000
            ..open = 1
            ..connections = 2
            ..lastMoved = now;
          engine.flows.flows[k2] = FlowLine(k2)
            ..bytes = 900000
            ..open = 0
            ..connections = 3
            ..lastMoved = now;

          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey('topo-$style-$brightness'),
              overrides: [engineProvider.overrideWith(() => engine)],
              child: MaterialApp(
                theme: ThemeData(brightness: brightness),
                home: const Scaffold(body: TopologyPage()),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 120));
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets(
      'repaints comet layer when live flows drop to zero at same length and handles shared прочее lines',
      (tester) async {
        final oldStyle = Palette.style;
        Palette.style = 4;
        addTearDown(() => Palette.style = oldStyle);

        final now = DateTime.now();
        final engine = _FixedEngine(
          EngineState(
            ready: true,
            phase: Phase.on,
            rev: 1,
            homeCountry: 'RU',
            rules: const RuleSettings(style: 4, sandM3: true),
          ),
        );

        final entries = <(FlowKey, int, int)>[
          (const FlowKey('com.instagram.android', 'прочее', 'direct'), 900000, 2),
          (const FlowKey('com.threads.app', 'прочее', 'direct'), 800000, 1),
          (const FlowKey('com.yandex.browser', 'прочее', 'direct'), 700000, 0),
          (const FlowKey('com.telegram.app', 'прочее', '🇩🇪 Germany 1'), 650000, 0),
          (const FlowKey('com.whatsapp', 'прочее', '🇩🇪 Germany 1'), 600000, 0),
          (const FlowKey('com.google.android', 'a.example.com', '🇩🇪 Germany 1'), 500000, 0),
          (const FlowKey('com.spotify.music', 'b.example.com', '🇩🇪 Germany 1'), 450000, 0),
          (const FlowKey('com.twitter.android', '192.168.31.26', 'direct'), 400000, 0),
        ];
        for (final (k, b, o) in entries) {
          engine.flows.flows[k] = FlowLine(k)
            ..bytes = b
            ..open = o
            ..connections = o + 1
            ..lastMoved = now;
        }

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
        expect(tester.takeException(), isNull);

        final beforePainters = [
          for (final w in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
            if (w.painter != null) w.painter!,
        ];

        // Drop all live flows to 0 while keeping the exact same 8 FlowLines.
        for (final f in engine.flows.flows.values) {
          f.open = 0;
        }
        engine.bumpRev(2);
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull);

        final afterPainters = [
          for (final w in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
            if (w.painter != null) w.painter!,
        ];

        CustomPainter? beforeDots;
        for (final p in beforePainters) {
          if (p.runtimeType.toString() == '_FlowDots') beforeDots = p;
        }
        CustomPainter? afterDots;
        for (final p in afterPainters) {
          if (p.runtimeType.toString() == '_FlowDots') afterDots = p;
        }
        expect(beforeDots, isNotNull);
        expect(afterDots, isNotNull);
        expect(afterDots!.shouldRepaint(beforeDots!), isTrue);

        // Tap shared прочее capsule area and clear.
        final center = tester.getCenter(find.byType(TopologyPage));
        await tester.tapAt(center);
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        await tester.tapAt(center);
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('HomeSubLine failed subscription indicator', () {
    testWidgets('renders amber dot for failing subscription', (tester) async {
      final oldStyle = Palette.style;
      Palette.style = 0;
      addTearDown(() => Palette.style = oldStyle);

      final sub = SubInfo(
        'https://example.com/failing-classic',
        title: 'Sigma',
        expire: DateTime.now().add(const Duration(days: 30)),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeSubLine(
              state: EngineState(
                ready: true,
                rules: const RuleSettings(style: 0),
                subs: [sub],
                subErrors: {sub.url},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final texts = tester.widgetList<Text>(find.byType(Text));
      final hasAmberDot = texts.any((t) {
        final span = t.textSpan;
        if (span is! TextSpan) return false;
        bool check(InlineSpan s) {
          if (s is TextSpan) {
            if ((s.text ?? '').contains('●') &&
                s.style?.color == const Color(0xFFE6A23C)) {
              return true;
            }
            return (s.children ?? const []).any(check);
          }
          return false;
        }

        return check(span);
      });
      expect(hasAmberDot, isTrue);
    });
  });

  group('Google Flow AI routing', () {
    test('routes Google Flow app and APIs with AI group without split-routing', () {
      expect(aiDomains, containsAll([
        'aisandbox-pa.googleapis.com',
        'labs.google',
        'labs.google.com',
        'flow.google',
        'flow.google.com',
      ]));
      expect(aiApps, contains('com.google.android.apps.labs.whisk'));

      final cfg = ConfigBuilder.buildForNetworks(
        wifi: [
          {'type': 'direct', 'tag': '🇺🇸 US 1'},
        ],
        mobile: [
          {'type': 'direct', 'tag': '🇺🇸 US 1'},
        ],
      );
      Rules.apply(
        cfg,
        const RuleOptions(aiGroup: true, aiWifi: ['US']),
        wifi: ['🇺🇸 US 1'],
        mobile: ['🇺🇸 US 1'],
      );
      final routeRules = ((cfg['route']! as Map)['rules']! as List).cast<Map>();
      final hasPkg = routeRules.any(
        (r) =>
            r['outbound'] == 'ai-wifi' &&
            (r['package_name'] as List? ?? const [])
                .contains('com.google.android.apps.labs.whisk'),
      );
      final hasApi = routeRules.any(
        (r) =>
            r['outbound'] == 'ai-wifi' &&
            (r['domain_suffix'] as List? ?? const [])
                .contains('aisandbox-pa.googleapis.com'),
      );
      final hasLabs = routeRules.any(
        (r) =>
            r['outbound'] == 'ai-wifi' &&
            (r['domain_suffix'] as List? ?? const []).contains('labs.google'),
      );
      expect(hasPkg, isTrue);
      expect(hasApi, isTrue);
      expect(hasLabs, isTrue);
    });
  });
}

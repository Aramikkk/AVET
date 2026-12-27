import 'dart:io';

import 'package:avet/core/control.dart';
import 'package:avet/main.dart' show MiniApp, MiniLookTheme;
import 'package:avet/state/engine.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/home.dart';
import 'package:avet/update/update.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _servers = {
  '🇩🇪 Германия 1': 140,
  '🇩🇪 Германия 2': 92,
  '🇳🇱 Нидерланды': 104,
  '🇸🇪 Швеция': 0,
};

final _chosen = <String>[];

/// whether the battery question was already asked (it was, but for its own test)
bool _asked = true;

Future<UpdateInfo?> _noBuild() async => null;

class _Fake extends Engine {
  _Fake(this.initial);

  final EngineState initial;

  @override
  EngineState build() => initial;

  void put(EngineState s) => state = s;

  @override
  bool get batteryAsked => _asked;

  @override
  void markBatteryAsked() => _asked = true;

  @override
  Future<bool> batteryFree() async => false;

  @override
  Future<void> askBattery() async => _chosen.add('battery');

  @override
  Future<void> updateSubscription(String url, {bool notify = true}) async =>
      _chosen.add(url);

  @override
  Future<void> pingNow({bool spares = false}) async =>
      _chosen.add(spares ? 'ping all' : 'ping');

  @override
  Future<void> choose(String tag, {bool bolt = false}) async {
    _chosen.add(tag);
    state = state.copyWith(selected: tag);
  }
}

EngineState _on() => EngineState(
  ready: true,
  phase: Phase.on,
  servers: [
    for (final n in _servers.keys) {'tag': n, 'type': 'vless'},
  ],
  states: [
    for (final e in _servers.entries)
      ServerState(e.key, e.value == 0 ? null : e.value),
  ],
  selected: 'auto-wifi',
  autoNow: '🇩🇪 Германия 2',
  heldPing: 92,
);

EngineState _many(Map<String, int> servers) => EngineState(
  ready: true,
  phase: Phase.on,
  servers: [
    for (final n in servers.keys) {'tag': n},
  ],
  states: [for (final e in servers.entries) ServerState(e.key, e.value)],
  selected: 'auto-wifi',
);

Future<List<String>> _show(
  WidgetTester tester,
  EngineState state, {
  Size size = const Size(400, 800),
  double scale = 1,
  Future<UpdateInfo?> Function() look = _noBuild,
}) async {
  _chosen.clear();
  final dir = Directory.systemTemp.createTempSync('mini');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('avet/vpn'),
    (call) async => call.method == 'dir' ? dir.path : null,
  );
  final problems = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) =>
      problems.add(d.exceptionAsString().split('\n').first);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [engineProvider.overrideWith(() => _Fake(state))],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Home(look: look),
      ),
    ),
  );
  await tester.pump();
  FlutterError.onError = old;
  return problems;
}

void main() {
  testWidgets('Auto first, each country once with its best ping', (t) async {
    await _show(t, _on());
    expect(find.text('Германия'), findsOneWidget);
    expect(find.text('92 мс'), findsOneWidget);
    expect(find.text('140 мс'), findsNothing);
    expect(find.text('Швеция'), findsOneWidget);
    expect(find.text('нет ответа'), findsOneWidget);
    // (the last of them is the list's: the card above names the server in use)
    double y(String s) => t.getTopLeft(find.text(s).last).dy;
    expect(y('Авто'), lessThan(y('Германия')));
    expect(y('Германия'), lessThan(y('Нидерланды')));
    expect(y('Нидерланды'), lessThan(y('Швеция')));
    // the card under the button: the server in use, its network and its ping
    expect(find.text('Германия 2'), findsOneWidget);
    expect(find.text('Включено · Wi-Fi'), findsOneWidget);
    expect(find.text('92'), findsOneWidget);
  });

  testWidgets('a country tapped is chosen by its fastest server', (t) async {
    await _show(t, _on());
    await t.tap(find.text('Нидерланды'));
    await t.pump();
    await t.tap(find.text('Германия'));
    await t.pump();
    await t.tap(find.text('Авто'));
    await t.pump();
    expect(_chosen, ['🇳🇱 Нидерланды', '🇩🇪 Германия 2', 'auto-wifi']);
  });

  testWidgets('the numbers and variants of one place are one line', (t) async {
    await _show(
      t,
      _many({
        '🇩🇪 Германия ⚡⚡': 90,
        '🇩🇪 Доступ - Германия': 80,
        '🇩🇪 Германия 3': 120,
      }),
    );
    expect(find.text('Германия'), findsOneWidget);
    expect(find.text('80 мс'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    // (on mobile data the whitelist ones are the list)
    await _show(
      t,
      _many({
        '🇷🇺 LTE-Антиглушилка №1': 70,
        '🇷🇺 LTE-Антиглушилка №6': 60,
        '🇷🇺 LTE-Антиглушилка №12': 65,
      }).copyWith(network: 'mobile'),
    );
    expect(find.textContaining('Антиглушилка'), findsOneWidget);
    expect(find.text('60 мс'), findsOneWidget);
  });

  testWidgets('five countries are in sight, the rest turn under Auto', (
    t,
  ) async {
    final s = _many({
      '🇩🇪 Германия': 10,
      '🇳🇱 Нидерланды': 20,
      '🇸🇪 Швеция': 30,
      '🇫🇮 Финляндия': 40,
      '🇵🇱 Польша': 50,
      '🇫🇷 Франция': 60,
      '🇨🇿 Чехия': 70,
      '🇦🇹 Австрия': 80,
    });
    await _show(
      t,
      s.copyWith(selected: '🇨🇿 Чехия'),
      size: const Size(400, 900),
    );
    // (the last of them is the list's: the card above names the server in use)
    double y(String s) => t.getTopLeft(find.text(s).last).dy;
    // the chosen one first
    expect(y('Чехия'), lessThan(y('Германия')));
    // five lines and no part of a sixth
    final list = t.getRect(find.byType(ListView));
    expect(list.height % (list.height / 5), 0);
    expect(find.text('Польша').hitTestable(), findsNothing);
    expect(find.text('Австрия'), findsNothing);
    final auto = y('Авто');
    await t.drag(find.text('Германия'), const Offset(0, -100));
    await t.pumpAndSettle();
    final at = t
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
    expect(at % (list.height / 5), closeTo(0, .5));
    await t.drag(find.text('Швеция'), const Offset(0, -600));
    await t.pumpAndSettle();
    expect(find.text('Австрия').hitTestable(), findsOneWidget);
    expect(y('Авто'), auto);
  });

  testWidgets('every size of screen: nothing overflows, five countries fit', (
    t,
  ) async {
    final s = _many({
      '🇩🇪 Германия': 10,
      '🇳🇱 Нидерланды': 20,
      '🇸🇪 Швеция': 30,
      '🇫🇮 Финляндия': 40,
      '🇵🇱 Польша': 50,
    }).copyWith(heldPing: 10, autoNow: '🇩🇪 Германия');
    for (final size in const [
      Size(320, 568),
      Size(360, 640),
      Size(360, 740),
      Size(411, 900),
      Size(750, 830),
      Size(800, 360),
    ]) {
      for (final scale in [1.0, 1.3]) {
        final problems = await _show(t, s, size: size, scale: scale);
        expect(problems, isEmpty, reason: '$size x$scale');
        if (size.height >= 640 && scale == 1) {
          // all five from an ordinary phone up, four on a low one
          expect(
            find
                .text(size.height >= 740 ? 'Польша' : 'Финляндия')
                .hitTestable(),
            findsOneWidget,
            reason: '$size',
          );
        }
        await t.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('the ping is asked for, only while on', (t) async {
    await _show(t, _on());
    await t.tap(find.text('Пинг'));
    await t.pump();
    expect(_chosen, ['ping']);
    await t.pumpWidget(const SizedBox());
    await _show(t, _on().copyWith(phase: Phase.off, states: const []));
    await t.tap(find.text('Пинг'));
    await t.pump();
    expect(_chosen, isEmpty);
  });

  testWidgets('the screen is made anew only for what it shows', (t) async {
    await _show(t, _on());
    final engine =
        ProviderScope.containerOf(
              t.element(find.byType(Home)),
            ).read(engineProvider.notifier)
            as _Fake;
    final was = t.widget(find.text('Авто'));
    engine.put(engine.initial.copyWith(rev: 7, open: 40, totalDown: 1000));
    await t.pump();
    expect(identical(t.widget(find.text('Авто')), was), isTrue);
    engine.put(
      engine.initial.copyWith(
        states: const [ServerState('🇩🇪 Германия 2', 55)],
      ),
    );
    await t.pump();
    expect(find.text('55 мс'), findsOneWidget);
  });

  testWidgets('no network is said; a server taken for a while stays Auto', (
    t,
  ) async {
    await _show(t, _on().copyWith(offline: true));
    expect(find.text('Нет сети'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    Engine.tempPick.value = '🇳🇱 Нидерланды';
    addTearDown(() => Engine.tempPick.value = null);
    await _show(t, _on().copyWith(selected: '🇳🇱 Нидерланды'));
    // the framed line is Auto's
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('chosen')),
        matching: find.text('Авто'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the battery is asked about once, when the VPN is on', (t) async {
    _asked = false;
    addTearDown(() => _asked = true);
    await _show(t, _on());
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    await t.tap(find.text('Разрешить'));
    await t.pumpAndSettle();
    expect(_chosen, ['battery']);
    expect(_asked, isTrue);
  });

  testWidgets('a newer build is told of', (t) async {
    await _show(
      t,
      _on(),
      look: () async => const UpdateInfo(
        version: '1.1.0',
        build: 3000,
        apk: 'a.apk',
        size: 1,
        notes: '',
      ),
    );
    await t.pump(const Duration(seconds: 11));
    await t.pumpAndSettle();
    expect(find.text('Вышла версия 1.1.0'), findsOneWidget);
    await t.tap(find.text('Позже'));
    await t.pumpAndSettle();
    expect(find.text('Вышла версия 1.1.0'), findsNothing);
  });

  testWidgets('a wide screen: the button and the list are in the middle', (
    t,
  ) async {
    await _show(t, _on(), size: const Size(750, 830));
    // under the header: as much room over the button as under the list
    final head = t.getBottomLeft(find.byTooltip('Настройки')).dy;
    final button = t.getRect(
      find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Power'),
    );
    final card = t.getRect(find.byType(GlassCard).last);
    expect((button.top - head - (830 - 12 - card.bottom)).abs(), lessThan(8));
  });

  testWidgets('mobile data: the ordinary servers under the whitelist ones', (
    t,
  ) async {
    final lte = _many({
      '🇩🇪 Германия БС': 90,
      '🇳🇱 Нидерланды': 60,
      '🇸🇪 Швеция': 0,
    }).copyWith(network: 'mobile', selected: 'auto-mobile');
    expect(await _show(t, lte), isEmpty);
    // (the last of them is the list's: the card above names the server in use)
    double y(String s) => t.getTopLeft(find.text(s).last).dy;
    expect(y('Германия · БС'), lessThan(y('Обычные')));
    expect(y('Обычные'), lessThan(y('Нидерланды')));
    expect(y('Нидерланды'), lessThan(y('Швеция')));
    // (not asked yet as likely as silent: no "нет ответа" for them)
    expect(find.text('нет ответа'), findsNothing);
    // the ping asks all of them, not the network's Auto only
    await t.tap(find.text('Пинг'));
    await t.pump();
    expect(_chosen, ['ping all']);
    // one taken by hand stands first, over the line
    await t.tap(find.text('Нидерланды'));
    await t.pump();
    expect(y('Нидерланды'), lessThan(y('Германия · БС')));
  });

  testWidgets('Wi-Fi: no line of ordinary ones', (t) async {
    await _show(t, _many({'🇩🇪 Германия БС': 90, '🇳🇱 Нидерланды': 60}));
    expect(find.text('Обычные'), findsNothing);
  });

  testWidgets('no subscription: the link is asked for', (t) async {
    await _show(t, const EngineState(ready: true));
    expect(find.text('Вставьте ссылку подписки'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    // several servers, a line each, are handed on as they were pasted
    const two = '''
vless://a
ss://b''';
    await t.enterText(find.byType(TextField), two);
    await t.tap(find.text('Добавить'));
    await t.pump();
    expect(_chosen, [two]);
  });

  testWidgets('off, and an error is said in words', (t) async {
    await _show(
      t,
      _on().copyWith(phase: Phase.off, error: 'нет сети', states: const []),
    );
    expect(find.text('Выключено'), findsOneWidget);
    expect(find.text('нет сети'), findsOneWidget);
    expect(find.text('Авто'), findsNothing);
  });

  testWidgets('a small phone with large letters: nothing overflows', (t) async {
    for (final s in [_on(), const EngineState(ready: true)]) {
      final problems = await _show(
        t,
        s,
        size: const Size(320, 640),
        scale: 1.3,
      );
      expect(problems, isEmpty);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
    'all MiniLook themes render cleanly across states, small screens, and same-accent switches',
    (t) async {
      final prevLook = MiniLook.index;
      final dir = Directory.systemTemp.createTempSync('mini_themes');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('avet/vpn'),
        (call) async => call.method == 'dir' ? dir.path : null,
      );
      final problems = <String>[];
      final old = FlutterError.onError;
      FlutterError.onError = (d) => problems.add(
        '${MiniLook.now.name}: ${d.exceptionAsString().split('\n').first}',
      );
      addTearDown(() {
        t.view.reset();
        MiniLook.index = prevLook;
        FlutterError.onError = old;
      });

      for (var i = 0; i < MiniLook.all.length; i++) {
        MiniLook.index = i;
        for (final (size, scale) in const [
          (Size(400, 840), 1.0),
          (Size(320, 568), 1.3),
        ]) {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          for (final brightness in [Brightness.dark, Brightness.light]) {
            for (final s in [
              _on(),
              _on().copyWith(phase: Phase.connecting),
              _on().copyWith(phase: Phase.off, states: const []),
            ]) {
              await t.pumpWidget(
                ProviderScope(
                  overrides: [engineProvider.overrideWith(() => _Fake(s))],
                  child: MaterialApp(
                    theme: MiniApp.themeFor(brightness),
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(textScaler: TextScaler.linear(scale)),
                      child: child!,
                    ),
                    home: const Home(look: _noBuild),
                  ),
                ),
              );
              await t.pump();
              await t.pumpWidget(const SizedBox());
            }
          }
        }
      }

      // Same-accent theme pairs must still produce distinct ThemeExtension values so all routes rebuild.
      expect(
        MiniApp.themeFor(Brightness.dark).extension<MiniLookTheme>(),
        isNot(equals(() {
          MiniLook.index = 0;
          return MiniApp.themeFor(Brightness.dark).extension<MiniLookTheme>();
        }())),
      );
      MiniLook.index = 0;
      final glassExt = MiniApp.themeFor(
        Brightness.dark,
      ).extension<MiniLookTheme>();
      MiniLook.index = 5;
      final mosaicExt = MiniApp.themeFor(
        Brightness.dark,
      ).extension<MiniLookTheme>();
      expect(glassExt, isNot(equals(mosaicExt)));
      MiniLook.index = 4;
      final rubyExt = MiniApp.themeFor(
        Brightness.dark,
      ).extension<MiniLookTheme>();
      MiniLook.index = 6;
      final studioExt = MiniApp.themeFor(
        Brightness.dark,
      ).extension<MiniLookTheme>();
      expect(rubyExt, isNot(equals(studioExt)));

      expect(problems, isEmpty, reason: problems.join('\n'));
    },
  );
}

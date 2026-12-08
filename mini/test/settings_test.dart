import 'dart:io';

import 'package:avet/state/engine.dart';
import 'package:avet/ui/settings.dart';
import 'package:avet/ui/settings/dns.dart';
import 'package:avet/ui/settings/general.dart';
import 'package:avet/ui/settings/ping.dart';
import 'package:avet/ui/settings/routing.dart';
import 'package:avet/ui/settings/servers.dart';
import 'package:avet/ui/settings/subscription.dart';
import 'package:avet/data/donation.dart';
import 'package:avet/ui/settings/thanks.dart';
import 'package:avet/ui/settings/updates.dart';
import 'package:avet/update/update.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _calls = <String>[];

class _Fake extends Engine {
  @override
  EngineState build() => EngineState(
    ready: true,
    subs: [SubInfo('https://example.com/s', custom: 'Моя')],
    servers: [
      {'tag': '🇩🇪 Германия'},
      {'tag': '🇳🇱 Нидерланды'},
      {'tag': '🇺🇸 США'},
      {'tag': '🇦🇲 Армения'},
    ],
  );

  @override
  void setWithoutCis(bool on) =>
      state = state.copyWith(rules: state.rules.withoutCis(on));

  @override
  void setRules(RuleSettings rules) => state = state.copyWith(rules: rules);

  @override
  void setSubscriptionCountry(
    String url,
    String code,
    bool on, {
    required bool mobile,
    bool spare = false,
  }) => _calls.add('$code $on mobile=$mobile spare=$spare');

  @override
  Future<bool> batteryFree() async => false;
}

late ProviderContainer _box;

Future<UpdateInfo?> _none() async => null;

Future<UpdateInfo?> _newer() async => const UpdateInfo(
  version: '1.1.0',
  build: 2,
  apk: 'a.apk',
  size: 1,
  notes: '',
);

Future<List<String>> _show(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(400, 2000),
  double scale = 1,
}) async {
  _calls.clear();
  final dir = Directory.systemTemp.createTempSync('mini');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('avet/vpn'),
    (call) async => switch (call.method) {
      'dir' => dir.path,
      'version' => {'name': '1.0.0', 'code': 1},
      _ => null,
    },
  );
  final problems = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) =>
      problems.add(d.exceptionAsString().split('\n').first);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _box = ProviderContainer(overrides: [engineProvider.overrideWith(_Fake.new)]);
  addTearDown(_box.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: _box,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  await tester.pump();
  FlutterError.onError = old;
  return problems;
}

RuleSettings get _rules => _box.read(engineProvider).rules;

void main() {
  testWidgets('the sections', (t) async {
    await _show(t, const Settings());
    for (final s in [
      'Подписка',
      'Серверы',
      'Маршрутизация',
      'Пинг',
      'DNS',
      'Общие',
      'Обновления',
      'Поблагодарить разработчика',
    ]) {
      expect(find.text(s), findsOneWidget);
    }
  });

  testWidgets('a country off for Wi-Fi leaves mobile data as it was', (
    t,
  ) async {
    await _show(t, const ServersPage());
    await t.tap(find.text('Германия'));
    await t.pump();
    expect(_calls, ['DE false mobile=false spare=false']);
    _calls.clear();
    await t.tap(find.text('LTE'));
    await t.pump();
    await t.tap(find.text('Нидерланды'));
    await t.pump();
    expect(_calls, [
      'NL false mobile=true spare=false',
      'NL false mobile=true spare=true',
    ]);
    await t.tap(find.text('Только Европа'));
    await t.pump();
    expect(_rules.europeOnly, isTrue);
  });

  testWidgets('three choices of servers: the world, Europe, all but the CIS', (
    t,
  ) async {
    Engine.wholeCis = true;
    addTearDown(() => Engine.wholeCis = false);
    await _show(t, const ServersPage());
    // as it comes: all but the CIS, Armenia is not offered
    expect(find.text('США'), findsOneWidget);
    expect(find.text('Армения'), findsNothing);
    await t.tap(find.text('Весь мир'));
    await t.pump();
    expect((_rules.europeOnly, _rules.cisOnly), (false, false));
    expect(find.text('Армения'), findsOneWidget);
    await t.tap(find.text('Только Европа'));
    await t.pump();
    expect(_rules.europeOnly, isTrue);
    expect(find.text('США'), findsNothing);
    expect(find.text('Германия'), findsOneWidget);
    await t.tap(find.text('Все, кроме СНГ'));
    await t.pump();
    expect((_rules.europeOnly, _rules.cisOnly), (false, true));
    expect(find.text('США'), findsOneWidget);
    expect(find.text('Армения'), findsNothing);
  });

  testWidgets('ping and DNS choices land in the rules', (t) async {
    await _show(t, const PingPage());
    await t.tap(find.text('10 мин'));
    await t.pump();
    // Wi-Fi's wait and mobile data's are set apart: Wi-Fi's chips first, LTE's under them
    await t.tap(find.text('5 с'));
    await t.pump();
    await t.tap(find.text('60 с').last);
    await t.pump();
    await t.tap(find.text('Проверять при открытии'));
    await t.pump();
    expect(_rules.pingEvery, 10);
    expect(_rules.pingTimeout, 5);
    expect(_rules.pingTimeoutLte, 60);
    expect(_rules.pingOnOpen, isFalse);

    await t.pumpWidget(const SizedBox());
    await _show(t, const DnsPage());
    await t.tap(find.text('Cloudflare').first);
    await t.pump();
    await t.tap(find.text('Яндекс'));
    await t.pump();
    expect(_rules.dns, 1);
    expect(_rules.directDns, '77.88.8.8');
  });

  testWidgets('boot and theme', (t) async {
    await _show(t, const GeneralPage());
    await t.tap(find.text('Включать после перезагрузки'));
    await t.pump();
    await t.tap(find.text('Тёмная'));
    await t.pump();
    expect(_rules.boot, isFalse);
    expect(_rules.theme, 2);
  });

  test('each way of routing is read back as it was set', () {
    for (final w in Way.values) {
      for (final from in Way.values) {
        expect(
          wayOf(withWay(withWay(const RuleSettings(), from), w)),
          w,
          reason: '$from then $w',
        );
      }
    }
    expect(wayOf(const RuleSettings()), Way.blocked);
  });

  testWidgets('routing: the way, an own site, apps and the ad blocking', (
    t,
  ) async {
    await _show(t, const RoutingPage(), size: const Size(400, 3000));
    Future<void> tap(String text) async {
      await t.tap(find.text(text));
      await t.pump();
    }

    await tap('Всё, кроме российского');
    expect(wayOf(_rules), Way.abroad);
    await t.enterText(find.byType(TextField), 'https://www.Example.com/page');
    await tap('Напрямую');
    await t.tap(find.byTooltip('Добавить'));
    await t.pump();
    expect(_rules.userSites, [
      {'d': 'example.com', 'vpn': false},
    ]);
    await tap('Выбранные мимо VPN');
    expect(_rules.appMode, 1);
    await tap('Блокировать рекламу');
    expect(_rules.adLevel, 2);
    await tap('Всё через VPN');
    expect(find.text('Что в списках'), findsNothing);
  });

  test('what asks for a new start of the tunnel', () {
    const a = EngineState();
    String mark(RuleSettings r) => tunnelMark(a.copyWith(rules: r));
    const r = RuleSettings();
    expect(mark(r.copyWith(theme: 2, boot: false, pingOnOpen: false)), mark(r));
    expect(mark(r.copyWith(dns: 1)), isNot(mark(r)));
    expect(mark(r.copyWith(apps: ['a'], appMode: 1)), isNot(mark(r)));
    expect(mark(r.copyWith(europeOnly: true)), isNot(mark(r)));
    expect(mark(r.copyWith(global: true)), isNot(mark(r)));
    expect(mark(r.copyWith(adLevel: 2)), isNot(mark(r)));
    expect(
      tunnelMark(
        a.copyWith(
          subs: [
            SubInfo('u', off: ['DE']),
          ],
        ),
      ),
      isNot(tunnelMark(a.copyWith(subs: [SubInfo('u')]))),
    );
  });

  testWidgets('updates: none yet, then a newer one', (t) async {
    await _show(t, const UpdatesPage(look: _none));
    await t.pump();
    expect(find.text('Обновления для Mini ещё не выходили'), findsOneWidget);
    expect(find.text('Установлена 1.0.0 (1)'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await _show(t, const UpdatesPage(look: _newer));
    await t.pump();
    expect(find.text('Вышла версия 1.1.0'), findsOneWidget);
    expect(find.text('Скачать и установить'), findsOneWidget);
  });

  testWidgets('thanks: every card is shown', (t) async {
    await _show(t, const ThanksPage());
    for (final c in donationCards) {
      expect(find.text(formatCardNumber(c.number)), findsOneWidget);
    }
  });

  testWidgets('a small phone with large letters: nothing overflows', (t) async {
    for (final page in const <Widget>[
      Settings(),
      SubscriptionPage(),
      ServersPage(),
      PingPage(),
      DnsPage(),
      GeneralPage(),
      RoutingPage(),
      ThanksPage(),
      UpdatesPage(look: _none),
    ]) {
      final problems = await _show(
        t,
        page,
        size: const Size(320, 640),
        scale: 1.3,
      );
      expect(problems, isEmpty, reason: '$page');
      await t.pumpWidget(const SizedBox());
    }
  });
}

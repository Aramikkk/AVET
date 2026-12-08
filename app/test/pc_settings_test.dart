import 'dart:io';

import 'package:avet/state/engine.dart';
import 'package:avet/ui/settings_page.dart';
import 'package:avet/ui/widgets.dart' show Sheen;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake extends Engine {
  @override
  EngineState build() => EngineState(
    ready: true,
    rules: const RuleSettings(style: 3, aiGroup: true, appMode: 1, mux: true),
    subs: [SubInfo('https://example.com/s', title: 'AVET')],
    servers: [
      {'tag': '🇩🇪 Германия', 'type': 'vless', 'server': 'example.com'},
    ],
  );
}

/// words of things only a phone has
final _phone = RegExp(
  'телефон|android|вибрац|уведомлен|батаре|LTE|Wi-Fi|мобильн|белы[хе] спис|QR|камер|APK|плитк[аи] в шторк',
  caseSensitive: false,
);

/// the pages opened from the settings, by the names of their rows (a page's own rows after it)
const _pages = <String, List<String>>{
  'Подписки': [],
  'Управление подписками': [],
  'Серверы': [],
  'Автовыбор': [],
  'Маршрутизация': [
    'Свой сервер для приложений',
    'ИИ: один сервер',
    'Направление сайтов',
  ],
  'Запуск и подключение': ['Автозапуск', 'Сеть'],
  'DNS': [],
  'Пинг': [],
  'Общие': ['Приложение', 'Экономия', 'Входящие', 'Реклама', 'Резервная копия'],
  'Темы': [],
  'Логи': [],
};

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  testWidgets("the computer's settings speak of nothing only a phone has", (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final dir = Directory.systemTemp.createTempSync('avet');
    for (final channel in ['avet/vpn', 'avet/window']) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(channel),
        (call) async => call.method == 'dir' ? dir.path : null,
      );
    }
    final problems = <String>[];
    final old = FlutterError.onError;
    FlutterError.onError = (d) =>
        problems.add(d.exceptionAsString().split('\n').first);
    // (tall: every row of a page is built)
    tester.view.physicalSize = const Size(1000, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [engineProvider.overrideWith(_Fake.new)],
        child: MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: SettingsPage()),
        ),
      ),
    );
    await _settle(tester);

    final said = <String>{};
    void read(String page) {
      for (final w in find.byType(Text).evaluate()) {
        final text = (w.widget as Text).data ?? '';
        if (_phone.hasMatch(text)) said.add('$page: $text');
      }
    }

    Future<bool> open(String name) async {
      final row = find.text(name).hitTestable();
      if (row.evaluate().isEmpty) {
        said.add('no row "$name"');
        return false;
      }
      await tester.tap(row.last);
      await _settle(tester);
      return true;
    }

    Future<void> back() async {
      navigator.currentState!.pop();
      await _settle(tester);
    }

    read('Настройки');
    for (final e in _pages.entries) {
      if (!await open(e.key)) continue;
      read(e.key);
      for (final inner in e.value) {
        if (!await open(inner)) continue;
        read('${e.key} / $inner');
        await back();
      }
      await back();
    }
    // what only a phone has is not even offered
    for (final gone in ['Отклик', 'Работа в фоне', 'Паузы и дом']) {
      expect(find.text(gone), findsNothing);
    }
    FlutterError.onError = old;
    await tester.pumpWidget(const SizedBox());
    Sheen.clock.stop();
    await tester.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
    expect(said.toList(), isEmpty);
    // (the stand-in engine has no folder: what it would read from there is not the screens' fault)
    expect(problems.where((p) => !p.contains('null/')), isEmpty);
  });
}

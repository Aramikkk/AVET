import 'package:avet/config/config_builder.dart';
import 'package:avet/config/rules.dart';
import 'package:avet/core/control.dart';
import 'package:avet/data/flows.dart';
import 'package:avet/routing/routing.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/subscription/links.dart';
import 'package:avet/ui/dock_sheets.dart';
import 'package:avet/ui/servers_page.dart';
import 'package:avet/ui/settings_page.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubEngine extends Engine {
  _StubEngine(this._initial);

  final EngineState _initial;

  @override
  EngineState build() => _initial;

  @override
  void setRules(RuleSettings rules) {
    state = state.copyWith(rules: rules);
  }

  @override
  void togglePin(String tag) {
    final now = state.rules.pinned;
    final next = now.contains(tag)
        ? [
            for (final t in now)
              if (t != tag) t,
          ]
        : [...now, tag];
    state = state.copyWith(rules: state.rules.copyWith(pinned: next));
  }

  @override
  void togglePinGroup(Iterable<String> tags) {
    final set = tags.toSet();
    if (set.isEmpty) return;
    if (set.length == 1) {
      togglePin(set.first);
      return;
    }
    final now = state.rules.pinned;
    final anyPinned = now.any(set.contains);
    final next = anyPinned
        ? [
            for (final t in now)
              if (!set.contains(t)) t,
          ]
        : [
            ...now,
            for (final t in set)
              if (!now.contains(t)) t,
          ];
    state = state.copyWith(rules: state.rules.copyWith(pinned: next));
  }

  @override
  Future<bool> batteryFree() async => false;
}

void main() {
  test('formatRouteRule maps sing-box rules to concise Russian labels', () {
    expect(
      formatRouteRule('domain=[mtalk.google.com]', direct: true, server: 'direct'),
      'Google FCM',
    );
    expect(
      formatRouteRule('port=[5228]', direct: true, server: 'direct'),
      'Google FCM',
    );
    expect(
      formatRouteRule('domain_suffix=[claude.ai]', direct: false, server: 'ai-wifi'),
      'ИИ-группа',
    );
    expect(
      formatRouteRule('domain_suffix=[ru, su]', direct: true, server: 'direct'),
      'Российские сайты',
    );
    expect(
      formatRouteRule('package_name=[ru.sberbankmobile]', direct: true, server: 'direct'),
      'Российские прил.',
    );
    expect(
      formatRouteRule('package_name=[com.instagram.android]', direct: false, server: 'DE'),
      'Список приложений',
    );
    expect(
      formatRouteRule('ip_is_private=true', direct: true, server: 'direct'),
      'Локальная сеть',
    );
    expect(
      formatRouteRule('rule_set=[adblock]', direct: false, server: 'block'),
      'Блокировка рекламы',
    );
    expect(
      formatRouteRule('', direct: false, server: 'DE'),
      'VPN по умолчанию',
    );
    expect(
      formatRouteRule('final', direct: true, server: 'direct'),
      'Обход по умолчанию',
    );
    expect(
      formatRouteRule('domain_suffix=[example.com]', direct: false, server: 'site-youtube'),
      'Свой сервер сайта',
    );
    expect(
      formatRouteRule('package_name=[com.foo]', direct: false, server: 'app-com.foo'),
      'Свой сервер прил.',
    );
    // Real sing-box 1.14 strings where `server` is the leaf node and the group sits in `=> route(...)`
    expect(
      formatRouteRule('domain_suffix=[youtube.com] => route(site-youtube-wifi)', direct: false, server: 'DE'),
      'Свой сервер сайта',
    );
    expect(
      formatRouteRule('package_name=[com.foo] => route(site-app-com.foo-wifi)', direct: false, server: 'DE'),
      'Свой сервер прил.',
    );
    expect(
      formatRouteRule('domain_suffix=[ai-chat.bsg.brave.com ai.com ai.google.dev...] => route(select)', direct: false, server: 'DE'),
      'ИИ-группа',
    );
    expect(
      formatRouteRule('process_path_regex=[(?i)(^|[\\\\/])chrome\\.exe\$] => route(direct)', direct: true, server: 'direct'),
      'Прямая программа',
    );
    expect(
      formatRouteRule('domain_suffix=[rust-lang.org] => route(direct)', direct: true, server: 'direct'),
      'Прямой сайт',
    );
    expect(
      formatRouteRule('package_name=[com.tencent.mm] => route(direct)', direct: true, server: 'direct'),
      'Прямое прил.',
    );
  });

  test('Conn.parse caps oversized package_name rules and FlowTracker handles 6-field restore', () {
    final longRule =
        'package_name=[${List.generate(200, (i) => 'ru.app$i.pkg').join(' ')}] => route(direct)';
    final conns = Conn.parse({
      'connections': [
        {
          'id': 'c1',
          'chains': ['direct'],
          'rule': longRule,
          'upload': 10,
          'download': 20,
          'metadata': {'processPath': 'ru.sberbankmobile', 'host': 'sber.ru'},
        },
      ],
    });
    expect(conns.single.rule.length, lessThanOrEqualTo(160));
    expect(conns.single.rule, contains('route(direct)'));

    final tracker = FlowTracker();
    tracker.restore({
      'flows': [
        ['com.example', 'a.com', 'DE', 100, 1, 1000],
        ['bad'],
      ],
    });
    expect(tracker.flows.length, 1);
    expect(tracker.flows.values.single.rule, '');
  });

  test('Links strips vlessRoute :abcd suffix and falls back to password for REALITY pbk', () {
    const key1 = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
    const key2 = 'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
    final parsed = Links.parseSubscription([
      'vless://11111111-1111-1111-1111-111111111111:abcd@de.example.com:443?security=reality&sni=example.com&password=$key1&sid=0102#DE',
      'vless://11111111-1111-1111-1111-111111111111@nl.example.com:443?security=reality&pbk=$key2&password=IGNORED#NL',
    ].join('\n'));
    expect(parsed.length, 2);
    expect(parsed[0]['uuid'], '11111111-1111-1111-1111-111111111111');
    expect(((parsed[0]['tls']! as Map)['reality']! as Map)['public_key'], key1);
    expect(((parsed[1]['tls']! as Map)['reality']! as Map)['public_key'], key2);
  });

  test('Conn.parse and FlowTracker preserve matched rule across json round-trip', () {
    final conns = Conn.parse({
      'connections': [
        {
          'id': 'c1',
          'chains': ['direct'],
          'rule': 'port=[5228]',
          'rulePayload': '5228',
          'upload': 100,
          'download': 500,
          'metadata': {
            'processPath': 'com.samsung.wearable.watch7plugin',
            'host': '142.251.127.188',
          },
        },
      ],
    });
    expect(conns.single.rule, 'port=[5228]');

    final tracker = FlowTracker();
    tracker.update(conns, DateTime.now());
    final g = tracker.groups(byApp: true).single;
    expect(g.topRule, 'Google FCM');

    final json = tracker.toJson();
    final restored = FlowTracker()..restore(json);
    expect(restored.groups(byApp: true).single.topRule, 'Google FCM');
  });

  test('RuleSettings round-trips onlyPinned and automation flags', () {
    const r = RuleSettings(onlyPinned: true, automation: true, pinned: ['DE']);
    final back = RuleSettings.fromJson(r.toJson());
    expect(back.onlyPinned, isTrue);
    expect(back.automation, isTrue);
    expect(back.pinned, ['DE']);

    final def = RuleSettings.fromJson({});
    expect(def.onlyPinned, isFalse);
    expect(def.automation, isFalse);
  });

  test('ConfigBuilder.buildForNetworks restricts only Auto groups when autoWifi/autoMobile provided', () {
    final servers = Links.parseSubscription([
      'vless://11111111-1111-1111-1111-111111111111@de.example.com:443?security=none#DE',
      'vless://11111111-1111-1111-1111-111111111111@nl.example.com:443?security=none#NL',
      'trojan://p@se.example.com:443#LTE Only - SE',
    ].join('\n'));
    final cfg = ConfigBuilder.buildForNetworks(
      wifi: [servers[0], servers[1]],
      mobile: [servers[2]],
      autoWifi: [servers[1]],
      autoMobile: const [], // empty falls back to full mobile pool
    );
    final outbounds = (cfg['outbounds']! as List).cast<Map>();
    final select = outbounds.firstWhere((o) => o['tag'] == ConfigBuilder.selectTag);
    final autoWifi = outbounds.firstWhere((o) => o['tag'] == ConfigBuilder.autoFor('wifi'));
    final autoMobile = outbounds.firstWhere((o) => o['tag'] == ConfigBuilder.autoFor('mobile'));

    // Manual selector keeps every server.
    expect(select['outbounds'], containsAll(['DE', 'NL', 'LTE Only - SE']));
    // Auto Wi-Fi restricted strictly to starred NL.
    expect(autoWifi['outbounds'], ['NL']);
    // Empty starred mobile pool safely falls back to all mobile servers.
    expect(autoMobile['outbounds'], ['LTE Only - SE']);
  });

  test('Claude service and aiProxy group include refreshed Anthropic/Claude domains', () {
    final expected = [
      'claude.ai',
      'claude.com',
      'anthropic.com',
      'claudeusercontent.com',
      'clau.de',
      'claude.app',
      'claude.dev',
      'claude.new',
      'claude.site',
      'claudeacademy.com',
      'claudemcpclient.com',
      'claudemcpcontent.com',
      'claudepages.dev',
      'claudestudio.com',
      'ant.dev',
      'antspace.dev',
      'anthropic.team',
      'servd-anthropic-website.b-cdn.net',
    ];
    final claude = services.firstWhere((s) => s.key == 'claude');
    expect(claude.domains, containsAll(expected));

    final aiGroup = routeGroups.firstWhere((g) => g.key == 'aiProxy');
    expect(aiGroup.domains, containsAll(expected));
  });

  testWidgets('ServersPage renders star toggles and starred filter segment', (tester) async {
    final oldStyle = Palette.style;
    Palette.style = 4;
    addTearDown(() => Palette.style = oldStyle);

    final eng = _StubEngine(
      const EngineState(
        ready: true,
        phase: Phase.on,
        network: 'wifi',
        selected: 'auto-wifi',
        autoNow: '🇩🇪 Германия',
        servers: [
          {'tag': '🇩🇪 Германия', 'type': 'vless'},
          {'tag': '🇳🇱 Нидерланды', 'type': 'vless'},
        ],
        states: [
          ServerState('🇩🇪 Германия', 50),
          ServerState('🇳🇱 Нидерланды', 70),
        ],
        rules: RuleSettings(pinned: ['🇳🇱 Нидерланды'], onlyPinned: true),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [engineProvider.overrideWith(() => eng)],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(body: ServersPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Избранные (1)'), findsOneWidget);
    expect(find.text('ТОЛЬКО ИЗБРАННЫЕ · 1'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsWidgets);

    // Filter to starred only
    await tester.tap(find.text('Избранные (1)'));
    await tester.pumpAndSettle();
    expect(find.text('НИДЕРЛАНДЫ'), findsOneWidget);
    expect(find.text('ГЕРМАНИЯ'), findsNothing);
  });

  testWidgets('SettingsPage shows live battery banner, onlyPinned switch, and Automation actions', (
    tester,
  ) async {
    final oldStyle = Palette.style;
    Palette.style = 4;
    addTearDown(() => Palette.style = oldStyle);

    final eng = _StubEngine(const EngineState(ready: true, phase: Phase.on));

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

    // Battery banner appears when batteryFree() == false.
    expect(find.text('Оптимизация батареи включена'), findsOneWidget);

    // Navigate to Автовыбор -> verify Только избранные серверы toggle.
    await tester.tap(find.text('Автовыбор'));
    await tester.pumpAndSettle();
    expect(find.text('Только избранные серверы'), findsOneWidget);
    await tester.tap(find.text('Только избранные серверы'));
    await tester.pumpAndSettle();
    expect(eng.state.rules.onlyPinned, isTrue);

    // Back -> Запуск и подключение -> Автоматизация -> toggle on -> 3 broadcast actions visible.
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    final launchRow = find.text('Запуск и подключение');
    await Scrollable.ensureVisible(tester.element(launchRow), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(launchRow);
    await tester.pumpAndSettle();
    final autoRow = find.text('Автоматизация');
    await Scrollable.ensureVisible(tester.element(autoRow), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(autoRow);
    await tester.pumpAndSettle();
    expect(find.text('Внешнее управление (Broadcast)'), findsOneWidget);
    await tester.tap(find.text('Внешнее управление (Broadcast)'));
    await tester.pumpAndSettle();
    expect(eng.state.rules.automation, isTrue);
    expect(eng.state.rules.automationKey, isNotEmpty);
    expect(find.text('app.avet'), findsOneWidget);
    expect(find.text('key:${eng.state.rules.automationKey}'), findsOneWidget);
    expect(find.text('app.avet.action.CONNECT'), findsOneWidget);
    expect(find.text('app.avet.action.DISCONNECT'), findsOneWidget);
    expect(find.text('app.avet.action.TOGGLE'), findsOneWidget);
  });

  testWidgets('showNetworkServers on Sand renders stars, group toggle, and starred filter', (
    tester,
  ) async {
    final oldStyle = Palette.style;
    Palette.style = 4;
    addTearDown(() => Palette.style = oldStyle);

    final eng = _StubEngine(
      const EngineState(
        ready: true,
        phase: Phase.on,
        network: 'wifi',
        selected: 'auto-wifi',
        autoNow: '🇪🇪 Эстония',
        servers: [
          {'tag': '🇪🇪 Эстония', 'type': 'vless'},
          {'tag': '🇩🇪 Германия 1', 'type': 'vless'},
          {'tag': '🇩🇪 Германия 2', 'type': 'vless'},
        ],
        states: [
          ServerState('🇪🇪 Эстония', 45),
          ServerState('🇩🇪 Германия 1', 60),
          ServerState('🇩🇪 Германия 2', 75),
        ],
        rules: RuleSettings(pinned: ['🇪🇪 Эстония'], onlyPinned: true),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [engineProvider.overrideWith(() => eng)],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showNetworkServers(context),
                  child: const Text('OPEN'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    // Filter segment & Auto onlyPinned caption appear
    expect(find.text('Избранные (1)'), findsOneWidget);
    expect(find.textContaining('★ 1'), findsOneWidget);
    expect(find.text('Эстония'), findsOneWidget);
    expect(find.text('Германия'), findsOneWidget);

    // Filter to starred only -> Germany disappears, Estonia stays
    await tester.tap(find.text('Избранные (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Эстония'), findsOneWidget);
    expect(find.text('Германия'), findsNothing);

    // Unstar Estonia -> filter clears automatically, full list returns
    await tester.tap(find.bySemanticsLabel('Убрать из избранного'));
    await tester.pumpAndSettle();
    expect(eng.state.rules.pinned, isEmpty);
    expect(find.text('Эстония'), findsOneWidget);
    expect(find.text('Германия'), findsOneWidget);
    expect(find.textContaining('Избранные ('), findsNothing);

    // Star multi-server Germany group -> both German servers become starred AND filter stays on "Все"
    final addStars = find.bySemanticsLabel('В избранное');
    await tester.tap(addStars.at(1));
    await tester.pumpAndSettle();
    expect(
      eng.state.rules.pinned.toSet(),
      {'🇩🇪 Германия 1', '🇩🇪 Германия 2'},
    );
    expect(find.text('Избранные (2)'), findsOneWidget);
    expect(find.text('Эстония'), findsOneWidget);
    expect(find.text('Германия'), findsOneWidget);
  });

  test('Second-pass audit regressions: AI fallback, UUID/REALITY, flows tail, FCM off googleProxy, backup key strip', () {
    // 1. Rules.apply aiWifiFallback activates even when wifi contains only AI-blocked servers
    final base = ConfigBuilder.buildForNetworks(
      wifi: Links.parseSubscription(
        'vless://11111111-1111-1111-1111-111111111111@hk.example.com:443?security=none#🇭🇰 Гонконг\n'
        'vless://11111111-1111-1111-1111-111111111111@nl.example.com:443?security=none#🇳🇱 Нидерланды',
      ),
      mobile: Links.parseSubscription(
        'vless://11111111-1111-1111-1111-111111111111@fi.example.com:443?security=none#LTE Only - Finland',
      ),
    );
    final withAi = Rules.apply(
      base,
      const RuleOptions(aiGroup: true),
      wifi: ['🇭🇰 Гонконг'],
      mobile: ['LTE Only - Finland'],
      aiWifiFallback: ['🇭🇰 Гонконг', '🇳🇱 Нидерланды'],
      aiMobileFallback: ['LTE Only - Finland'],
    );
    final aiAutoWifi = (withAi['outbounds']! as List).cast<Map>().firstWhere(
      (o) => o['tag'] == 'ai-auto-wifi',
    );
    expect(aiAutoWifi['outbounds'], ['🇳🇱 Нидерланды']);

    // 2. Strict _cleanUuid in _mend preserves XEP-3 password strings and JsonConfig falls back to password for REALITY
    const rKey = 'CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC';
    final jsonParsed = Links.parseSubscription('''
    {
      "outbounds": [{
        "protocol": "vless",
        "tag": "XrayNode",
        "settings": {"vnext": [{"address": "x.example.com", "port": 443, "users": [{"id": "11111111-1111-1111-1111-111111111111:abcd"}]}]},
        "streamSettings": {"network": "tcp", "security": "reality", "realitySettings": {"serverName": "example.com", "password": "$rKey", "shortId": "01"}}
      }]
    }
    ''');
    expect(jsonParsed.single['uuid'], '11111111-1111-1111-1111-111111111111');
    expect(((jsonParsed.single['tls']! as Map)['reality']! as Map)['public_key'], rKey);
    final xep3 = Links.parseSubscription(
      'vless://myuser%3Acafe@x.example.com:443?security=none#XEP3',
    );
    expect(xep3.single['uuid'], 'myuser:cafe');

    // 3. Conn.parse preserves long `=> route(site-app-...)` tail; direct AI override != AI group; QUIC reject != Adblock
    final longAppRule =
        'package_name=com.google.android.apps.labs.language.tailwind network_type=[wifi ethernet other] => route(site-app-com.google.android.apps.labs.language.tailwind-wifi)';
    final parsedConn = Conn.parse({
      'connections': [
        {
          'id': 'c2',
          'chains': ['DE'],
          'rule': longAppRule,
          'upload': 1,
          'download': 2,
          'metadata': {'processPath': 'com.foo', 'host': 'a.com'},
        },
      ],
    });
    expect(parsedConn.single.rule.length, lessThanOrEqualTo(160));
    expect(
      formatRouteRule(parsedConn.single.rule, direct: false, server: 'DE'),
      'Свой сервер прил.',
    );
    expect(
      formatRouteRule('domain_suffix=[claude.ai] => route(direct)', direct: true, server: 'direct'),
      'Прямой сайт',
    );
    expect(
      formatRouteRule('protocol=quic => reject', direct: false, server: 'block'),
      'Блокировка QUIC',
    );

    // 4. Routing.apply places fcmCidrRule after socialProxy and before chinaProxy/foreignProxy even when googleProxy is off
    final routed = Routing.apply(base, off: const {'googleProxy'});
    final rList = ((routed['route']! as Map)['rules']! as List).cast<Map>();
    final fcmCidrIdx = rList.indexWhere(
      (r) => r['outbound'] == ConfigBuilder.directTag && r['ip_cidr'] == Routing.fcmGoogleCidrs,
    );
    final socialIdx = rList.indexWhere(
      (r) => r['outbound'] == ConfigBuilder.selectTag && (r['domain_suffix'] as List?)?.contains('instagram.com') == true,
    );
    final chinaIdx = rList.indexWhere(
      (r) => r['outbound'] == ConfigBuilder.selectTag && (r['package_name'] as List?)?.contains('com.alibaba.aliexpresshd') == true,
    );
    expect(fcmCidrIdx, isNonNegative);
    expect(socialIdx, isNonNegative);
    expect(chinaIdx, isNonNegative);
    expect(fcmCidrIdx, greaterThan(socialIdx));
    expect(fcmCidrIdx, lessThan(chinaIdx));
    // 5. EngineBackup.exportBackupJson strips automationKey secret
    final eng = _StubEngine(
      const EngineState(
        rules: RuleSettings(automation: true, automationKey: 'deadbeef'),
      ),
    );
    final container = ProviderContainer(
      overrides: [engineProvider.overrideWith(() => eng)],
    );
    addTearDown(container.dispose);
    container.read(engineProvider);
    expect(container.read(engineProvider.notifier).exportBackupJson().contains('deadbeef'), isFalse);
  });
}

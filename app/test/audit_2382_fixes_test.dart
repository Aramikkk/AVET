import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:avet/config/rules.dart';
import 'package:avet/platform/windows_config.dart';
import 'package:avet/routing/routing.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/subscription/clash.dart';
import 'package:avet/subscription/links.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _BackupTestEngine extends Engine {
  _BackupTestEngine(this._initial);
  final EngineState _initial;

  @override
  EngineState build() => _initial;

  @override
  void setRules(RuleSettings next) {
    state = state.copyWith(rules: next);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Routing.apply respects groupsOff including blockQuic and keeps testHost on restDirect', () {
    final servers = Links.parseSubscription('vless://u@de.example.com:443#🇩🇪 Germany');
    final base = ConfigBuilder.buildForNetworks(
      wifi: servers,
      mobile: servers,
      controlSecret: 'sec',
    );
    final routed = Routing.apply(
      base,
      list: true,
      blockedOnly: false,
      testHost: 'cp.cloudflare.com',
      off: const {'blockQuic', 'socialProxy'},
      restDirect: true,
    );
    final route = routed['route']! as Map;
    final rules = (route['rules']! as List).cast<Map>();

    expect(route['final'], 'direct');
    // blockQuic was turned off -> no UDP 443 reject rule
    expect(
      rules.any((r) => r['action'] == 'reject' && '${r['port']}'.contains('443')),
      isFalse,
    );
    // testHost stays routed through select even when restDirect is true
    expect(
      rules.any(
        (r) =>
            r['outbound'] == 'select' &&
            (r['domain_suffix'] as List?)?.contains('cp.cloudflare.com') == true,
      ),
      isTrue,
    );
  });

  test('windowsConfig preserves mobile-tagged bridge/chain detours used by kept outbounds', () {
    final servers = [
      {
        'type': 'vless',
        'tag': '🇩🇪 Германия',
        'server': 'exit.example.com',
        'server_port': 443,
        'uuid': '00000000-0000-0000-0000-000000000001',
        ConfigBuilder.hopKey: {
          'type': 'vless',
          'tag': '🇷🇺 LTE Only Мост',
          'server': 'bridge.example.com',
          'server_port': 443,
          'uuid': '00000000-0000-0000-0000-000000000002',
        },
      },
    ];
    final built = ConfigBuilder.buildForNetworks(
      wifi: servers,
      mobile: servers,
      controlSecret: 'sec',
    );
    final adapted = jsonDecode(windowsConfig(jsonEncode(built))) as Map;
    final outTags = {
      for (final o in (adapted['outbounds'] as List).cast<Map>()) '${o['tag']}',
    };
    expect(outTags, contains('🇩🇪 Германия'));
    expect(outTags, contains('${ConfigBuilder.hiddenMark}🇩🇪 Германия · мост'));
  });

  test('EngineBackup safely rejects malformed field types and protects unauthenticated LAN sharing', () async {
    // Malformed field types (strategy is Map instead of int) must return null instead of throwing TypeError
    expect(
      EngineBackup.parseBackupJson('{"avet_backup":2,"rules":{"strategy":{"bad":1}}}'),
      isNull,
    );
    expect(
      EngineBackup.parseBackupJson('{"strategy":"not-an-int"}'),
      isNull,
    );

    final container = ProviderContainer(
      overrides: [
        engineProvider.overrideWith(
          () => _BackupTestEngine(const EngineState(ready: true)),
        ),
      ],
    );
    addTearDown(container.dispose);
    final engine = container.read(engineProvider.notifier);

    // Restoring a backup with sharing:true onto a device with empty sharePass disables sharing
    final raw = jsonEncode({
      'avet_backup': 2,
      'rules': {'sharing': true, 'sharePort': 12345},
    });
    await engine.importBackup(raw, importSubs: false);
    final after = container.read(engineProvider).rules;
    expect(after.sharePort, 12345);
    expect(after.sharing, isFalse);

    // When the device already has a local sharePass, restoring preserves it and keeps sharing on
    final container2 = ProviderContainer(
      overrides: [
        engineProvider.overrideWith(
          () => _BackupTestEngine(
            const EngineState(
              ready: true,
              rules: RuleSettings(sharePass: 'local-secret'),
            ),
          ),
        ),
      ],
    );
    addTearDown(container2.dispose);
    await container2
        .read(engineProvider.notifier)
        .importBackup(raw, importSubs: false);
    final after2 = container2.read(engineProvider).rules;
    expect(after2.sharing, isTrue);
    expect(after2.sharePass, 'local-secret');
  });

  test('Clash.parse handles malformed YAML gracefully and Hysteria2 accepts allowInsecure', () {
    expect(Clash.parse('proxies: [unclosed: {bad: yaml: :'), isEmpty);

    final hy2 = Links.parseSubscription(
      'hy2://secret@hy.example.com:443?allowInsecure=1&sni=hy.example.com#Hy2',
    );
    expect(hy2, hasLength(1));
    expect((hy2.first['tls'] as Map)['insecure'], isTrue);
  });

  test('Rules.cidrOf accepts bare IPv4 (.1), IPv6, and CIDR ranges for UserSites', () {
    expect(Rules.cidrOf('1.1.1.1'), '1.1.1.1/32');
    expect(Rules.cidrOf('192.168.31.1'), '192.168.31.1/32');
    expect(Rules.cidrOf('10.20.0.0/16'), '10.20.0.0/16');
    expect(Rules.cidrOf('2001:db8::1'), '2001:db8::1/128');

    final singboxPath =
        Platform.environment['SINGBOX'] ?? r'C:\dev\avet\core\bin\sing-box-patched.exe';
    final bin = File(singboxPath);
    if (bin.existsSync()) {
      final servers = Links.parseSubscription('vless://u@de.example.com:443#🇩🇪 Germany');
      final built = Rules.apply(
        ConfigBuilder.buildForNetworks(wifi: servers, mobile: servers, controlSecret: 's'),
        const RuleOptions(
          userSites: [
            (domain: '1.1.1.1', vpn: true),
            (domain: '10.20.0.0/16', vpn: false),
            (domain: '2001:db8::/32', vpn: true),
          ],
          aiGroup: true,
          siteGroups: true,
        ),
        wifi: const ['🇩🇪 Germany'],
        mobile: const ['🇩🇪 Germany'],
      );
      final dir = Directory.systemTemp.createTempSync('avet_audit_2382_');
      try {
        final cfgFile = File('${dir.path}/cfg.json')
          ..writeAsStringSync(jsonEncode(built));
        final res = Process.runSync(bin.path, ['check', '-c', cfgFile.path, '-D', dir.path]);
        expect(res.exitCode, 0, reason: '${res.stderr}');
      } finally {
        dir.deleteSync(recursive: true);
      }
    }
  });
}

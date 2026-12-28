import 'package:avet/config/rules.dart';
import 'package:avet/data/dns_servers.dart';
import 'package:avet/state/engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'the AI group takes the countries in the order chosen, the others after them',
    () {
      final servers = [
        '🇩🇪 Германия 1',
        '🇸🇪 Швеция 1',
        '🇫🇮 Финляндия 1',
        '🇸🇪 Швеция 2',
      ];
      expect(Rules.countryCode(servers[1]), 'SE');
      expect(Rules.ordered(servers, ['FI', 'SE']), [
        '🇫🇮 Финляндия 1',
        '🇸🇪 Швеция 1',
        '🇸🇪 Швеция 2',
        '🇩🇪 Германия 1',
      ]);
      expect(Rules.ordered(servers, const []), servers);
    },
  );

  test('default AI countries are empty (auto by ping)', () {
    const r = RuleSettings();
    expect(r.aiWifi, isEmpty);
    expect(r.aiLte, isEmpty);
  });

  test(
    'AI failover candidates skip auto/bad/cooled-down servers, prefer alive ones, and keep order',
    () {
      final now = DateTime(2026, 12, 28, 17, 30);
      final all = [
        'ai-auto-mobile',
        '🇫🇮 FI',
        '🇩🇪 DE',
        '🇸🇪 SE',
        '🇳🇱 NL',
        '🇬🇧 GB',
        '🇫🇷 FR',
        '🇵🇱 PL',
      ];
      final failed = {
        '🇩🇪 DE': now.subtract(const Duration(minutes: 5)), // active cooldown
        '🇳🇱 NL': now.subtract(const Duration(minutes: 25)), // expired cooldown
      };
      final delays = <String, int?>{
        '🇫🇮 FI': 120,
        '🇩🇪 DE': 100,
        '🇸🇪 SE': 115,
        '🇳🇱 NL': null,
        '🇬🇧 GB': 140,
        '🇫🇷 FR': 130,
        '🇵🇱 PL': null,
      };
      expect(
        Engine.pickAiFailoverCandidates(
          all: all,
          autoTag: 'ai-auto-mobile',
          bad: '🇫🇮 FI',
          failed: failed,
          delays: delays,
          now: now,
          limit: 4,
        ),
        ['🇸🇪 SE', '🇬🇧 GB', '🇫🇷 FR', '🇳🇱 NL'],
      );
      expect(
        Engine.pickAiFailoverCandidates(
          all: all,
          autoTag: 'ai-auto-mobile',
          bad: '🇫🇮 FI',
          failed: failed,
          delays: delays,
          now: now,
          limit: 2,
        ),
        ['🇸🇪 SE', '🇬🇧 GB'],
      );
    },
  );

  test(
    'the ping that counts as slow is the network\'s own: 400 on Wi-Fi, 500 on mobile data',
    () {
      const r = RuleSettings();
      expect(r.slowMs, 400);
      expect(r.slowMsLte, 500);
      expect(EngineState(rules: r).slowAt, 400);
      expect(EngineState(rules: r, network: 'mobile').slowAt, 500);
    },
  );

  test(
    'only Google and Cloudflare with their spare ones; a choice of the old list is read right',
    () {
      expect(dnsServers.map((d) => d.ip), [
        '8.8.8.8',
        '1.1.1.1',
        '8.8.4.4',
        '1.0.0.1',
      ]);
      expect(dnsFromOldList(1), 1);
      expect(dnsFromOldList(2), 0);
      expect(dnsFromOldList(6), 3);
      expect(dnsFromOldList(7), dnsServers.length);
    },
  );
}

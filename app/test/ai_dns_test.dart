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

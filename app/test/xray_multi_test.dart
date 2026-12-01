import 'dart:convert';

import 'package:avet/config/config_builder.dart';
import 'package:avet/subscription/links.dart';
import 'package:flutter_test/flutter_test.dart';

// An Xray config of a provider that keeps several outbounds in one: the server, a fallback reached through a bridge, the
// bridge itself and a server for one service. It is ONE server (and its fallback), not four.
Map<String, Object?> _vless(String tag, String host, {String? dialer}) => {
  'tag': tag,
  'protocol': 'vless',
  'settings': {
    'vnext': [
      {
        'address': host,
        'port': 443,
        'users': [
          {'id': '11111111-1111-1111-1111-111111111111', 'encryption': 'none'},
        ],
      },
    ],
  },
  'streamSettings': {
    'network': 'tcp',
    'security': 'tls',
    'tlsSettings': {'serverName': host},
    if (dialer != null) 'sockopt': {'dialerProxy': dialer},
  },
};

void main() {
  test(
    'one config with a server, a fallback through a bridge and spare outbounds is one server and its fallback',
    () {
      final body = jsonEncode([
        {
          'remarks': 'DE',
          'outbounds': [
            _vless('proxy', 'de.example.com'),
            _vless('fallback', 'de.example.com', dialer: 'bridge'),
            _vless('bridge', 'bridge.example.com'),
            _vless('yt', 'yt.example.com'),
            {'tag': 'direct', 'protocol': 'freedom'},
          ],
          'routing': {
            'balancers': [
              {
                'tag': 'b',
                'selector': ['proxy'],
                'fallbackTag': 'fallback',
              },
            ],
          },
        },
      ]);
      final servers = Links.parseSubscription(body);
      expect(servers.map((s) => s['tag']), ['DE', 'DE · через мост']);
      expect(servers[0]['server'], 'de.example.com');
      // the fallback carries its bridge; the config gets it as an outbound of its own, hidden, with the detour to it
      final out = ConfigBuilder.expandHops(servers);
      expect(out.length, 3);
      final hop = out.firstWhere((o) => ConfigBuilder.isHidden('${o['tag']}'));
      expect(hop['server'], 'bridge.example.com');
      final chained = out.firstWhere((o) => o['tag'] == 'DE · через мост');
      expect(chained['detour'], hop['tag']);
      expect(chained.containsKey(ConfigBuilder.hopKey), isFalse);
      // (the servers of the state are left as they were: the config can be built again)
      expect(servers[1].containsKey(ConfigBuilder.hopKey), isTrue);
    },
  );
}

import 'package:avet/subscription/links.dart';
import 'package:flutter_test/flutter_test.dart';

// One server the core cannot take (an unknown fingerprint, a packet encoding of "none", a Vision flow with a suffix, a
// Reality key that is no key) used to make the whole config fail: the connection never began. They are mended or left out.
const _key = 'dJqaQLaZ0DkYVx2mH8bC5nPq3uXrTsEwYgFhJkLmNoP';

void main() {
  test('servers the core would refuse are mended or left out', () {
    final servers = Links.parseSubscription(
      [
        'vless://11111111-1111-1111-1111-111111111111@a.example.com:443?security=reality&pbk=$_key&sid=ab&fp=unsafe&sni=x.com&type=tcp#unsafe',
        'vless://11111111-1111-1111-1111-111111111111@b.example.com:443?security=tls&fp=android&packetEncoding=none&type=tcp#none',
        'vless://11111111-1111-1111-1111-111111111111@c.example.com:443?security=reality&pbk=$_key&sid=ab&fp=chrome&flow=xtls-rprx-vision-udp443&sni=x.com&type=tcp#flow',
        'vless://11111111-1111-1111-1111-111111111111@d.example.com:443?security=reality&pbk=short&sid=ab&fp=chrome&sni=x.com&type=tcp#badkey',
      ].join('\n'),
    );
    final byTag = {for (final s in servers) s['tag']: s};
    expect(byTag.containsKey('badkey'), isFalse);
    expect(
      ((byTag['unsafe']!['tls'] as Map)['utls'] as Map)['fingerprint'],
      'chrome',
    );
    expect(byTag['none']!.containsKey('packet_encoding'), isFalse);
    expect(byTag['flow']!['flow'], 'xtls-rprx-vision');
  });
}

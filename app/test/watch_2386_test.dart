import 'dart:io';

import 'package:avet/config/rule_lists.dart';
import 'package:avet/subscription/clash.dart';
import 'package:avet/subscription/links.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('RuleLists.isValidSrs checks SRS magic, versions 1..5, and zlib header', () {
    expect(RuleLists.isValidSrs([0x53, 0x52, 0x53, 1, 0x78, 0x9c]), isTrue);
    expect(RuleLists.isValidSrs([0x53, 0x52, 0x53, 3, 0x78, 0x9c]), isTrue);
    expect(RuleLists.isValidSrs([0x53, 0x52, 0x53, 4, 0x78, 0x9c]), isTrue);
    expect(RuleLists.isValidSrs([0x53, 0x52, 0x53, 5, 0x78, 0x9c]), isTrue);
    expect(RuleLists.isValidSrs([]), isFalse);
    expect(RuleLists.isValidSrs([0x53, 0x52, 0x53, 3]), isFalse);
    expect(RuleLists.isValidSrs([0x53, 0x52, 0x53, 0, 0x78, 0x9c]), isFalse);
    expect(RuleLists.isValidSrs([0x53, 0x52, 0x53, 6, 0x78, 0x9c]), isFalse);
    expect(RuleLists.isValidSrs([0x53, 0x52, 0x53, 5, 0x00, 0x00]), isFalse);
    expect(RuleLists.isValidSrs([0x53, 0x52, 0x53, 5, 0x78, 0x9d]), isFalse);
    expect(RuleLists.isValidSrs('<html>error</html>'.codeUnits), isFalse);
  });

  test('RuleLists.ensure preserves valid local .srs against HTTP 200 HTML and replaces corrupt file', () async {
    final validSrs = <int>[0x53, 0x52, 0x53, 3, 0x78, 0x9c, 0x03, 0x00];
    final html = '<html>captive portal</html>'.codeUnits;
    var serveHtml = true;

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) {
      req.response
        ..statusCode = 200
        ..add(serveHtml ? html : validSrs);
      req.response.close();
    });

    final temp = await Directory.systemTemp.createTemp('avet_srs_test_');
    addTearDown(() => temp.delete(recursive: true));
    final url = 'http://127.0.0.1:${server.port}/rules.srs';
    final file = File('${temp.path}/rule-sets/ads.srs')
      ..createSync(recursive: true)
      ..writeAsBytesSync(validSrs);
    // Make stale so ensure attempts to re-fetch.
    file.setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 30)));

    final kept = await RuleLists.ensure(temp.path, {'ads': url});
    expect(kept['ads'], file.path);
    expect(file.readAsBytesSync(), validSrs);

    // Corrupt local copy -> must be treated as invalid and replaced once valid bytes arrive.
    file.writeAsBytesSync(html);
    serveHtml = false;
    final fixed = await RuleLists.ensure(temp.path, {'ads': url});
    expect(fixed['ads'], file.path);
    expect(file.readAsBytesSync(), validSrs);
  });

  test('Links.parse and Clash.parse normalize uTLS fingerprint case', () {
    final s1 = Links.parse(
      'vless://00000000-0000-0000-0000-000000000001@example.com:443?security=tls&sni=example.com&fp=Chrome#Test1',
    );
    expect((s1?['tls'] as Map)['utls']['fingerprint'], 'chrome');

    final s2 = Links.parse(
      'vless://00000000-0000-0000-0000-000000000001@example.com:443?security=tls&sni=example.com&fp=FireFox#Test2',
    );
    expect((s2?['tls'] as Map)['utls']['fingerprint'], 'firefox');

    final s3 = Links.parseSubscription([
      'vless://00000000-0000-0000-0000-000000000001@example.com:443?security=tls&sni=example.com&fp=WeirdFP#Test3',
    ].join('\n'));
    expect(s3, hasLength(1));
    expect((s3.first['tls'] as Map)['utls']['fingerprint'], 'chrome');

    final clash = Clash.parse('''
proxies:
  - name: ClashNode
    type: vless
    server: example.com
    port: 443
    uuid: 00000000-0000-0000-0000-000000000001
    tls: true
    servername: example.com
    client-fingerprint: Chrome
''');
    expect(clash, hasLength(1));
    expect((clash.first['tls'] as Map)['utls']['fingerprint'], 'chrome');
  });

  test('Windows IPEnableRouter regex matches any non-zero DWORD', () {
    final re = RegExp(
      r'IPEnableRouter\s+REG_DWORD\s+0x0*[1-9a-f][0-9a-f]*\b',
      caseSensitive: false,
    );
    expect(re.hasMatch('    IPEnableRouter    REG_DWORD    0x1'), isTrue);
    expect(re.hasMatch('    IPEnableRouter    REG_DWORD    0x2'), isTrue);
    expect(re.hasMatch('    IPEnableRouter    REG_DWORD    0x0000000A'), isTrue);
    expect(re.hasMatch('    IPEnableRouter    REG_DWORD    0x0'), isFalse);
    expect(re.hasMatch('    IPEnableRouter    REG_DWORD    0x00000000'), isFalse);
  });
}

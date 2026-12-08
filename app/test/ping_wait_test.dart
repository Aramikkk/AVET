import 'dart:io';

import 'package:avet/core/control.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a group is tested with the wait asked for, five seconds as usual',
    () async {
      final asked = <String>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        asked.add('${r.uri.path} ${r.uri.queryParameters['timeout']}');
        r.response.write('{}');
        await r.response.close();
      });
      addTearDown(() => server.close(force: true));
      final control = Control('s', port: server.port);
      await control.testAll(auto: 'auto-wifi');
      await control.testAll(
        auto: 'auto-mobile',
        wait: const Duration(seconds: 90),
      );
      expect(asked, [
        '/group/auto-wifi/delay 5000',
        '/group/auto-mobile/delay 90000',
      ]);
    },
  );
}

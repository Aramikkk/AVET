import 'dart:convert';
import 'dart:io';

import 'package:avet/config/networks.dart';
import 'package:avet/data/server_name.dart';

void main(List<String> args) {
  final servers = (jsonDecode(File(args[0]).readAsStringSync()) as List)
      .map((e) => (e as Map).cast<String, Object?>())
      .toList();
  T(String n, void Function() f) {
    final w = Stopwatch()..start();
    f();
    stdout.writeln('$n: ${w.elapsedMilliseconds} ms');
  }
  T('serversFor wifi', () => Networks.serversFor(servers, NetworkKind.wifi));
  T('mobileWithSpares', () => Networks.mobileWithSpares(servers, spare: (_) => true));
  T('isMobileOnly each', () { for (final s in servers) { Networks.isMobileOnly('${s['tag']}'); } });
  T('ServerName.of each', () { for (final s in servers) { ServerName.of('${s['tag']}'); } });
}

import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/config/rules.dart';

void main(List<String> args) {
  final servers = (jsonDecode(File(args[0]).readAsStringSync()) as List)
      .map((e) => (e as Map).cast<String, Object?>())
      .toList();
  final w = Stopwatch()..start();
  void lap(String n) { stdout.writeln('$n: ${w.elapsedMilliseconds} ms'); w.reset(); }
  final tags = [for (final s in servers) s['tag']! as String];
  final base = ConfigBuilder.buildForNetworks(wifi: servers, mobile: servers, priority: tags.take(100).toList(), priorityWifi: 100, priorityMobile: 150);
  lap('buildForNetworks');
  final c = Rules.apply(base, const RuleOptions(siteGroups: true, siteGroupsLte: true, aiGroup: true, customApps: []), wifi: tags, mobile: tags, priority: tags.take(100).toList(), priorityWifi: 100, priorityMobile: 150);
  lap('Rules.apply');
  ConfigBuilder.addTcpPing(c);
  lap('addTcpPing');
  ConfigBuilder.localDnsForDirect(c);
  lap('localDns');
  final text = jsonEncode(c);
  lap('jsonEncode ${text.length ~/ 1024} KB');
  final outer = jsonEncode({'config': text, 'secret': 'x', 'memoryMb': 450});
  lap('jsonEncode outer ${outer.length ~/ 1024} KB');
}

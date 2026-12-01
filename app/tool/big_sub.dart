// A big public subscription as the app would build its config from it: how many servers, how big the config is, and
// (with a sing-box binary given) whether the core takes it. dart run tool/big_sub.dart <url> [sing-box.exe]
import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/config/rules.dart';
import 'package:avet/subscription/fetch.dart';
import 'package:avet/subscription/links.dart';

Future<void> main(List<String> args) async {
  final got = await SubscriptionFetch.fetch(args[0], deviceId: 'avet-pc-check');
  final servers = Links.parseSubscription(got.body)
      .where((s) => !SubscriptionFetch.isDecoyServer(s))
      .toList();
  if (args.length > 2) File(args[2]).writeAsStringSync(jsonEncode(servers));
  final wifi = [for (final s in servers) if (!Networks.isMobileOnly('${s['tag']}')) s];
  final mobile = servers;
  stdout.writeln('servers: ${servers.length} (wifi ${wifi.length}, mobile ${mobile.length})');
  final config = Rules.apply(
    ConfigBuilder.buildForNetworks(
      wifi: wifi.isEmpty ? servers : wifi,
      mobile: mobile,
    ),
    const RuleOptions(siteGroups: true, siteGroupsLte: true, aiGroup: true),
    wifi: [for (final s in (wifi.isEmpty ? servers : wifi)) s['tag']! as String],
    mobile: [for (final s in mobile) s['tag']! as String],
  );
  final text = jsonEncode(config);
  stdout.writeln('config: ${(text.length / 1024).round()} KB');
  if (args.length > 1) {
    final f = File('${Directory.systemTemp.path}/avet-big.json')..writeAsStringSync(text);
    final watch = Stopwatch()..start();
    final r = await Process.run(args[1], ['check', '-c', f.path]);
    stdout.writeln('sing-box check: exit ${r.exitCode} in ${watch.elapsedMilliseconds} ms ${r.stderr}');
  }
}

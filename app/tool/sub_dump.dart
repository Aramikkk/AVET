// Fetches a subscription the way the app does and writes its servers as the app's config gets them (sing-box outbounds,
// a fallback's bridge beside it), for testing them on a computer: dart run tool/sub_dump.dart <url> <deviceId> <out.json>
import 'dart:convert';
import 'dart:io';

import 'package:avet/config/config_builder.dart';
import 'package:avet/subscription/fetch.dart';
import 'package:avet/subscription/links.dart';

Future<void> main(List<String> args) async {
  final got = await SubscriptionFetch.fetch(args[0], deviceId: args[1]);
  final servers = Links.parseSubscription(
    got.body,
  ).where((s) => !SubscriptionFetch.isDecoyServer(s)).toList();
  File('${args[2]}.body').writeAsStringSync(got.body);
  File(args[2]).writeAsStringSync(
    const JsonEncoder.withIndent(' ').convert({
      'agent': got.agent,
      'title': got.title,
      'servers': ConfigBuilder.expandHops(servers),
    }),
  );
  stdout.writeln('${servers.length} servers, agent ${got.agent}');
}

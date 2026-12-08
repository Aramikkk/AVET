import 'dart:convert';

import 'package:avet/state/engine.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/settings/dns.dart';
import 'package:avet/ui/settings/general.dart';
import 'package:avet/ui/settings/parts.dart';
import 'package:avet/ui/settings/ping.dart';
import 'package:avet/ui/settings/routing.dart';
import 'package:avet/ui/settings/servers.dart';
import 'package:avet/ui/settings/subscription.dart';
import 'package:avet/ui/settings/thanks.dart';
import 'package:avet/ui/settings/updates.dart';
import 'package:flutter/material.dart';

/// What the running tunnel was made from, of the things the settings change: another value on the way back from them
/// means the tunnel is made anew.
String tunnelMark(EngineState s) {
  final r = s.rules;
  return jsonEncode([
    r.europeOnly,
    r.cisOnly,
    r.pingEvery,
    r.pingTimeout,
    r.pingTimeoutLte,
    r.dns,
    r.dnsCustom,
    r.directDns,
    r.routingList,
    r.blockedOnly,
    r.restDirect,
    r.global,
    r.groupsOff,
    r.userSites,
    r.adLevel,
    r.phishing,
    r.appMode,
    r.apps,
    for (final x in s.subs) [x.url, x.enabled, x.off, x.offLte, x.offSpare],
  ]);
}

/// The settings: six sections, then updates and thanks.
class Settings extends StatelessWidget {
  const Settings({super.key});

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String title, Widget page) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => page)),
    );
    return SettingsPage(
      title: 'Настройки',
      children: [
        GlassCard(
          children: [
            row(Icons.link_rounded, 'Подписка', const SubscriptionPage()),
            row(Icons.public_rounded, 'Серверы', const ServersPage()),
            row(Icons.call_split_rounded, 'Маршрутизация', const RoutingPage()),
            row(Icons.speed_rounded, 'Пинг', const PingPage()),
            row(Icons.dns_rounded, 'DNS', const DnsPage()),
            row(Icons.tune_rounded, 'Общие', const GeneralPage()),
          ],
        ),
        const SizedBox(height: 12),
        GlassCard(
          children: [
            row(Icons.system_update_rounded, 'Обновления', const UpdatesPage()),
            row(
              Icons.favorite_rounded,
              'Поблагодарить разработчика',
              const ThanksPage(),
            ),
          ],
        ),
      ],
    );
  }
}

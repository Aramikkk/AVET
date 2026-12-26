import 'package:avet/data/dns_servers.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/settings/parts.dart';
import 'package:avet/ui/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The DNS of what goes through the VPN and of what goes direct: from a short list, or an address of one's own.
class DnsPage extends ConsumerStatefulWidget {
  const DnsPage({super.key});

  @override
  ConsumerState<DnsPage> createState() => _DnsPageState();
}

class _DnsPageState extends ConsumerState<DnsPage> {
  static const _direct = [
    (name: 'DNS телефона', ip: ''),
    (name: 'Яндекс', ip: '77.88.8.8'),
    (name: 'Google', ip: '8.8.8.8'),
    (name: 'Cloudflare', ip: '1.1.1.1'),
  ];

  /// "own" chosen for the direct DNS with no address typed yet
  bool _ownDirect = false;

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final own = r.dns == dnsServers.length;
    final ownDirect = _ownDirect || !_direct.any((d) => d.ip == r.directDns);
    return SettingsPage(
      title: 'DNS',
      children: [
        const Caption('Через VPN'),
        GlassCard(
          children: [
            for (final (i, d) in dnsServers.indexed)
              Pick(
                title: d.name,
                note: d.ip,
                chosen: r.dns == i,
                onTap: () => engine.setRules(r.copyWith(dns: i)),
              ),
            Pick(
              title: 'Свой',
              chosen: own,
              onTap: () => engine.setRules(r.copyWith(dns: dnsServers.length)),
            ),
            if (own)
              Address(
                value: r.dnsCustom,
                hint: 'Например 1.1.1.1',
                onDone: (v) {
                  final clean = v.trim();
                  if (clean.isEmpty || Engine.isValidDnsIp(clean)) {
                    engine.setRules(r.copyWith(dnsCustom: clean));
                  }
                },
              ),
          ],
        ),
        const Caption('Напрямую, мимо VPN'),
        GlassCard(
          children: [
            for (final d in _direct)
              Pick(
                title: d.name,
                note: d.ip.isEmpty ? null : d.ip,
                chosen: !ownDirect && r.directDns == d.ip,
                onTap: () {
                  setState(() => _ownDirect = false);
                  engine.setRules(r.copyWith(directDns: d.ip));
                },
              ),
            Pick(
              title: 'Свой адрес',
              chosen: ownDirect,
              onTap: () => setState(() => _ownDirect = true),
            ),
            if (ownDirect)
              Address(
                value: r.directDns,
                hint: 'Например 77.88.8.8',
                onDone: (v) {
                  final clean = v.trim();
                  if (clean.isEmpty || Engine.isValidDnsIp(clean)) {
                    engine.setRules(r.copyWith(directDns: clean));
                  }
                },
              ),
          ],
        ),
      ],
    );
  }
}

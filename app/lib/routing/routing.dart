import 'package:avet/config/config_builder.dart';
import 'package:avet/routing/data/app_groups.dart';
import 'package:avet/routing/data/rule_groups.dart';
import 'package:avet/routing/data/ru_services.dart';

/// Where a group's traffic goes.
enum Way { direct, proxy, block }

/// A routing group: sites, phone apps and computer programs that go one way.
class RouteGroup {
  const RouteGroup(
    this.key,
    this.way, {
    this.domains = const [],
    this.keywords = const [],
    this.cidrs = const [],
    this.packages = const [],
    this.packagePatterns = const [],
    this.processes = const [],
    this.quic = false,
  });

  final String key;
  final Way way;
  final List<String> domains;
  final List<String> keywords;
  final List<String> cidrs;
  final List<String> packages;
  final List<String> packagePatterns;
  final List<String> processes;

  /// The group is QUIC itself (HTTP/3), whatever the site.
  final bool quic;
}

/// Google Firebase Cloud Messaging (FCM) push endpoints: kept direct on Wi-Fi so the VPN server's
/// connIdle timeout (typically 2–5 min) does not drop the 15–28 min idle push socket. On cellular/LTE
/// they remain routed through the VPN so mobile whitelist (БС) networks keep working.
const fcmDomains = [
  'mtalk.google.com',
  'mtalk4.google.com',
  'mtalk-staging.google.com',
  'mtalk-dev.google.com',
  'alt1-mtalk.google.com',
  'alt2-mtalk.google.com',
  'alt3-mtalk.google.com',
  'alt4-mtalk.google.com',
  'alt5-mtalk.google.com',
  'alt6-mtalk.google.com',
  'alt7-mtalk.google.com',
  'alt8-mtalk.google.com',
];

/// The routing list, in its order: the first group that matches decides. What is blocked in Russia first (no app
/// reaches it direct), then the Russian apps whole, then the groups that take the VPN for everyone else.
final routeGroups = <RouteGroup>[
  // QUIC crawls through a TCP tunnel and is often throttled in Russia: refused, apps fall back to TCP at once
  const RouteGroup('blockQuic', Way.block, quic: true),
  const RouteGroup(
    'chinaChatDirect',
    Way.direct,
    domains: chinaChatDomains,
    packages: chinaChatApps,
  ),
  RouteGroup(
    'socialProxy',
    Way.proxy,
    domains: socialDomains,
    cidrs: socialCidrs,
    packages: socialApps,
  ),
  RouteGroup(
    'adultProxy',
    Way.proxy,
    domains: adultDomains,
    keywords: adultKeywords,
  ),
  RouteGroup(
    'blockedProxy',
    Way.proxy,
    domains: otherBlockedDomains,
    packages: otherBlockedApps,
    processes: otherBlockedProcesses,
  ),
  const RouteGroup(
    'yandexDirect',
    Way.direct,
    domains: yandexDomains,
    packages: yandexApps,
  ),
  const RouteGroup(
    'marketsDirect',
    Way.direct,
    domains: marketDomains,
    packages: marketApps,
  ),
  const RouteGroup(
    'banksDirect',
    Way.direct,
    domains: bankDomains,
    packages: bankApps,
  ),
  const RouteGroup('ruAppsDirect', Way.direct, packages: ruAppPackages),
  RouteGroup('aiProxy', Way.proxy, domains: aiDomains, packages: aiApps),
  RouteGroup(
    'videoProxy',
    Way.proxy,
    domains: videoDomains,
    packages: videoApps,
  ),
  const RouteGroup(
    'storesProxy',
    Way.proxy,
    domains: storeDomains,
    packages: storeApps,
  ),
  RouteGroup(
    'googleProxy',
    Way.proxy,
    domains: googleDomains,
    packages: googleApps,
    packagePatterns: googleAppPatterns,
  ),
  RouteGroup(
    'chinaProxy',
    Way.proxy,
    domains: chinaDomains,
    packages: chinaApps,
  ),
  const RouteGroup('foreignProxy', Way.proxy, packages: foreignApps),
  const RouteGroup(
    'ruDomainsDirect',
    Way.direct,
    domains: ['ru', 'su', 'xn--p1ai', ...ruServiceDomains],
  ),
];

/// The routing list and the "only blocked sites through the VPN" mode, added to a config.
abstract final class Routing {
  /// A group's rules for sing-box. Its sites, apps and programs are separate rules (sing-box ANDs a rule's fields,
  /// and the group means any of them); all keep the group's place.
  static List<Map<String, Object?>> rulesOf(RouteGroup g) {
    final action = switch (g.way) {
      Way.block => {'action': 'reject', 'no_drop': true},
      Way.proxy => {'action': 'route', 'outbound': ConfigBuilder.selectTag},
      Way.direct => {'action': 'route', 'outbound': ConfigBuilder.directTag},
    };
    return [
      if (g.quic)
        {
          'protocol': ['quic'],
          ...action,
        },
      if (g.domains.isNotEmpty || g.cidrs.isNotEmpty || g.keywords.isNotEmpty)
        {
          if (g.domains.isNotEmpty) 'domain_suffix': g.domains,
          if (g.keywords.isNotEmpty) 'domain_keyword': g.keywords,
          if (g.cidrs.isNotEmpty) 'ip_cidr': g.cidrs,
          ...action,
        },
      if (g.packages.isNotEmpty) {'package_name': g.packages, ...action},
      if (g.packagePatterns.isNotEmpty)
        {'package_name_regex': g.packagePatterns, ...action},
      if (g.processes.isNotEmpty) {'process_name': g.processes, ...action},
    ];
  }

  /// Google ASN 15169 IPv4/IPv6 prefixes used by FCM/MTalk endpoints.
  static const fcmGoogleCidrs = <String>[
    '64.233.160.0/19',
    '66.102.0.0/20',
    '66.249.80.0/20',
    '72.14.192.0/18',
    '74.125.0.0/16',
    '108.177.8.0/21',
    '108.177.96.0/19',
    '142.250.0.0/15',
    '172.217.0.0/16',
    '172.253.0.0/16',
    '173.194.0.0/16',
    '209.85.128.0/17',
    '216.58.192.0/19',
    '216.239.32.0/19',
    '2001:4860:4000::/36',
    '2404:6800:4000::/36',
    '2607:f8b0:4000::/36',
    '2800:3f0:4000::/36',
    '2a00:1450:4000::/36',
    '2c0f:fb50:4000::/36',
  ];

  /// [config] with the routing list (when [list] is on) and, when [blockedOnly] is on, everything the list doesn't
  /// send through the VPN going direct, on Wi-Fi only: on mobile data everything goes through the VPN (the whitelist
  /// servers are the way out there). [testHost] always goes through the VPN, so the ping shows the VPN's latency.
  static Map<String, Object?> apply(
    Map<String, Object?> config, {
    bool list = true,
    bool blockedOnly = false,
    String testHost = 'www.gstatic.com',
    // groups switched off by the user (by key)
    Set<String> off = const {},
    // what the list does not name: through the VPN (the default) or direct
    bool restDirect = false,
  }) {
    if (!list && !blockedOnly) return config;
    final route = config['route']! as Map<String, Object?>;
    final rules = List<Object?>.of(route['rules']! as List);
    route['rules'] = rules;
    if (list || blockedOnly) {
      // QUIC refused early, right after sniffing, the DNS hijack and the ad blocking
      if (!off.contains(routeGroups.first.key)) {
        final quic = rulesOf(routeGroups.first);
        final afterAds = rules.indexWhere(
          (r) => (r as Map)['action'] == 'reject',
        );
        rules.insertAll(afterAds < 0 ? 2 : afterAds + 1, quic);
      }
      if (blockedOnly || (restDirect && list)) {
        rules.add({
          'domain_suffix': [testHost],
          'action': 'route',
          'outbound': ConfigBuilder.selectTag,
        });
      }
      // FCM push endpoints go direct on Wi-Fi/Ethernet so idle push sockets aren't dropped by the VPN server's
      // connIdle timeout; on cellular they stay on VPN for mobile whitelist compatibility.
      rules.addAll([
        {
          'network_type': ['wifi', 'ethernet', 'other'],
          'domain': fcmDomains,
          'action': 'route',
          'outbound': ConfigBuilder.directTag,
        },
        {
          'network_type': ['wifi', 'ethernet', 'other'],
          'package_name': ['com.google.android.gms'],
          'port': [5228, 5229, 5230],
          'action': 'route',
          'outbound': ConfigBuilder.directTag,
        },
      ]);
      final fcmCidrRule = <String, Object?>{
        'network_type': ['wifi', 'ethernet', 'other'],
        'network': 'tcp',
        'port': [5228, 5229, 5230],
        'ip_cidr': fcmGoogleCidrs,
        'action': 'route',
        'outbound': ConfigBuilder.directTag,
      };
      var fcmCidrAdded = false;
      for (final g in routeGroups.skip(1)) {
        // Place Google-CIDR TCP 5228-5230 right before googleProxy even if googleProxy itself is switched off,
        // so socialProxy (WhatsApp 5228), blockedProxy, aiProxy take precedence and foreignProxy/chinaProxy do not shadow it.
        if (!fcmCidrAdded && g.key == 'googleProxy') {
          rules.add(fcmCidrRule);
          fcmCidrAdded = true;
        }
        if (off.contains(g.key)) continue;
        rules.addAll(rulesOf(g));
      }
      if (!fcmCidrAdded) rules.add(fcmCidrRule);
      // Resolve FCM domains locally on Wi-Fi/Ethernet so push sockets survive a stalled VPN tunnel.
      final dns = config['dns'];
      if (dns is Map && dns['rules'] is List) {
        final dnsRules = List<Object?>.of(dns['rules'] as List);
        dnsRules.insert(0, {
          'network_type': ['wifi', 'ethernet', 'other'],
          'domain': fcmDomains,
          'server': 'local',
        });
        dns['rules'] = dnsRules;
      }
    }
    if (restDirect && list && !blockedOnly) {
      // everything the list leaves goes direct (only the listed VPN groups use it)
      route['final'] = ConfigBuilder.directTag;
    }
    if (blockedOnly) {
      rules.add({
        'network_type': ['wifi', 'ethernet', 'other'],
        'action': 'route',
        'outbound': ConfigBuilder.directTag,
      });
    }
    return config;
  }
}

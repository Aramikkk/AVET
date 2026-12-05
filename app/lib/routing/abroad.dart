/// The routing for a user outside Russia: everything goes direct, and what asks for a Russian address (the apps,
/// the banks, the shops, the Russian zones) goes through a server in Russia.
library;

import 'package:avet/config/config_builder.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/routing/routing.dart';

abstract final class Abroad {
  /// The user's switches and the routing list's groups each stands for.
  static const parts = <String, List<String>>{
    'apps': ['yandexDirect', 'ruAppsDirect'],
    'banks': ['banksDirect'],
    'markets': ['marketsDirect'],
    'domains': ['ruDomainsDirect'],
  };

  /// What a route rule may hold for its names and apps to be asked of the DNS through the VPN too.
  static const _named = {
    'domain',
    'domain_suffix',
    'domain_keyword',
    'package_name',
    'package_name_regex',
  };

  /// [config] (made without the routing list) with the Russian groups sent to [outbound] and everything else direct.
  /// [testHost] goes there too, so the ping shows the way to Russia.
  static void route(
    Map<String, Object?> config, {
    Set<String> off = const {},
    String outbound = ConfigBuilder.selectTag,
    String testHost = 'www.gstatic.com',
  }) {
    final route = config['route']! as Map<String, Object?>;
    final rules = List<Object?>.of(route['rules']! as List);
    route['rules'] = rules;
    rules.add({
      'domain_suffix': [testHost],
      'action': 'route',
      'outbound': outbound,
    });
    rules.addAll(_groups(off, outbound));
    route['final'] = ConfigBuilder.directTag;
  }

  /// The route rules sending the switched on parts to [outbound].
  static List<Map<String, Object?>> _groups(Set<String> off, String outbound) {
    final rules = <Map<String, Object?>>[];
    for (final part in parts.entries) {
      if (off.contains(part.key)) continue;
      for (final g in routeGroups) {
        if (!part.value.contains(g.key)) continue;
        for (final r in Routing.rulesOf(
          RouteGroup(
            g.key,
            Way.proxy,
            domains: g.domains,
            keywords: g.keywords,
            cidrs: g.cidrs,
            packages: g.packages,
            packagePatterns: g.packagePatterns,
            processes: g.processes,
          ),
        )) {
          rules.add({...r, 'outbound': outbound});
        }
      }
    }
    return rules;
  }

  /// The group of the servers in Russia where everything else goes through the other servers.
  static const group = 'ru-exit';

  /// [config] for a country where the internet outside is closed: everything through the VPN, the automatic choice
  /// among the servers outside Russia ([said]: those that say they are in it), the country's [zones] direct, and the
  /// Russian groups through [own] or through the group of [russia]. Gives back where those go; null: with the rest.
  static String? shut(
    Map<String, Object?> config, {
    required List<String> zones,
    Set<String> said = const {},
    Set<String> russia = const {},
    Set<String> off = const {},
    String? own,
    String url = ConfigBuilder.testUrl,
  }) {
    final outbounds = List<Object?>.of(config['outbounds']! as List);
    config['outbounds'] = outbounds;
    final there = {for (final o in outbounds) '${(o as Map)['tag']}'};
    for (final o in outbounds) {
      final m = o as Map;
      if (m['type'] != 'urltest' || !'${m['tag']}'.startsWith('auto')) continue;
      final left = [
        for (final t in m['outbounds'] as List)
          if (!said.contains(t)) '$t',
      ];
      if (left.isEmpty) continue;
      m['outbounds'] = left;
      if (m['priority_tags'] case final List first) {
        final mine = [
          for (final t in first)
            if (left.contains(t)) t,
        ];
        if (mine.isEmpty || mine.length == left.length) {
          m
            ..remove('priority_tags')
            ..remove('priority_margin');
        } else {
          m['priority_tags'] = mine;
        }
      }
    }
    final route = config['route']! as Map<String, Object?>;
    final rules = List<Object?>.of(route['rules']! as List);
    route['rules'] = rules;
    route['final'] = ConfigBuilder.selectTag;
    rules.add({
      'domain_suffix': zones,
      'action': 'route',
      'outbound': ConfigBuilder.directTag,
    });
    if (off.length >= parts.length) return null;
    var to = own;
    if (to == null) {
      final ru = [
        for (final t in russia)
          if (there.contains(t)) t,
      ];
      if (ru.isEmpty) {
        // nothing in Russia: its things go as the phone itself
        rules.addAll(_groups(off, ConfigBuilder.directTag));
        return null;
      }
      outbounds.add(<String, Object?>{
        'type': 'urltest',
        'tag': group,
        'outbounds': ru,
        'url': url,
        'interval': '5m',
        'tolerance': 100,
        'interrupt_exist_connections': false,
      });
      to = group;
    }
    rules.addAll(_groups(off, to));
    return to;
  }

  /// The names of what goes to Russia where the rest goes elsewhere: asked of the same DNS, through [outbound]. Called
  /// when the 'remote' server has its address.
  static void shutDns(Map<String, Object?> config, String outbound) {
    final dns = config['dns']! as Map<String, Object?>;
    final servers = List<Object?>.of(dns['servers']! as List);
    dns['servers'] = servers;
    final remote = servers.firstWhere((s) => (s as Map)['tag'] == 'remote');
    servers.add({
      ...(remote! as Map).cast<String, Object?>(),
      'tag': 'remote-ru',
      'detour': outbound,
    });
    _ask(config, outbound, 'remote-ru');
  }

  /// The names: asked of the phone's own DNS (a DNS through Russia would give every foreign site an address far from
  /// the user), except those of what goes through [outbound], asked through it, so a Russian service answers with its
  /// Russian address. Called when the route's rules are all in.
  static void dns(
    Map<String, Object?> config, {
    String outbound = ConfigBuilder.selectTag,
  }) {
    _ask(config, outbound, 'remote');
    final dns = config['dns']! as Map<String, Object?>;
    dns['final'] = 'local';
    if (outbound != ConfigBuilder.selectTag) {
      for (final s in dns['servers']! as List) {
        if ((s as Map)['tag'] == 'remote') s['detour'] = outbound;
      }
    }
  }

  /// DNS rules asking [server] for the names and apps the route sends to [outbound].
  static void _ask(
    Map<String, Object?> config,
    String outbound,
    String server,
  ) {
    final route = config['route']! as Map<String, Object?>;
    final dns = config['dns']! as Map<String, Object?>;
    final added = <Map<String, Object?>>[];
    for (final r in route['rules']! as List) {
      if (r is! Map || r['outbound'] != outbound) continue;
      final names = <String, Object?>{
        for (final e in r.entries)
          if (_named.contains(e.key)) '${e.key}': e.value,
      };
      // (a rule with another condition than these — an address, the network — is left alone)
      if (names.isEmpty ||
          r.keys.any(
            (k) => !_named.contains(k) && k != 'outbound' && k != 'action',
          )) {
        continue;
      }
      added.add({...names, 'server': server});
    }
    final rules = List<Object?>.of(dns['rules'] as List? ?? const []);
    // (before whatever sends names to the phone's own DNS, after the blocking rules, which refuse)
    final at = rules.indexWhere(
      (r) => r is Map && r['server'] == 'local' && !r.containsKey('clash_mode'),
    );
    rules.insertAll(at < 0 ? rules.length : at, added);
    dns['rules'] = rules;
  }

  /// [servers] without the whitelist ones: abroad they are of no use, on Wi-Fi or on mobile data (all of them when
  /// there is nothing else).
  static List<Map<String, Object?>> ordinary(
    List<Map<String, Object?>> servers,
  ) {
    final left = [
      for (final s in servers)
        if (!Networks.isMobileOnly('${s['tag']}')) s,
    ];
    return left.isEmpty ? servers : left;
  }

  /// What the list holds while nothing in Russia works and its things go direct: still the ordinary servers that say
  /// "Russia" (the screen does not name another country as if it were taken), else any ordinary ones.
  static List<Map<String, Object?>> idle(
    List<Map<String, Object?>> servers,
    String? Function(String tag) countryOf,
  ) {
    final said = russian(servers, countryOf);
    return said.isEmpty ? ordinary(servers) : said;
  }

  /// The servers of [servers] that say they are in Russia, are no whitelist ones and have not been put aside
  /// ([notRu]: found to leave elsewhere, or silent). None left: the Russian things go direct.
  static List<Map<String, Object?>> russian(
    List<Map<String, Object?>> servers,
    String? Function(String tag) countryOf, {
    Set<String> notRu = const {},
  }) {
    return [
      for (final s in servers)
        if (countryOf('${s['tag']}') == 'RU' &&
            !Networks.isMobileOnly('${s['tag']}') &&
            !notRu.contains('${s['tag']}'))
          s,
    ];
  }
}

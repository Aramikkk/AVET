import 'dart:convert';

import 'package:avet/config/networks.dart';

/// The core's settings as the app makes them (for a phone), made fit for Windows. What is bound to Android is taken
/// out: rules for Android apps (the app's own become rules for its program), and rules by the kind of network — a
/// computer is on "Wi-Fi", whatever it is plugged into.
String windowsConfig(String config, {int? directPort}) {
  final Object? read;
  try {
    read = jsonDecode(config);
  } catch (_) {
    return config;
  }
  if (read is! Map) return config;
  _noMobile(read);
  _adapt(read['route'], 'outbound');
  _adapt(read['dns'], 'server');
  if (directPort != null) _directDoor(read, directPort);
  return jsonEncode(read);
}

/// A computer has no mobile network: its groups are taken out, and with them the servers made for it (the whitelist
/// ones), unless there are no others — less for the core to hold and to test.
void _noMobile(Map<Object?, Object?> config) {
  final all = config['outbounds'];
  if (all is! List) return;
  bool mobileGroup(Object? tag) => '$tag'.endsWith('-mobile');
  final kept = [
    for (final o in all)
      if (!(o is Map && o['outbounds'] is List && mobileGroup(o['tag']))) o,
  ];
  // the servers some automatic group of the computer's still tries
  final tried = <Object?>{
    for (final o in kept)
      if (o is Map && o['type'] == 'urltest') ...o['outbounds'] as List,
  };
  final gone = <Object?>{
    for (final o in all)
      if (o is Map && mobileGroup(o['tag'])) o['tag'],
    for (final o in kept)
      if (o is Map &&
          o['outbounds'] is! List &&
          !tried.contains(o['tag']) &&
          Networks.isMobileOnly('${o['tag']}'))
        o['tag'],
  };
  // Preserve any bridge/chain detour referenced by an outbound that remains in use.
  bool changed = true;
  while (changed) {
    changed = false;
    for (final o in kept) {
      if (o is! Map || gone.contains(o['tag'])) continue;
      final detour = '${o['detour'] ?? ''}';
      if (detour.isNotEmpty && gone.remove(detour)) {
        changed = true;
      }
    }
  }
  kept.removeWhere((o) => o is Map && gone.contains(o['tag']));
  for (final o in kept) {
    if (o is Map && o['outbounds'] is List) {
      o['outbounds'] = [
        for (final t in o['outbounds'] as List)
          if (!gone.contains(t)) t,
      ];
    }
  }
  config['outbounds'] = kept;
}

/// A local door into the core whose traffic goes direct: the line's own speed is measured through it, as everything else
/// of this computer goes into the tunnel.
void _directDoor(Map<Object?, Object?> config, int port) {
  final inbounds = config['inbounds'];
  final route = config['route'];
  if (inbounds is! List || route is! Map) return;
  config['inbounds'] = [
    ...inbounds,
    {
      'type': 'mixed',
      'tag': 'avet-direct',
      'listen': '127.0.0.1',
      'listen_port': port,
    },
  ];
  route['rules'] = [
    {
      'inbound': ['avet-direct'],
      'action': 'route',
      'outbound': 'direct',
    },
    ...?(route['rules'] as List?),
  ];
}

/// the app's own program: what the phone says of the package `app.avet` is meant for it
const windowsProgram = 'avet.exe';

/// what in a rule says what to do, not what it is for
const _doing = {
  'action',
  'outbound',
  'server',
  'method',
  'no_drop',
  'rcode',
  'strategy',
  'disable_cache',
  'rewrite_ttl',
};

/// The rules of [section] (the route's or the DNS's) adapted; [target] is the key naming where a rule leads.
void _adapt(Object? section, String target) {
  if (section is! Map || section['rules'] is! List) return;
  final rules = <Object?>[];
  for (final r in section['rules'] as List) {
    if (r is! Map) {
      rules.add(r);
      continue;
    }
    final rule = Map<String, Object?>.from(r);
    final network = rule.remove('network_type');
    if (network is List && !network.contains('wifi')) continue;
    if (rule.containsKey('package_name_regex')) continue;
    final packages = rule.remove('package_name');
    if (packages != null) {
      // the programs the user named (their files), or the app itself; another Android app has no such program here, and
      // without it the rule would take in far more
      final paths = [
        if (packages is List)
          for (final p in packages)
            if ('$p'.contains(r'\')) '$p',
      ];
      if (paths.isNotEmpty) {
        rule['process_path_regex'] = [
          for (final p in paths) '(?i)^${RegExp.escape(p)}\$',
        ];
      } else if (packages is List && packages.contains('app.avet')) {
        rule['process_path_regex'] = [
          '(?i)(^|[\\\\/])${RegExp.escape(windowsProgram)}\$',
        ];
      } else {
        continue;
      }
    }
    // Convert plain `process_name` entries into case-insensitive `process_path_regex` on Windows
    // so e.g. `Steam.exe` and `steam.exe` match identically.
    final pnames = rule.remove('process_name');
    if (pnames is List && pnames.isNotEmpty) {
      final existing = (rule['process_path_regex'] as List?)?.cast<String>() ?? const [];
      rule['process_path_regex'] = [
        ...existing,
        for (final n in pnames) '(?i)(^|[\\\\/])${RegExp.escape('$n')}\$',
      ];
    }
    // "everything on Wi-Fi": without the network there is nothing left to tell by, it is what happens to the rest
    if (network != null && rule.keys.every(_doing.contains)) {
      if (rule[target] != null) section['final'] = rule[target];
      continue;
    }
    rules.add(rule);
  }
  section['rules'] = rules;
}

/// The sing-box config AVET runs: the servers of the subscriptions, a choice by hand over an automatic one by
/// latency, and a route that sends the device's traffic through the choice.
abstract final class ConfigBuilder {
  /// The automatic choice: the server with the lowest latency, kept until another is better by [tolerance] ms.
  static const autoTag = 'auto';

  /// The choice the app shows and changes: [autoTag] or one server.
  static const selectTag = 'select';

  static const directTag = 'direct';

  /// Server types that run over TCP: their port is checked with a plain TCP connection before the full test.
  static const _tcpTypes = {
    'vless',
    'vmess',
    'trojan',
    'shadowsocks',
    'anytls',
    'socks',
    'http',
    'naive',
    'shadowtls',
  };

  /// Gives every Auto group the addresses of the TCP-based servers (a core of ours, `tcp_ping`): a server whose port
  /// does not take a TCP connection is marked unreachable at once, without the full test through it. Servers behind
  /// another one (`detour`) and UDP ones (Hysteria, TUIC, WireGuard) are left to the full test.
  static void addTcpPing(Map<String, Object?> config) {
    final outbounds = config['outbounds'];
    if (outbounds is! List) return;
    final targets = <String, String>{};
    for (final o in outbounds) {
      if (o is! Map || !_tcpTypes.contains(o['type'])) continue;
      if ((o['detour'] ?? '').toString().isNotEmpty) continue;
      final server = '${o['server'] ?? ''}';
      final port = o['server_port'];
      if (server.isEmpty || port is! int || port <= 0) continue;
      final host = server.contains(':') ? '[$server]' : server;
      targets['${o['tag']}'] = '$host:$port';
    }
    if (targets.isEmpty) return;
    for (final o in outbounds) {
      if (o is Map && o['type'] == 'urltest') o['tcp_ping'] = targets;
    }
  }

  static const _nonProxyTypes = {
    'selector',
    'urltest',
    'block',
    'dns',
  };

  /// Sets TCP keepalive parameters on proxy and direct outbounds so idle long-lived connections (Max, VK, MTProto,
  /// WhatsApp, FCM on LTE/Wi-Fi) aren't silently dropped by NAT timeouts or servers' connIdle timeouts.
  static void addTcpKeepAlive(
    Map<String, Object?> config, {
    String idle = '90s',
    String interval = '30s',
  }) {
    final outbounds = config['outbounds'];
    if (outbounds is! List) return;
    for (final o in outbounds) {
      if (o is! Map) continue;
      if (_nonProxyTypes.contains('${o['type']}')) continue;
      if (o['disable_tcp_keep_alive'] == true) continue;
      o.putIfAbsent('tcp_keep_alive', () => idle);
      o.putIfAbsent('tcp_keep_alive_interval', () => interval);
    }
  }

  /// What the latency of every server is measured on.
  static const testUrl = 'https://www.gstatic.com/generate_204';

  /// The automatic choice among a network's own servers: `auto-wifi` and `auto-mobile`.
  static String autoFor(String network) => 'auto-$network';

  /// One config for both networks, so the phone moves between them without restarting the core: the servers of each
  /// in an automatic choice of its own ([autoFor]), the choice by hand over both and every server. The VPN service
  /// The options that make [main] (the tags of the main subscription's servers) preferred in a group of [servers]: the
  /// others have to be faster by [margin] ms. Nothing when there is no margin or the group has servers of one kind only.
  static Map<String, Object?> priorityFor(
    List<String> servers,
    List<String> main,
    int margin,
  ) {
    if (margin <= 0 || main.isEmpty) return const {};
    final mine = [
      for (final t in servers)
        if (main.contains(t)) t,
    ];
    if (mine.isEmpty || mine.length == servers.length) return const {};
    return {'priority_tags': mine, 'priority_margin': margin};
  }

  /// points the choice at the network's automatic one when the network changes.
  /// The names that go direct (Yandex, the banks, the Russian zones) are asked of the phone's own DNS, not through the
  /// VPN: asked of a foreign DNS through a server abroad they got the address of a foreign edge, farther and slower, or
  /// none at all. Only what the route rules send direct whatever the network, by name.
  static void localDnsForDirect(Map<String, Object?> config) {
    final route = config['route'];
    final dns = config['dns'];
    if (route is! Map || dns is! Map || route['rules'] is! List) return;
    final names = <String>[];
    final suffixes = <String>{};
    for (final r in route['rules'] as List) {
      if (r is! Map || r['outbound'] != directTag) continue;
      // (a rule with another condition than the name — the network, an address, a protocol, an app — is left alone)
      if (r.keys.any(
        (k) => !const {
          'domain',
          'domain_suffix',
          'outbound',
          'action',
        }.contains(k),
      )) {
        continue;
      }
      for (final d in (r['domain_suffix'] as List?) ?? const []) {
        suffixes.add('$d');
      }
      for (final d in (r['domain'] as List?) ?? const []) {
        names.add('$d');
      }
    }
    if (suffixes.isEmpty && names.isEmpty) return;
    final rules = [...(dns['rules'] as List? ?? const [])];
    // (after the clash-mode rule, before the final server)
    rules.add({
      if (names.isNotEmpty) 'domain': names,
      if (suffixes.isNotEmpty) 'domain_suffix': suffixes.toList(),
      'server': 'local',
    });
    dns['rules'] = rules;
  }

  /// The mark of a server that only carries another one (a bridge a fallback is reached through): it is in the config,
  /// but in no group, no list and no choice.
  static const hiddenMark = '§hide§';

  static bool isHidden(String tag) => tag.startsWith(hiddenMark);

  /// A server reached through another (a bridge) carries that one under this key: it becomes an outbound of its own,
  /// hidden ([hiddenMark]), and the server's `detour` to it.
  static const hopKey = 'avet_hop';

  /// The servers as outbounds: each one's bridge ([hopKey]) taken out and put beside it.
  static List<Map<String, Object?>> expandHops(
    List<Map<String, Object?>> servers,
  ) => [
    for (final s in servers)
      if (s[hopKey] is Map) ...[
        {
          ...(s[hopKey]! as Map).cast<String, Object?>(),
          'tag': '$hiddenMark${s['tag']} · мост',
        },
        {
          ...Map.of(s)..remove(hopKey),
          'detour': '$hiddenMark${s['tag']} · мост',
        },
      ] else
        s,
  ];

  static Map<String, Object?> buildForNetworks({
    required List<Map<String, Object?>> wifi,
    required List<Map<String, Object?>> mobile,
    List<Map<String, Object?>>? autoWifi,
    List<Map<String, Object?>>? autoMobile,
    int tolerance = 50,
    int? mobileTolerance,
    String interval = '3m',
    String? mobileInterval,
    Map<String, Object?>? smartWifi,
    Map<String, Object?>? smartMobile,
    List<String> priority = const [],
    int priorityWifi = 0,
    int priorityMobile = 0,
    // mobile data's own preferred servers (the whitelist ones, over the spare ones); null: [priority]
    List<String>? priorityMobileTags,
    String url = testUrl,
    String? controlSecret,
    int controlPort = 9090,
    String? logFile,
    String logLevel = 'warn',
  }) {
    if (wifi.isEmpty || mobile.isEmpty) throw ArgumentError('no servers');
    final all = <String, Map<String, Object?>>{
      for (final s in [...wifi, ...mobile]) s['tag']! as String: s,
    };
    final config = build(
      servers: all.values.toList(),
      tolerance: tolerance,
      interval: interval,
      url: url,
      controlSecret: controlSecret,
      controlPort: controlPort,
      logFile: logFile,
      logLevel: logLevel,
    );
    Map<String, Object?> auto(
      String network,
      List<Map<String, Object?>> servers,
    ) => {
      'type': 'urltest',
      'tag': autoFor(network),
      'outbounds': [
        for (final s in servers)
          if (!isHidden(s['tag']! as String)) s['tag']! as String,
      ],
      'url': url,
      'interval': network == 'mobile' ? (mobileInterval ?? interval) : interval,
      'tolerance': network == 'mobile'
          ? (mobileTolerance ?? tolerance)
          : tolerance,
      // as in the old app: the connections already open stay on their server when Auto moves to another
      'interrupt_exist_connections': false,
      // the smart choice of a network (a core of ours): the margins it works with
      ...?(network == 'mobile' ? smartMobile : smartWifi),
      // the servers of the main subscription are preferred: any others have to be faster by the margin to be chosen
      ...priorityFor(
        [
          for (final s in servers)
            if (!isHidden(s['tag']! as String)) s['tag']! as String,
        ],
        network == 'mobile' ? (priorityMobileTags ?? priority) : priority,
        network == 'mobile' ? priorityMobile : priorityWifi,
      ),
    };
    final outbounds = (config['outbounds']! as List)
        .cast<Map<String, Object?>>();
    final select = outbounds.firstWhere((o) => o['tag'] == selectTag);
    select['outbounds'] = [
      autoFor('wifi'),
      autoFor('mobile'),
      ...all.keys.where((t) => !isHidden(t)),
    ];
    select['default'] = autoFor('wifi');
    outbounds
      ..removeWhere((o) => o['tag'] == autoTag)
      ..insertAll(1, [
        auto('wifi', (autoWifi != null && autoWifi.isNotEmpty) ? autoWifi : wifi),
        auto(
          'mobile',
          (autoMobile != null && autoMobile.isNotEmpty) ? autoMobile : mobile,
        ),
      ]);
    // Home LAN scans (e.g. 192.168.31.1 router probes) hang for 5s when dialed over cellular interfaces; reject them
    // cleanly right before the private-direct rule so Wi-Fi LAN access and explicit user rules above stay untouched.
    final routeRules = (config['route']! as Map)['rules']! as List;
    final privIdx = routeRules.indexWhere(
      (r) => r is Map && r['ip_is_private'] == true,
    );
    if (privIdx >= 0) {
      routeRules.insert(privIdx, {
        'network_type': ['cellular'],
        'ip_cidr': ['192.168.0.0/16'],
        'action': 'reject',
        'method': 'default',
        'no_drop': true,
      });
    }
    return config;
  }

  /// [servers]: outbounds as the subscription parser makes them, unique tags. [systemProxy]: the computer's way (a
  /// local proxy set as the system's, no admin rights); otherwise the phone's (a TUN through the VPN service).
  static Map<String, Object?> build({
    required List<Map<String, Object?>> servers,
    bool systemProxy = false,
    int tolerance = 50,
    String interval = '3m',
    String url = testUrl,
    int proxyPort = 12334,
    // the local control the app reads the servers' latency from and changes the choice through
    String? controlSecret,
    int controlPort = 9090,
    // the core's log: a file (for debugging), or the default output
    String? logFile,
    String logLevel = 'warn',
  }) {
    if (servers.isEmpty) throw ArgumentError('no servers');
    final tags = [
      for (final s in servers)
        if (!isHidden(s['tag']! as String)) s['tag']! as String,
    ];
    return {
      'log': {'level': logLevel, 'timestamp': true, 'output': ?logFile},
      'certificate': {'store': 'chrome'},
      'dns': {
        // (typed: the app changes a server's type and adds ports and TLS to it)
        'servers': <Map<String, Object?>>[
          {
            'type': 'https',
            'tag': 'remote',
            'server': '8.8.8.8',
            'detour': selectTag,
          },
          {'type': 'local', 'tag': 'local'},
        ],
        'rules': [
          {'clash_mode': 'Direct', 'server': 'local'},
        ],
        'final': 'remote',
        'strategy': 'ipv4_only',
        // an expired answer is given at once and refreshed in the background: sites opened often do not wait for DNS
        'optimistic': true,
      },
      'inbounds': [
        if (systemProxy)
          {
            'type': 'mixed',
            'tag': 'mixed-in',
            'listen': '127.0.0.1',
            'listen_port': proxyPort,
            'set_system_proxy': true,
          }
        else
          {
            'type': 'tun',
            'tag': 'tun-in',
            'address': ['172.19.0.1/30'],
            'mtu': 9000,
            'auto_route': true,
            'strict_route': true,
            'stack': 'mixed',
          },
      ],
      'outbounds': [
        {
          'type': 'selector',
          'tag': selectTag,
          'outbounds': [autoTag, ...tags],
          'default': autoTag,
          'interrupt_exist_connections': true,
        },
        {
          'type': 'urltest',
          'tag': autoTag,
          'outbounds': tags,
          'url': url,
          'interval': interval,
          'tolerance': tolerance,
          'interrupt_exist_connections': false,
        },
        ...expandHops(servers),
        {'type': 'direct', 'tag': directTag},
      ],
      'route': {
        'rules': [
          {'action': 'sniff'},
          {'protocol': 'dns', 'action': 'hijack-dns'},
          {'ip_is_private': true, 'outbound': directTag},
        ],
        'final': selectTag,
        'auto_detect_interface': true,
        'default_domain_resolver': 'local',
      },
      'experimental': {
        'cache_file': {'enabled': true, 'store_fakeip': false},
        if (controlSecret != null)
          'clash_api': {
            'external_controller': '127.0.0.1:$controlPort',
            'secret': controlSecret,
          },
      },
    };
  }
}

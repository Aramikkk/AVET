import 'dart:convert';

import 'package:avet/config/config_builder.dart';
import 'package:avet/subscription/tls_extras.dart';
import 'package:avet/subscription/xhttp.dart';

/// A subscription that is a JSON config: a sing-box one (`outbounds` with `type`), an Xray / V2Ray one (`outbounds` with
/// `protocol`), or a list of such configs (v2rayN's way, each with its `remarks`). The servers in it are turned into
/// sing-box outbounds.
abstract final class JsonConfig {
  static bool looksLike(String body) {
    final t = body.trimLeft();
    return t.startsWith('{') || t.startsWith('[');
  }

  /// The types of sing-box outbounds this app uses as servers.
  static const _types = {
    'vless',
    'vmess',
    'trojan',
    'shadowsocks',
    'hysteria',
    'hysteria2',
    'tuic',
    'anytls',
    'socks',
  };

  static List<Map<String, Object?>> parse(String body) {
    final Object? doc;
    try {
      doc = jsonDecode(body);
    } on FormatException {
      return const [];
    }
    final out = <Map<String, Object?>>[];
    void config(Object? c, {String? name}) {
      if (c is! Map) return;
      final outbounds = c['outbounds'];
      if (outbounds is! List) return;
      final remarks = '${c['remarks'] ?? c['remark'] ?? name ?? ''}'.trim();
      final before = out.length;
      // one named Xray config with several servers in it is ONE server with its helpers (Atlanta's: the server, a
      // fallback reached through a Russian bridge, the bridge itself, a server for YouTube), not that many servers: taken
      // one by one they were listed as "Франция · Reality (2)" and so on, most of them did not work alone (a fallback
      // without its bridge), and some led elsewhere than their name said
      if (remarks.isNotEmpty &&
          outbounds
                  .whereType<Map>()
                  .where((o) => o.containsKey('protocol'))
                  .length >
              1) {
        final one = _xrayConfig(c, outbounds, remarks);
        if (one.isNotEmpty) {
          out.addAll(one);
          return;
        }
      }
      for (final o in outbounds) {
        if (o is! Map) continue;
        final one = o.containsKey('protocol') ? _xray(o, remarks) : _singbox(o);
        if (one != null) out.add(one);
      }
      // a config with no server in it is a section header ("━━━━ ОБХОД БС ━━━━"): kept as an entry with no address,
      // so the servers after it are known to be under it (see Links.sections); the app never connects to such one
      if (out.length == before && remarks.isNotEmpty) {
        out.add({
          'type': 'vless',
          'tag': remarks,
          'server': '0.0.0.0',
          'server_port': 1,
          'uuid': '00000000-0000-0000-0000-000000000000',
        });
      }
    }

    if (doc is List) {
      for (final c in doc) {
        if (c is Map && c.containsKey('outbounds')) {
          config(c);
        } else if (c is Map &&
            (c.containsKey('type') || c.containsKey('protocol'))) {
          // a bare list of outbounds
          final one = c.containsKey('protocol') ? _xray(c, '') : _singbox(c);
          if (one != null) out.add(one);
        }
      }
    } else {
      config(doc);
    }
    return out;
  }

  static Map<String, Object?>? _singbox(Map o) {
    final type = '${o['type']}'.toLowerCase();
    if (!_types.contains(type)) return null;
    if (o['server'] == null || o['server_port'] == null) return null;
    final m = <String, Object?>{for (final e in o.entries) '${e.key}': e.value};
    // a chain's hop is another outbound of the config: not followed
    m.remove('detour');
    m['type'] = type;
    m['tag'] = '${m['tag'] ?? '${o['server']}:${o['server_port']}'}';
    return m;
  }

  /// The servers of one named Xray config: its main server (the `proxy` outbound, else the first), and the fallback its
  /// balancer names (`fallbackTag`), reached the way the config reaches it: through the outbound its `dialerProxy` names
  /// (a bridge, kept hidden from the lists and the choice: [ConfigBuilder.isHidden]). The rest (a bridge on its own, a
  /// server kept for one service) is left out.
  static List<Map<String, Object?>> _xrayConfig(
    Map c,
    List outbounds,
    String remarks,
  ) {
    final conv = <String, Map<String, Object?>>{};
    final raw = <String, Map>{};
    String? first;
    for (final o in outbounds) {
      if (o is! Map || !o.containsKey('protocol')) continue;
      final tag = '${o['tag'] ?? ''}';
      final one = _xray(o, remarks);
      if (one == null || tag.isEmpty) continue;
      conv[tag] = one;
      raw[tag] = o;
      first ??= tag;
    }
    if (first == null) return const [];
    final main = conv.containsKey('proxy') ? 'proxy' : first;
    final result = <Map<String, Object?>>[
      {...conv[main]!, 'tag': remarks},
    ];
    // the spare servers of the config, in the order its balancers name them: the fallback of each, then the servers of
    // its `costs` (a "leastLoad" balancer of Chillguy's: the first server, then the ones it falls back to in turn)
    final spare = <String>[];
    void add(Object? tag) {
      if (tag is String &&
          tag != main &&
          conv.containsKey(tag) &&
          !spare.contains(tag)) {
        spare.add(tag);
      }
    }

    final routing = c['routing'];
    final balancers = routing is Map ? routing['balancers'] : null;
    if (balancers is List) {
      for (final b in balancers) {
        if (b is! Map) continue;
        add(b['fallbackTag']);
        final settings = (b['strategy'] is Map)
            ? (b['strategy'] as Map)['settings']
            : null;
        final costs = settings is Map ? settings['costs'] : null;
        if (costs is List) {
          for (final x in costs) {
            if (x is Map && x['regexp'] != true) add(x['match']);
          }
        }
      }
    }
    var n = 0;
    for (final fallback in spare) {
      n++;
      final word = n == 1 ? 'запасной' : 'запасной $n';
      final dialer = _dialerOf(raw[fallback]!);
      if (dialer == null) {
        result.add({...conv[fallback]!, 'tag': '$remarks · $word'});
      } else if (dialer != main && conv.containsKey(dialer)) {
        // (the bridge goes with it, inside: the config gets it as an outbound of its own, see [ConfigBuilder.build])
        result.add({
          ...conv[fallback]!,
          'tag': '$remarks · через мост${n == 1 ? '' : ' $n'}',
          ConfigBuilder.hopKey: conv[dialer]!,
        });
      }
    }
    return result;
  }

  static String? _dialerOf(Map o) {
    final s = o['streamSettings'];
    final sockopt = s is Map ? s['sockopt'] : null;
    final d = sockopt is Map ? sockopt['dialerProxy'] : null;
    return d is String && d.isNotEmpty ? d : null;
  }

  static Map<String, Object?>? _xray(Map o, String remarks) {
    final protocol = '${o['protocol']}'.toLowerCase();
    final settings = o['settings'];
    if (settings is! Map) return null;
    final stream = o['streamSettings'];
    final String? tagIn = o['tag'] is String ? o['tag'] as String : null;
    final name = remarks.isNotEmpty
        ? remarks
        : (tagIn != null &&
                  !const {'proxy', 'direct', 'block', 'out'}.contains(tagIn)
              ? tagIn
              : '');
    Map<String, Object?>? base(String server, int port, String fallbackName) =>
        {
          'tag': name.isEmpty ? fallbackName : name,
          'server': server,
          'server_port': port,
        };
    switch (protocol) {
      case 'vless' || 'vmess':
        final vnext = settings['vnext'];
        if (vnext is! List || vnext.isEmpty || vnext.first is! Map) return null;
        final v = vnext.first as Map;
        final users = v['users'];
        if (users is! List || users.isEmpty || users.first is! Map) return null;
        final u = users.first as Map;
        final server = '${v['address']}';
        final port = int.tryParse('${v['port']}');
        if (server.isEmpty || port == null) return null;
        final b = base(server, port, '$server:$port')!;
        return {
          'type': protocol,
          ...b,
          'uuid': '${u['id']}',
          if (protocol == 'vless' && '${u['flow'] ?? ''}'.isNotEmpty)
            'flow': '${u['flow']}',
          if (protocol == 'vless') 'packet_encoding': 'xudp',
          if (protocol == 'vmess') 'security': '${u['security'] ?? 'auto'}',
          if (protocol == 'vmess')
            'alter_id': int.tryParse('${u['alterId'] ?? 0}') ?? 0,
          ...?_streamTls(stream, server),
          ...?_streamTransport(stream),
        };
      case 'trojan' || 'shadowsocks':
        final servers = settings['servers'];
        if (servers is! List || servers.isEmpty || servers.first is! Map) {
          return null;
        }
        final s = servers.first as Map;
        final server = '${s['address']}';
        final port = int.tryParse('${s['port']}');
        if (server.isEmpty || port == null) return null;
        final b = base(server, port, '$server:$port')!;
        if (protocol == 'trojan') {
          return {
            'type': 'trojan',
            ...b,
            'password': '${s['password']}',
            ...?_streamTls(stream, server, always: true),
            ...?_streamTransport(stream),
          };
        }
        return {
          'type': 'shadowsocks',
          ...b,
          'method': '${s['method']}',
          'password': '${s['password']}',
        };
      default:
        return null;
    }
  }

  /// The TLS (or REALITY) block of an Xray stream (for the download settings of an XHTTP server).
  static Map<String, Object?>? streamTls(Object? stream, String server) =>
      _streamTls(stream, server);

  static Map<String, Object?>? _streamTls(
    Object? stream,
    String server, {
    bool always = false,
  }) {
    if (stream is! Map) {
      return always
          ? {
              'tls': {'enabled': true, 'server_name': server},
            }
          : null;
    }
    final security = '${stream['security'] ?? 'none'}'.toLowerCase();
    if (security == 'reality') {
      final r = stream['realitySettings'];
      if (r is! Map) return null;
      final fp = '${r['fingerprint'] ?? 'chrome'}';
      return {
        'tls': {
          'enabled': true,
          'server_name': '${r['serverName'] ?? server}',
          'utls': {'enabled': true, 'fingerprint': fp.isEmpty ? 'chrome' : fp},
          'reality': {
            'enabled': true,
            'public_key': '${r['publicKey'] ?? ''}'.isNotEmpty
                ? '${r['publicKey']}'
                : '${r['password'] ?? ''}',
            'short_id': '${r['shortId'] ?? ''}',
          },
        },
      };
    }
    if (security == 'tls' || always) {
      final t = stream['tlsSettings'] is Map
          ? stream['tlsSettings'] as Map
          : const {};
      final sni = '${t['serverName'] ?? ''}';
      final fp = '${t['fingerprint'] ?? ''}';
      final alpn = t['alpn'];
      return {
        'tls': {
          'enabled': true,
          'server_name': sni.isEmpty ? server : sni,
          if (t['allowInsecure'] == true) 'insecure': true,
          if (alpn is List && alpn.isNotEmpty)
            'alpn': [for (final a in alpn) '$a'],
          if (fp.isNotEmpty) 'utls': {'enabled': true, 'fingerprint': fp},
          ...TlsExtras.ofQuery({
            if (t['echConfigList'] != null) 'ech': '${t['echConfigList']}',
            if (t['pinnedPeerCertSha256'] != null)
              'pcs': t['pinnedPeerCertSha256'] is List
                  ? (t['pinnedPeerCertSha256'] as List).join(',')
                  : '${t['pinnedPeerCertSha256']}',
          }),
        },
      };
    }
    return null;
  }

  static Map<String, Object?>? _streamTransport(Object? stream) {
    if (stream is! Map) return null;
    final net = '${stream['network'] ?? 'tcp'}'.toLowerCase();
    switch (net) {
      case 'ws':
        final w = stream['wsSettings'] is Map
            ? stream['wsSettings'] as Map
            : const {};
        final headers = w['headers'] is Map ? w['headers'] as Map : const {};
        final host = '${headers['Host'] ?? w['host'] ?? ''}';
        final path = '${w['path'] ?? ''}';
        return {
          'transport': {
            'type': 'ws',
            if (path.isNotEmpty) 'path': path,
            if (host.isNotEmpty) 'headers': {'Host': host},
          },
        };
      case 'grpc':
        final g = stream['grpcSettings'] is Map
            ? stream['grpcSettings'] as Map
            : const {};
        return {
          'transport': {
            'type': 'grpc',
            'service_name': '${g['serviceName'] ?? ''}',
          },
        };
      case 'httpupgrade':
        final h = stream['httpupgradeSettings'] is Map
            ? stream['httpupgradeSettings'] as Map
            : const {};
        return {
          'transport': {
            'type': 'httpupgrade',
            if ('${h['path'] ?? ''}'.isNotEmpty) 'path': '${h['path']}',
            if ('${h['host'] ?? ''}'.isNotEmpty) 'host': '${h['host']}',
          },
        };
      case 'xhttp' || 'splithttp':
        final x = stream['xhttpSettings'] is Map
            ? stream['xhttpSettings'] as Map
            : stream['splithttpSettings'] is Map
            ? stream['splithttpSettings'] as Map
            : const {};
        return {
          'transport': xhttpTransport(
            extra: x,
            tlsOf: (stream, server) => _streamTls(stream, server),
          ),
        };
      case 'h2' || 'http':
        final h = stream['httpSettings'] is Map
            ? stream['httpSettings'] as Map
            : const {};
        final host = h['host'];
        return {
          'transport': {
            'type': 'http',
            if ('${h['path'] ?? ''}'.isNotEmpty) 'path': '${h['path']}',
            if (host is List && host.isNotEmpty)
              'host': [for (final x in host) '$x'],
          },
        };
      default:
        return null;
    }
  }
}

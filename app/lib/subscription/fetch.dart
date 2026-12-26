import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:avet/config/networks.dart';
import 'package:avet/subscription/clash.dart';
import 'package:avet/subscription/links.dart';

/// Downloads a subscription the way providers' panels accept: some answer only known client names (others get decoy
/// servers: "App not supported", "Reinstall the config"), and some limit devices by an id sent in the headers.
abstract final class SubscriptionFetch {
  /// The client names tried in turn until the provider gives real servers; the first answers in Clash format.
  static const agents = [
    'clash.meta',
    'Happ/2.4.5',
    'v2rayNG/1.9.30',
    'sing-box/1.11.0',
    'Streisand/1.7.0',
    'Hiddify/2.5.7',
    'v2rayN/6.42',
    'Shadowrocket/2.2.40',
    'NekoBox/1.3.8',
    'Happ/2.4.5/Android',
    'Happ/2.4.5/ios',
    'FlClash/0.8.76',
    'mihomo/1.18.0',
    'ClashMetaForAndroid/2.10.3.Meta',
    'karing/1.0.30',
    'v2raytun/android',
    'INCY/1.0.0',
  ];

  /// What the last download tried and got, one line for each attempt (no address, no keys): for the log, to see why a
  /// provider gives decoys.
  static final List<String> trace = [];

  /// What the user pasted as the address of a subscription: the web address itself, or the one inside an app's
  /// invitation (`clash://install-config?url=...`, `sing-box://import-remote-profile?url=...`,
  /// `v2rayng://install-sub?url=...`, `hiddify://import/https://...`, `sub://base64`). Anything else is returned as it is.
  static String unwrap(String input) {
    final t = input.trim();
    final lower = t.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) return t;
    if (!t.contains('://') || t.contains('\n')) return t;
    final uri = Uri.tryParse(t);
    if (uri == null) return t;
    final q = uri.queryParameters['url'];
    if (q != null && q.isNotEmpty) return q.trim();
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'hiddify' ||
        scheme == 'happ' ||
        scheme == 'clash' ||
        scheme == 'sing-box') {
      final i = t.indexOf('http');
      if (i > 0) return t.substring(i).split('#').first;
    }
    if (scheme == 'sub') {
      try {
        final d = utf8.decode(
          base64.decode(base64.normalize(t.substring(6).split('#').first)),
        );
        if (d.startsWith('http')) return d.trim();
      } on FormatException {
        // not base64
      }
    }
    return t;
  }

  /// Whether the text is a web address (a subscription to load) and not servers or a config pasted in.
  static bool isAddress(String input) {
    final u = unwrap(input).toLowerCase();
    return (u.startsWith('http://') || u.startsWith('https://')) &&
        !u.contains('\n') &&
        !u.contains(' ');
  }

  static final _marks = RegExp(
    r'не\s+поддерживается|скачайте|установите\s+приложение|переустановите|not\s+supported|unsupported|'
    r'download\s+(the\s+)?(happ|app)|use\s+happ|please\s+use|обновите\s+приложение|missing[-\s]?hwid|'
    r'идентификатор\s+устройства|достигнут\s+предел|предел.{0,24}устройств|лимит.{0,24}устройств|'
    r'device\s+limit|подписка\s+не\s+ваша|освободить\s+место|'
    r'требуется\s+заголовок|устройство\s+не\s+поддерживается|hwid',
    caseSensitive: false,
    unicode: true,
  );

  static final _limit = RegExp(
    r'достигнут\s+предел|лимит.{0,24}устройств|предел.{0,24}устройств|device\s+limit|hwid\s+limit',
    caseSensitive: false,
    unicode: true,
  );

  /// Whether one server is a decoy: its name is a notice (the device limit, "not supported", "download the app"), or
  /// its address leads nowhere.
  static bool isDecoyServer(Map<String, Object?> s) {
    final host = '${s['server']}';
    final port = s['server_port'] as int? ?? 443;
    return _marks.hasMatch('${s['tag']}') ||
        host == '0.0.0.0' ||
        host == '127.0.0.1' ||
        port < 2;
  }

  /// Whether every server is a decoy. No servers: not a decoy.
  static bool isDecoy(List<Map<String, Object?>> servers) =>
      servers.isNotEmpty && servers.every(isDecoyServer);

  /// What the provider says through its decoys (the names of the decoy servers of a subscription's text): the device
  /// limit reached, the client not known. Empty when there is nothing of the kind.
  /// The section headers of a subscription ("━━ ОБХОД БС ━━", "— ОСНОВНЫЕ СЕРВЕРЫ VPN —") are no words to the user.
  static final _header = RegExp(r'^\s*[━─—–=\-]{1,}.*[━─—–=\-]{1,}\s*$');

  static List<String> messages(String body) => [
    for (final s in Links.parseSubscription(body))
      if (isDecoyServer(s) && !_header.hasMatch('${s['tag']}')) '${s['tag']}',
  ];

  /// The provider's name for the subscription and when it ends (from the answer's headers), if it says.
  /// the traffic used and the plan's total of the last answer (bytes; 0 when the provider does not say)
  static int lastUsed = 0;
  static int lastTotal = 0;

  /// the provider's pages from the headers of the last answer: its site and its support
  static String lastWeb = '';
  static String lastSupport = '';

  static ({String? title, DateTime? expire}) info(HttpHeaders h) {
    final ui = h.value('subscription-userinfo') ?? '';
    int num(String k) =>
        int.tryParse(RegExp('$k=(\\d+)').firstMatch(ui)?.group(1) ?? '') ?? 0;
    lastUsed = num('upload') + num('download');
    lastTotal = num('total');
    lastWeb = h.value('profile-web-page-url') ?? '';
    lastSupport = h.value('support-url') ?? '';
    String? title;
    final raw = h.value('profile-title');
    if (raw != null && raw.isNotEmpty) {
      title = raw;
      if (raw.startsWith('base64:')) {
        try {
          title = utf8.decode(base64.decode(raw.substring(7)));
        } catch (_) {}
      }
    }
    DateTime? expire;
    final m = RegExp(
      r'expire=(\d+)',
    ).firstMatch(h.value('subscription-userinfo') ?? '');
    final secs = int.tryParse(m?.group(1) ?? '');
    if (secs != null && secs > 0) {
      expire = DateTime.fromMillisecondsSinceEpoch(secs * 1000);
    }
    return (title: title, expire: expire);
  }

  /// Hard upper bound for a subscription HTTP response (protects memory on bad/oversized endpoints).
  static const maxResponseBytes = 8 * 1024 * 1024;

  static Future<String> _readBounded(HttpClientResponse res) async {
    final len = res.contentLength;
    if (len > maxResponseBytes) {
      throw const FormatException('Слишком большой ответ подписки (> 8 МБ)');
    }
    final bytes = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in res) {
      total += chunk.length;
      if (total > maxResponseBytes) {
        throw const FormatException('Слишком большой ответ подписки (> 8 МБ)');
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  }

  /// Deterministic per-provider `x-hwid` (32 lowercase hex chars) derived from [deviceId] and the host of [url],
  /// so different providers cannot correlate the same installation across subscriptions.
  static String hwidFor(String deviceId, String url) {
    final host = (Uri.tryParse(url)?.host ?? '').trim().toLowerCase();
    if (host.isEmpty) return deviceId;
    return _sha256Hex('$deviceId|$host').substring(0, 32);
  }

  // Minimal RFC 6234 SHA-256 so per-provider HWID hashing requires zero extra package dependencies.
  static const _shaK = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  static String _sha256Hex(String input) {
    final raw = utf8.encode(input);
    final bitLen = raw.length * 8;
    final padLen = ((56 - (raw.length + 1) % 64) + 64) % 64;
    final msg = List<int>.from(raw)..add(0x80)..addAll(List.filled(padLen, 0));
    for (var i = 7; i >= 0; i--) {
      msg.add((bitLen >> (i * 8)) & 0xff);
    }
    var h0 = 0x6a09e667, h1 = 0xbb67ae85, h2 = 0x3c6ef372, h3 = 0xa54ff53a;
    var h4 = 0x510e527f, h5 = 0x9b05688c, h6 = 0x1f83d9ab, h7 = 0x5be0cd19;
    int ror(int x, int n) => ((x & 0xffffffff) >> n) | ((x << (32 - n)) & 0xffffffff);
    final w = List<int>.filled(64, 0);
    for (var i = 0; i < msg.length; i += 64) {
      for (var t = 0; t < 16; t++) {
        w[t] = (msg[i + t * 4] << 24) |
            (msg[i + t * 4 + 1] << 16) |
            (msg[i + t * 4 + 2] << 8) |
            msg[i + t * 4 + 3];
      }
      for (var t = 16; t < 64; t++) {
        final s0 = ror(w[t - 15], 7) ^ ror(w[t - 15], 18) ^ (w[t - 15] >> 3);
        final s1 = ror(w[t - 2], 17) ^ ror(w[t - 2], 19) ^ (w[t - 2] >> 10);
        w[t] = (w[t - 16] + s0 + w[t - 7] + s1) & 0xffffffff;
      }
      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (var t = 0; t < 64; t++) {
        final s1 = ror(e, 6) ^ ror(e, 11) ^ ror(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final t1 = (h + s1 + ch + _shaK[t] + w[t]) & 0xffffffff;
        final s0 = ror(a, 2) ^ ror(a, 13) ^ ror(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final t2 = (s0 + maj) & 0xffffffff;
        h = g; g = f; f = e; e = (d + t1) & 0xffffffff;
        d = c; c = b; b = a; a = (t1 + t2) & 0xffffffff;
      }
      h0 = (h0 + a) & 0xffffffff; h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff; h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff; h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff; h7 = (h7 + h) & 0xffffffff;
    }
    return [h0, h1, h2, h3, h4, h5, h6, h7]
        .map((v) => v.toRadixString(16).padLeft(8, '0'))
        .join();
  }

  /// The subscription's body and the client name that got real servers. [deviceId]: kept for the install.
  static Future<
    ({
      String body,
      String agent,
      List<Map<String, Object?>> servers,
      String? title,
      DateTime? expire,
    })
  >
  fetch(
    String url, {
    required String deviceId,
    String deviceOs = 'Android',
    String prefer = '',
  }) async {
    final scopedId = hwidFor(deviceId, url);
    // Always try the install's original deviceId first so existing users keep their slot
    // and manual setDeviceId works; fall back to host-scoped id only if the provider reports a limit.
    final ids = scopedId == deviceId ? [deviceId] : [deviceId, scopedId];
    ({
      String body,
      String agent,
      List<Map<String, Object?>> servers,
      String? title,
      DateTime? expire,
    })?
    first;
    Object? lastError;
    int? firstUsed;
    int? firstTotal;
    String? firstWeb;
    String? firstSupport;
    trace.clear();
    for (final hwid in ids) {
      var hitLimit = false;
      // every client name twice: with the device's headers (the id some panels limit by), and plainly
      for (final withDevice in const [true, false]) {
        for (final agent in [
          // the name that worked last time first
          if (agents.contains(prefer)) prefer,
          for (final a in agents)
            if (a != prefer) a,
        ]) {
          final client = HttpClient()
            ..userAgent = agent
            ..connectionTimeout = const Duration(seconds: 10);
          try {
            final req = await client.getUrl(Uri.parse(url));
            if (withDevice) {
              req.headers
                ..set('x-hwid', hwid)
                ..set('x-device-os', deviceOs)
                ..set('x-ver-os', '14')
                ..set('x-device-model', 'AVET');
            }
            final res = await req.close().timeout(const Duration(seconds: 20));
            final body = await _readBounded(res);
            if (res.statusCode >= 300) {
              lastError = HttpException('HTTP ${res.statusCode}');
              trace.add('$agent device=$withDevice http=${res.statusCode}');
              continue;
            }
            final servers = Links.parseSubscription(body);
            final meta = info(res.headers);
            final decoy = isDecoy(servers);
            trace.add(
              '$agent device=$withDevice http=${res.statusCode} bytes=${body.length} servers=${servers.length} '
              'decoy=$decoy'
              '${decoy ? ' names=${[for (final x in servers.take(3)) x['tag']]}' : ''}'
              ' title=${meta.title}',
            );
            final got = (
              body: body,
              agent: agent,
              servers: servers,
              title: meta.title,
              expire: meta.expire,
            );
            if (servers.isNotEmpty && !decoy) {
              // a Clash answer has no word of which servers are the whitelist ones on some panels (Remnawave says it
              // in the links' descriptions and section headers only): the links are asked too, and taken when they
              // have the same servers and say which are the whitelist ones
              if (Clash.looksLike(body) &&
                  !servers.any((s) => Networks.isMobileOnly('${s['tag']}'))) {
                final links = await _asLinks(url, hwid, deviceOs, withDevice);
                if (links != null) {
                  final real = links.servers
                      .where((s) => !isDecoyServer(s))
                      .toList();
                  final own = servers.where((s) => !isDecoyServer(s)).length;
                  trace.add(
                    'links too: servers=${real.length} whitelist=${real.where((s) => Networks.isMobileOnly('${s['tag']}')).length}',
                  );
                  if (real.length >= own &&
                      real.any((s) => Networks.isMobileOnly('${s['tag']}'))) {
                    return (
                      body: links.body,
                      agent: _linksAgent,
                      servers: links.servers,
                      title: meta.title,
                      expire: meta.expire,
                    );
                  }
                }
              }
              return got;
            }
            if (first == null) {
              first = got;
              firstUsed = lastUsed;
              firstTotal = lastTotal;
              firstWeb = lastWeb;
              firstSupport = lastSupport;
            }
            // the device limit is the provider's answer to this hwid: fall back to the alternate id if available
            if (decoy && _limit.hasMatch(messages(body).join(' '))) {
              if (hwid != ids.last) {
                hitLimit = true;
                break;
              }
              return got;
            }
          } catch (e) {
            lastError = e;
            trace.add('$agent device=$withDevice error=${e.runtimeType}');
          } finally {
            client.close(force: true);
          }
        }
        if (hitLimit) break;
      }
      if (!hitLimit) break;
    }
    if (first != null) {
      lastUsed = firstUsed ?? lastUsed;
      lastTotal = firstTotal ?? lastTotal;
      lastWeb = firstWeb ?? lastWeb;
      lastSupport = firstSupport ?? lastSupport;
      return first;
    }
    throw lastError ?? const HttpException('no answer');
  }

  /// the client name the links (with their descriptions) are asked by
  static const _linksAgent = 'Happ/2.4.5';

  /// The subscription as links (Happ's form, with the servers' descriptions and the section headers); null: no answer.
  static Future<({String body, List<Map<String, Object?>> servers})?> _asLinks(
    String url,
    String deviceId,
    String deviceOs,
    bool withDevice,
  ) async {
    final client = HttpClient()
      ..userAgent = _linksAgent
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse(url));
      if (withDevice) {
        req.headers
          ..set('x-hwid', deviceId)
          ..set('x-device-os', deviceOs)
          ..set('x-ver-os', '14')
          ..set('x-device-model', 'AVET');
      }
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await _readBounded(res);
      if (res.statusCode >= 300) return null;
      return (body: body, servers: Links.parseSubscription(body));
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// A random id for this install (hex, 32 characters).
  static String newDeviceId() => List.generate(
    32,
    (_) => Random.secure().nextInt(16).toRadixString(16),
  ).join();
}

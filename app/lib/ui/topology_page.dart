import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show PathMetric;

import 'package:avet/data/app_names.dart';
import 'package:avet/data/country_names.dart';
import 'package:avet/data/flows.dart';
import 'package:avet/data/server_name.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/app_icon.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/pixel_flag.dart';
import 'package:avet/ui/slow_clock.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the traffic goes: the lines (app, site, server) as they move now.
class TopologyPage extends ConsumerStatefulWidget {
  const TopologyPage({super.key});

  @override
  ConsumerState<TopologyPage> createState() => _TopologyPageState();
}

class _TopologyPageState extends ConsumerState<TopologyPage> {
  bool _byTraffic = true;

  @override
  Widget build(BuildContext context) {
    if (TickerMode.of(context)) {
      ref.watch(
        engineProvider.select(
          (e) => (e.on, e.rev, e.homeCountry, e.rules.style),
        ),
      );
    }
    final s = ref.read(engineProvider);
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageTitle('Топология'),
            SegmentedChoice(
              height: 36,
              labels: const ['Соединения', 'Трафик'],
              icons: const [Icons.link_rounded, Icons.donut_large_rounded],
              selected: _byTraffic ? 1 : 0,
              onChanged: (i) => setState(() => _byTraffic = i == 1),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Paper(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: !s.on
                    ? Center(
                        child: Text(
                          'Включите VPN',
                          style: mono(context, 14, colour: Palette.soft(dark)),
                        ),
                      )
                    : _FlowPicture(
                        flows: engine.flows,
                        byTraffic: _byTraffic,
                        rev: s.rev,
                        home: s.homeCountry,
                      ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

/// The picture of the lines: the apps at the left, matte site capsules in the middle, the destinations at the right,
/// connected by calm parallel cubic S-curves. Idle threads stay quiet monochrome while live/selected routes light up in
/// the theme accent with crisp tapered comets gliding cleanly from app -> site -> destination.
class _FlowPicture extends StatefulWidget {
  const _FlowPicture({
    required this.flows,
    required this.byTraffic,
    required this.rev,
    required this.home,
  });

  /// the country the phone is in (what goes direct is shown as that country)
  final String home;
  final FlowTracker flows;
  final bool byTraffic;
  final int rev;

  @override
  State<_FlowPicture> createState() => _FlowPictureState();
}

/// A tap on the picture: an app, a site, a server (kind 0, 1, 2; [key] its name), or one line (kind 3; [key] a FlowKey).
typedef _Pick = ({int kind, Object key});

/// Where the apps, site capsules, and servers stand, with smart destination-river ordering to minimize curve crossings.
class _Layout {
  _Layout(this.lines, this.size, {required this.byTraffic}) {
    int weightOf(FlowLine f) => byTraffic ? f.bytes : f.open;

    // 1) Order destination servers by total weight descending (tie-break 'direct' first).
    final serverWeight = <String, int>{};
    for (final f in lines) {
      serverWeight[f.key.server] =
          (serverWeight[f.key.server] ?? 0) + weightOf(f);
    }
    servers.addAll(serverWeight.keys);
    servers.sort((a, b) {
      final wc = (serverWeight[b] ?? 0).compareTo(serverWeight[a] ?? 0);
      if (wc != 0) return wc;
      if (a == 'direct') return -1;
      if (b == 'direct') return 1;
      return a.compareTo(b);
    });

    // 2) For each site, find primary server & primary app (by max flow weight), plus total weight.
    final siteServerW = <String, Map<String, int>>{};
    final siteAppW = <String, Map<String, int>>{};
    final siteTotalW = <String, int>{};
    for (final f in lines) {
      final w = weightOf(f);
      siteTotalW[f.key.host] = (siteTotalW[f.key.host] ?? 0) + w;
      final sm = siteServerW.putIfAbsent(f.key.host, () => <String, int>{});
      sm[f.key.server] = (sm[f.key.server] ?? 0) + w;
      final am = siteAppW.putIfAbsent(f.key.host, () => <String, int>{});
      am[f.key.app] = (am[f.key.app] ?? 0) + w;
    }

    String primaryKey(Map<String, int> m) {
      var best = m.keys.first;
      var bestW = m[best]!;
      for (final e in m.entries) {
        if (e.value > bestW) {
          best = e.key;
          bestW = e.value;
        }
      }
      return best;
    }

    final siteByServer = <String, List<String>>{
      for (final s in servers) s: <String>[],
    };
    final sitePrimaryApp = <String, String>{};
    for (final host in siteTotalW.keys) {
      final srv = primaryKey(siteServerW[host]!);
      sitePrimaryApp[host] = primaryKey(siteAppW[host]!);
      siteByServer[srv]!.add(host);
    }

    // Group sites by server river; within each server river, cluster by primary app (heaviest app cluster first).
    for (final srv in servers) {
      final hosts = siteByServer[srv]!;
      final appMaxW = <String, int>{};
      for (final h in hosts) {
        final a = sitePrimaryApp[h]!;
        final w = siteTotalW[h] ?? 0;
        if (w > (appMaxW[a] ?? -1)) appMaxW[a] = w;
      }
      hosts.sort((a, b) {
        final aa = sitePrimaryApp[a]!;
        final ab = sitePrimaryApp[b]!;
        if (aa != ab) {
          final ac = (appMaxW[ab] ?? 0).compareTo(appMaxW[aa] ?? 0);
          if (ac != 0) return ac;
          return aa.compareTo(ab);
        }
        final wc = (siteTotalW[b] ?? 0).compareTo(siteTotalW[a] ?? 0);
        if (wc != 0) return wc;
        return a.compareTo(b);
      });
      sites.addAll(hosts);
    }

    final siteIndex = <String, int>{
      for (final (i, h) in sites.indexed) h: i,
    };

    // 3) Order apps by barycenter (average index of connected sites) to untangle left-hand crossings.
    final appWeight = <String, int>{};
    final appSiteSum = <String, double>{};
    final appSiteCnt = <String, int>{};
    for (final f in lines) {
      appWeight[f.key.app] = (appWeight[f.key.app] ?? 0) + weightOf(f);
      final si = siteIndex[f.key.host] ?? 0;
      appSiteSum[f.key.app] = (appSiteSum[f.key.app] ?? 0.0) + si;
      appSiteCnt[f.key.app] = (appSiteCnt[f.key.app] ?? 0) + 1;
    }
    apps.addAll(appWeight.keys);
    apps.sort((a, b) {
      final ba = (appSiteSum[a] ?? 0.0) / math.max(1, appSiteCnt[a] ?? 1);
      final bb = (appSiteSum[b] ?? 0.0) / math.max(1, appSiteCnt[b] ?? 1);
      final bc = ba.compareTo(bb);
      if (bc != 0) return bc;
      final wc = (appWeight[b] ?? 0).compareTo(appWeight[a] ?? 0);
      if (wc != 0) return wc;
      return a.compareTo(b);
    });

    // 4) Symmetrical column geometry with generous curve channels on both sides.
    siteRowH = math.min(62.0, size.height / math.max(1, sites.length));
    appRowH = math.min(64.0, size.height / math.max(1, apps.length));
    iconSize = math.min(38.0, (appRowH - 6.0).clamp(22.0, 38.0));
    flagSize = math.min(
      38.0,
      ((size.height / math.max(1, servers.length)) - 8.0).clamp(22.0, 38.0),
    );
    appCx = 2.0 + iconSize / 2;
    flagCx = size.width - 2.0 - flagSize / 2;
    leftAnchorX = appCx + iconSize / 2 + 4.0;
    rightAnchorX = flagCx - flagSize / 2 - 4.0;

    final innerSpan = math.max(80.0, rightAnchorX - leftAnchorX);
    pillW = math.min(
      (innerSpan * 0.56).clamp(108.0, 260.0),
      math.max(68.0, innerSpan - 44.0),
    );
    pillLeft = leftAnchorX + (innerSpan - pillW) / 2;
    pillRight = pillLeft + pillW;
    pillH = (siteRowH - (siteRowH < 36.0 ? 6.0 : 8.0)).clamp(22.0, 48.0);

    // 5) Vertical alignment for destination flags: start at river mean siteY across unique hosts, relax to avoid overlap.
    final minY = flagSize / 2 + 2.0;
    final maxY = math.max(minY, size.height - flagSize / 2 - 2.0);
    final rawServerY = <double>[];
    for (final srv in servers) {
      final uniqueHosts = <String>{
        for (final f in lines)
          if (f.key.server == srv) f.key.host,
      };
      if (uniqueHosts.isEmpty) {
        rawServerY.add(size.height / 2);
      } else {
        var sum = 0.0;
        for (final h in uniqueHosts) {
          sum += siteY(siteIndex[h] ?? 0);
        }
        rawServerY.add((sum / uniqueHosts.length).clamp(minY, maxY));
      }
    }

    final nSrv = servers.length;
    final order = List<int>.generate(nSrv, (i) => i)
      ..sort((a, b) => rawServerY[a].compareTo(rawServerY[b]));
    final minGap = math.min(
      flagSize + 14.0,
      size.height / math.max(1, nSrv),
    );
    final placed = List<double>.filled(nSrv, size.height / 2);
    for (var k = 0; k < nSrv; k++) {
      final idx = order[k];
      var y = rawServerY[idx];
      if (k > 0) {
        final prevY = placed[order[k - 1]];
        if (y < prevY + minGap) y = prevY + minGap;
      }
      placed[idx] = y;
    }
    if (nSrv > 0 && placed[order.last] > maxY) {
      placed[order.last] = maxY;
      for (var k = nSrv - 2; k >= 0; k--) {
        final idx = order[k];
        final nextY = placed[order[k + 1]];
        if (placed[idx] > nextY - minGap) {
          placed[idx] = nextY - minGap;
        }
      }
    }
    for (var i = 0; i < nSrv; i++) {
      _serverYs.add(placed[i].clamp(minY, maxY));
    }

    // 6) Distribute vertical attachment ports across unique connected hosts so curves never duplicate or pile up.
    final appHosts = <String, Set<String>>{
      for (final a in apps) a: <String>{},
    };
    final srvHosts = <String, Set<String>>{
      for (final s in servers) s: <String>{},
    };
    for (final f in lines) {
      appHosts[f.key.app]?.add(f.key.host);
      srvHosts[f.key.server]?.add(f.key.host);
    }

    for (final (i, app) in apps.indexed) {
      final uniqueHosts = appHosts[app]!.toList()
        ..sort((a, b) => (siteIndex[a] ?? 0).compareTo(siteIndex[b] ?? 0));
      final spread = math.min(18.0, iconSize * 0.48);
      final ports = _distributedPorts(uniqueHosts.length, appY(i), spread, 6.5);
      for (var k = 0; k < uniqueHosts.length; k++) {
        _appPortY[(app, uniqueHosts[k])] = ports[k];
      }
    }

    for (final (i, srv) in servers.indexed) {
      final uniqueHosts = srvHosts[srv]!.toList()
        ..sort((a, b) => (siteIndex[a] ?? 0).compareTo(siteIndex[b] ?? 0));
      final spread = math.min(22.0, flagSize * 0.56);
      final ports = _distributedPorts(
        uniqueHosts.length,
        serverY(i),
        spread,
        7.0,
      );
      for (var k = 0; k < uniqueHosts.length; k++) {
        _serverPortY[(uniqueHosts[k], srv)] = ports[k];
      }
    }

    // Precompute index lookup for fast curve generation.
    for (final (i, h) in sites.indexed) {
      _siteIndex[h] = i;
    }
    for (final (i, a) in apps.indexed) {
      _appIndex[a] = i;
    }
    for (final (i, s) in servers.indexed) {
      _serverIndex[s] = i;
    }
  }

  final List<FlowLine> lines;
  final Size size;
  final bool byTraffic;
  final apps = <String>[];
  final sites = <String>[];
  final servers = <String>[];
  final _serverYs = <double>[];
  final _appPortY = <(String, String), double>{};
  final _serverPortY = <(String, String), double>{};
  final _siteIndex = <String, int>{};
  final _appIndex = <String, int>{};
  final _serverIndex = <String, int>{};

  late final double siteRowH;
  late final double appRowH;
  late final double iconSize;
  late final double flagSize;
  late final double appCx;
  late final double flagCx;
  late final double leftAnchorX;
  late final double rightAnchorX;
  late final double pillW;
  late final double pillH;
  late final double pillLeft;
  late final double pillRight;

  static List<double> _distributedPorts(
    int count,
    double centerY,
    double maxSpread,
    double maxStep,
  ) {
    if (count <= 1) return [centerY];
    final step = math.min(maxStep, maxSpread / math.max(1, count - 1));
    final start = centerY - step * (count - 1) / 2;
    return [for (var i = 0; i < count; i++) start + i * step];
  }

  double appY(int i) =>
      (size.height - appRowH * apps.length) / 2 + appRowH * i + appRowH / 2;

  double siteY(int i) =>
      (size.height - siteRowH * sites.length) / 2 + siteRowH * i + siteRowH / 2;

  double serverY(int i) => _serverYs[i];

  Path first(FlowLine f) {
    final x0 = leftAnchorX;
    final y0 =
        _appPortY[(f.key.app, f.key.host)] ?? appY(_appIndex[f.key.app] ?? 0);
    final x1 = pillLeft;
    final y1 = siteY(_siteIndex[f.key.host] ?? 0);
    return _cubic(x0, y0, x1, y1);
  }

  Path second(FlowLine f) {
    final x0 = pillRight;
    final y0 = siteY(_siteIndex[f.key.host] ?? 0);
    final x1 = rightAnchorX;
    final y1 =
        _serverPortY[(f.key.host, f.key.server)] ??
        serverY(_serverIndex[f.key.server] ?? 0);
    return _cubic(x0, y0, x1, y1);
  }

  static Path _cubic(double x0, double y0, double x1, double y1) {
    final dx = (x1 - x0) * 0.52;
    return Path()
      ..moveTo(x0, y0)
      ..cubicTo(x0 + dx, y0, x1 - dx, y1, x1, y1);
  }

  /// What a tap at [at] hit: an app, a site capsule, a server flag, or the nearest curve within reach; null: nothing.
  _Pick? hit(Offset at) {
    if (at.dx <= leftAnchorX + 4) {
      var bestI = -1;
      var bestD = appRowH / 2 + 4;
      for (var i = 0; i < apps.length; i++) {
        final d = (at.dy - appY(i)).abs();
        if (d < bestD) {
          bestD = d;
          bestI = i;
        }
      }
      if (bestI >= 0) return (kind: 0, key: apps[bestI]);
    } else if (at.dx >= rightAnchorX - 4) {
      var bestI = -1;
      var bestD = math.max(flagSize / 2 + 10.0, 26.0);
      for (var i = 0; i < servers.length; i++) {
        final d = (at.dy - serverY(i)).abs();
        if (d < bestD) {
          bestD = d;
          bestI = i;
        }
      }
      if (bestI >= 0) return (kind: 2, key: servers[bestI]);
    } else if (at.dx >= pillLeft - 4 && at.dx <= pillRight + 4) {
      var bestI = -1;
      var bestD = siteRowH / 2 + 2;
      for (var i = 0; i < sites.length; i++) {
        final d = (at.dy - siteY(i)).abs();
        if (d < bestD) {
          bestD = d;
          bestI = i;
        }
      }
      if (bestI >= 0) return (kind: 1, key: sites[bestI]);
    }
    FlowLine? best;
    var bestD = 16.0;
    for (final f in lines) {
      for (final path in [first(f), second(f)]) {
        final metrics = path.computeMetrics().iterator;
        if (!metrics.moveNext()) continue;
        final m = metrics.current;
        for (var d = 0.0; d <= m.length; d += 6) {
          final p = m.getTangentForOffset(d)?.position;
          if (p == null) continue;
          final dist = (p - at).distance;
          if (dist < bestD) {
            bestD = dist;
            best = f;
          }
        }
      }
    }
    return best == null ? null : (kind: 3, key: best.key);
  }
}

bool _matches(_Pick? sel, FlowKey k) {
  if (sel == null) return true;
  return switch (sel.kind) {
    0 => k.app == sel.key,
    1 => k.host == sel.key,
    2 => k.server == sel.key,
    _ => k == sel.key,
  };
}

class _FlowPictureState extends State<_FlowPicture> {
  /// The comets gliding along live lines: shared 20 Hz timer, stopped when off-tab or when no live lines are shown.
  late final SlowClock _run = SlowClock(const Duration(milliseconds: 2400));
  bool _tickerVisible = false;

  /// What the last tap picked (an app, a site, a server or one connection): its route stays lit, the others fade.
  _Pick? _sel;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerVisible = TickerMode.of(context);
    if (!_tickerVisible) {
      _run.stop();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final rawAccent = Palette.mark(dark);
    final accent = (Palette.style == 4 && SoftTokens.m3)
        ? SoftTokens.accentTint(dark, rawAccent)
        : rawAccent;
    final now = DateTime.now();
    // the lines that are open, or moved something in the last ten minutes (and at least 20 KB), the biggest first
    final lines =
        widget.flows.flows.values
            .where(
              (f) =>
                  f.open > 0 ||
                  (f.bytes >= 20 * 1024 &&
                      now.difference(f.lastMoved) <
                          const Duration(minutes: 10)),
            )
            .toList()
          ..sort((a, b) {
            final wa = widget.byTraffic ? a.bytes : a.open;
            final wb = widget.byTraffic ? b.bytes : b.open;
            return wb.compareTo(wa);
          });
    final shown = lines.take(8).toList();
    final sel = _sel;
    final hasLive =
        shown.isNotEmpty && shown.any((f) => f.open > 0 && _matches(sel, f.key));
    if (_tickerVisible && hasLive && !reduceMotionNow) {
      _run.start();
    } else {
      _run.stop();
    }

    if (shown.isEmpty) {
      return Center(
        child: Text(
          'СЕЙЧАС НЕТ ОТКРЫТЫХ СОЕДИНЕНИЙ',
          textAlign: TextAlign.center,
          style: mono(context, 12, colour: Palette.soft(dark), spacing: 1.6),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'ПОТОКИ СЕЙЧАС',
              style: mono(
                context,
                11,
                colour: Palette.soft(dark),
                spacing: 2.4,
              ),
            ),
            const Spacer(),
            if (Palette.style == 4)
              SoftLiveLed(
                active: hasLive,
                color: accent,
                size: 7,
              )
            else
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
            const SizedBox(width: 6),
            Text(
              'открыты',
              style: mono(context, 11, colour: Palette.soft(dark)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                'ПРИЛОЖЕНИЯ',
                style: mono(
                  context,
                  11,
                  colour: Palette.soft(dark),
                  spacing: 1.6,
                ),
              ),
            ),
            Text(
              'САЙТЫ',
              style: mono(
                context,
                11,
                colour: Palette.soft(dark),
                spacing: 1.6,
              ),
            ),
            Expanded(
              child: Text(
                'КУДА',
                textAlign: TextAlign.right,
                style: mono(
                  context,
                  11,
                  colour: Palette.soft(dark),
                  spacing: 1.6,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final lay = _Layout(
                shown,
                box.biggest,
                byTraffic: widget.byTraffic,
              );
              Widget dim(bool on, Widget child) => AnimatedOpacity(
                duration: reduceMotionNow
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                opacity: on ? 1 : .3,
                child: child,
              );
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final h = lay.hit(d.localPosition);
                  if (h != null && hapticsNow && !reduceMotionNow) {
                    unawaited(HapticFeedback.selectionClick());
                  }
                  // a tap lights what it hit (and its data come up over the picture); the same again, or the empty room, lets go
                  setState(() => _sel = h == null || h == _sel ? null : h);
                },
                child: Stack(
                  children: [
                    // Static curves & squircle capsules: repainted only when flows/selection/size change.
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _FlowPainter(
                            lay: lay,
                            dark: dark,
                            accent: accent,
                            byTraffic: widget.byTraffic,
                            sel: sel,
                          ),
                        ),
                      ),
                    ),
                    // Tapered comets gliding along live curves on their own repaint layer.
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _FlowDots(
                            lay: lay,
                            sel: sel,
                            dark: dark,
                            accent: accent,
                            clock: _run,
                          ),
                        ),
                      ),
                    ),
                    for (final (i, app) in lay.apps.indexed)
                      Positioned(
                        key: ValueKey('app:$app'),
                        left: lay.appCx - lay.iconSize / 2,
                        top: lay.appY(i) - lay.iconSize / 2,
                        child: dim(
                          sel == null ||
                              shown.any(
                                (f) => f.key.app == app && _matches(sel, f.key),
                              ),
                          AppIcon(app, size: lay.iconSize),
                        ),
                      ),
                    for (final (i, server) in lay.servers.indexed)
                      Positioned(
                        key: ValueKey('srv:$server'),
                        left: lay.flagCx - lay.flagSize / 2,
                        top: lay.serverY(i) - lay.flagSize / 2,
                        width: lay.flagSize,
                        height: lay.flagSize,
                        child: dim(
                          sel == null ||
                              shown.any(
                                (f) =>
                                    f.key.server == server &&
                                    _matches(sel, f.key),
                              ),
                          Center(
                            child: server == 'direct'
                                ? (widget.home.isEmpty
                                      ? Semantics(
                                          label: 'Напрямую',
                                          child: Container(
                                            width: lay.flagSize,
                                            height: lay.flagSize * 0.72,
                                            decoration: BoxDecoration(
                                              color: Palette.soft(
                                                dark,
                                              ).withValues(alpha: .18),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Icon(
                                              Icons.north_east_rounded,
                                              size: lay.flagSize * 0.52,
                                              color: Palette.ink(dark),
                                            ),
                                          ),
                                        )
                                      : (Palette.style == 4
                                            ? SoftFlagMedallion(
                                                flag: isoFlag(widget.home),
                                                size: lay.flagSize,
                                              )
                                            : flagMark(
                                                isoFlag(widget.home),
                                                width: lay.flagSize,
                                              )))
                                : (Palette.style == 4
                                      ? SoftFlagMedallion(
                                          flag: ServerName.of(server).flag,
                                          size: lay.flagSize,
                                        )
                                      : flagMark(
                                          ServerName.of(server).flag,
                                          width: lay.flagSize,
                                        )),
                          ),
                        ),
                      ),
                    // the data of the pick, over the picture: higher than a sheet at the bottom of the screen, and seen through
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: AnimatedSwitcher(
                        duration: reduceMotionNow
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        switchInCurve: const Cubic(0.22, 1.0, 0.36, 1.0),
                        switchOutCurve: const Cubic(0.4, 0, 1, 1),
                        layoutBuilder: (currentChild, previousChildren) => Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            ...previousChildren,
                            ?currentChild,
                          ],
                        ),
                        transitionBuilder: (child, animation) {
                          if (reduceMotionNow) return child;
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.14),
                                end: Offset.zero,
                              ).animate(animation),
                              child: ScaleTransition(
                                scale: Tween<double>(
                                  begin: 0.96,
                                  end: 1.0,
                                ).animate(animation),
                                alignment: Alignment.bottomCenter,
                                child: child,
                              ),
                            ),
                          );
                        },
                        child: sel == null
                            ? const SizedBox.shrink(key: ValueKey('empty'))
                            : _RoutePanel(
                                key: ValueKey('${sel.kind}:${sel.key}'),
                                flows: widget.flows,
                                sel: sel,
                                home: widget.home,
                                onClose: () => setState(() => _sel = null),
                              ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The data of a pick as a panel of glass over the picture: what it moved, its share, and the routes it is made of (app,
/// site, server), the biggest first. The picture under it shows the same route lit.
class _RoutePanel extends StatelessWidget {
  const _RoutePanel({
    super.key,
    required this.flows,
    required this.sel,
    required this.home,
    required this.onClose,
  });

  final FlowTracker flows;
  final _Pick sel;
  final String home;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final soft = Palette.soft(dark);
    String serverName(String t) => t == 'direct'
        ? (home.isEmpty ? 'Напрямую' : countryNamesRu[home] ?? home)
        : ServerName.of(t).label;
    final routes =
        flows.flows.values.where((f) => _matches(sel, f.key)).toList()
          ..sort((a, b) => b.bytes.compareTo(a.bytes));
    final panelBody = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _Details(
                flows: flows,
                sel: sel,
                home: home,
                framed: false,
              ),
            ),
            IconButton(
              onPressed: onClose,
              icon: Icon(Icons.close_rounded, color: soft, size: 20),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        if (routes.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'МАРШРУТЫ',
            style: mono(context, 11, colour: soft, spacing: 2),
          ),
          const SizedBox(height: 4),
          for (final f in routes.take(3))
            Padding(
              padding: const EdgeInsets.only(top: 5, right: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: AppIcon(f.key.app, size: 20),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.key.host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono(context, 11),
                        ),
                        Text(
                          '→ ${serverName(f.key.server)} · ${formatRouteRule(f.rule, direct: f.key.server == 'direct', server: f.key.server)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono(context, 11, colour: soft),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    bytesText(f.bytes),
                    style: mono(context, 11, colour: soft),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Palette.style == 4
          ? SoftRaised(
              radius: 26,
              strong: true,
              color: SoftTokens.slab(dark),
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 10),
              child: panelBody,
            )
          : ClipPath(
              clipper: ShapeBorderClipper(
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 8, 4, 10),
                  decoration: squircleDeco(
                    color: (dark
                            ? const Color(0xFF16161A)
                            : const Color(0xFFF7F9FA))
                        .withValues(alpha: dark ? .62 : .7),
                    radius: 26,
                    side: BorderSide(color: ink.withValues(alpha: .18)),
                  ),
                  child: panelBody,
                ),
              ),
            ),
    );
  }
}

/// What a pick moved: the amount, its share of the session, the connections, and what it is made of.
class _Details extends StatelessWidget {
  const _Details({
    required this.flows,
    required this.sel,
    required this.home,
    this.framed = true,
  });

  /// on a plate of its own (false: bare, on the glass panel)
  final bool framed;
  final String home;
  final FlowTracker flows;
  final _Pick sel;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final soft = Palette.soft(dark);
    final all = flows.flows.values.toList();
    final mine = all.where((f) => _matches(sel, f.key)).toList();
    final bytes = mine.fold<int>(0, (n, f) => n + f.bytes);
    final total = all.fold<int>(0, (n, f) => n + f.bytes);
    final open = mine.fold<int>(0, (n, f) => n + f.open);
    final conns = mine.fold<int>(0, (n, f) => n + f.connections);
    final share = total == 0 ? 0 : (bytes * 100 / total).round();
    String serverName(String t) => t == 'direct'
        ? (home.isEmpty ? 'Напрямую' : countryNamesRu[home] ?? home)
        : ServerName.of(t).label;
    final title = switch (sel.kind) {
      0 => AppNames.label('${sel.key}'),
      1 => '${sel.key}',
      2 => serverName('${sel.key}'),
      _ =>
        '${AppNames.label((sel.key as FlowKey).app)} → ${(sel.key as FlowKey).host}',
    };
    List<String> top(String Function(FlowLine) by) {
      final m = <String, int>{};
      for (final f in mine) {
        m[by(f)] = (m[by(f)] ?? 0) + f.bytes;
      }
      final list = m.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return [for (final e in list.take(3)) '${e.key} ${bytesText(e.value)}'];
    }

    final sections = <(String, List<String>)>[
      if (sel.kind != 0) ('Приложения', top((f) => AppNames.label(f.key.app))),
      if (sel.kind != 1) ('Сайты', top((f) => f.key.host)),
      if (sel.kind != 2) ('Серверы', top((f) => serverName(f.key.server))),
    ];
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono(context, 14, weight: FontWeight.w800),
              ),
            ),
            Text(
              bytesText(bytes),
              style: mono(
                context,
                14,
                weight: FontWeight.w800,
                colour: (Palette.style == 4 && SoftTokens.m3)
                    ? SoftTokens.accentTint(dark, Palette.mark(dark))
                    : Palette.mark(dark),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '$share% сессии · соединений: $conns · открыто: $open',
          style: mono(context, 11, colour: soft),
        ),
        // (on the panel the routes below say it all)
        for (final (name, rows) in sections)
          if (framed && rows.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '$name: ${rows.join(' · ')}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: mono(context, 11),
            ),
          ],
      ],
    );
    if (!framed) return content;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: squircleDeco(
        color: ink.withValues(alpha: .06),
        radius: 18,
        side: BorderSide(color: ink.withValues(alpha: .28)),
      ),
      child: content,
    );
  }
}

class _FlowPainter extends CustomPainter {
  _FlowPainter({
    required this.lay,
    required this.dark,
    required this.accent,
    required this.byTraffic,
    required this.sel,
  });

  final _Layout lay;
  final bool dark;
  final Color accent;
  final bool byTraffic;
  final _Pick? sel;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Palette.ink(dark);
    final soft = Palette.soft(dark);
    final softLook = Palette.style == 4;

    bool isHighlighted(FlowLine f) {
      final on = _matches(sel, f.key);
      return sel != null ? on : f.open > 0;
    }

    // 1) Draw calm monochrome idle threads first, then highlighted/live accent threads on top.
    final idlePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: sel != null ? .06 : (dark ? .16 : .18));
    final haloPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.4
      ..strokeCap = StrokeCap.round
      ..color = accent.withValues(alpha: dark ? .22 : .16);
    final livePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..color = accent.withValues(alpha: .94);

    // Deduplicate left (app, host) and right (host, server) segments so shared nodes draw single crisp curves.
    final leftSegs = <(String, String), ({Path path, bool highlighted})>{};
    final rightSegs = <(String, String), ({Path path, bool highlighted})>{};
    for (final f in lay.lines) {
      final hi = isHighlighted(f);
      final lk = (f.key.app, f.key.host);
      final prevL = leftSegs[lk];
      leftSegs[lk] = (
        path: prevL?.path ?? lay.first(f),
        highlighted: (prevL?.highlighted ?? false) || hi,
      );
      final rk = (f.key.host, f.key.server);
      final prevR = rightSegs[rk];
      rightSegs[rk] = (
        path: prevR?.path ?? lay.second(f),
        highlighted: (prevR?.highlighted ?? false) || hi,
      );
    }

    for (final seg in leftSegs.values) {
      if (!seg.highlighted) canvas.drawPath(seg.path, idlePaint);
    }
    for (final seg in rightSegs.values) {
      if (!seg.highlighted) canvas.drawPath(seg.path, idlePaint);
    }
    for (final seg in leftSegs.values) {
      if (seg.highlighted) {
        canvas.drawPath(seg.path, haloPaint);
        canvas.drawPath(seg.path, livePaint);
      }
    }
    for (final seg in rightSegs.values) {
      if (seg.highlighted) {
        canvas.drawPath(seg.path, haloPaint);
        canvas.drawPath(seg.path, livePaint);
      }
    }

    // 2) Draw matte squircle site capsules over thread endpoints so no line ever crosses text.
    final fontName = softLook
        ? 'Manrope'
        : Palette.textFonts[Palette.textFont].$1;
    final fontScale = softLook ? 1.0 : Palette.textFonts[Palette.textFont].$3;
    final compact = lay.pillH < 36.0;
    final domainFontSize = (compact ? 9.5 : 10.6) * fontScale;
    final figureFontSize = (compact ? 8.8 : 9.6) * fontScale;
    final cornerRadius = (lay.pillH * 0.28).clamp(8.0, 13.0);
    final textLeft = lay.pillLeft + (compact ? 16.0 : 19.0);
    final textMaxW = math.max(24.0, lay.pillRight - 8.0 - textLeft);

    TextPainter buildText(
      String text,
      double fontSize,
      Color color,
      FontWeight weight,
    ) {
      return TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: fontName,
            fontSize: fontSize,
            color: color,
            fontWeight: softLook ? weight : weighedText(weight),
            letterSpacing: softLook ? -0.1 : null,
            height: 1.12,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: textMaxW);
    }

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: dark ? .24 : .06);

    for (final (i, site) in lay.sites.indexed) {
      final sy = lay.siteY(i);
      final siteFlows = lay.lines.where((f) => f.key.host == site).toList();
      final on = sel == null || siteFlows.any((f) => _matches(sel, f.key));
      final hasLive = siteFlows.any((f) => f.open > 0);
      final highlighted = sel != null ? on : hasLive;

      final totalBytes = siteFlows.fold<int>(0, (n, f) => n + f.bytes);
      final totalOpen = siteFlows.fold<int>(0, (n, f) => n + f.open);

      final rect = Rect.fromLTWH(
        lay.pillLeft,
        sy - lay.pillH / 2,
        lay.pillW,
        lay.pillH,
      );
      final rse = RSuperellipse.fromRectAndRadius(
        rect,
        Radius.circular(cornerRadius),
      );
      final shadowRse = RSuperellipse.fromRectAndRadius(
        rect.shift(const Offset(0, 1.5)),
        Radius.circular(cornerRadius),
      );

      final alphaMul = on ? 1.0 : 0.45;
      if (on) {
        canvas.drawRSuperellipse(shadowRse, shadowPaint);
      }

      final (baseFill, litFill, idleBorderAlpha) = switch (Palette.style) {
        4 => (
          dark ? const Color(0xFF1C1B1A) : const Color(0xFFF3F1ED),
          dark
              ? Color.lerp(const Color(0xFF282524), accent, 0.10)!
              : Color.lerp(Colors.white, accent, 0.06)!,
          dark ? .09 : .10,
        ),
        3 => (
          dark ? const Color(0xFF161922) : const Color(0xFFF4F6FB),
          dark
              ? Color.lerp(const Color(0xFF1D2230), accent, 0.10)!
              : Color.lerp(Colors.white, accent, 0.06)!,
          dark ? .12 : .11,
        ),
        2 => (
          dark ? const Color(0xFF1E1E22) : Colors.white,
          dark
              ? Color.lerp(const Color(0xFF242429), accent, 0.09)!
              : Color.lerp(Colors.white, accent, 0.05)!,
          dark ? .14 : .14,
        ),
        1 => (
          dark
              ? Color.alphaBlend(
                  accent.withValues(alpha: .04),
                  const Color(0xFF1C1C1F),
                )
              : Color.alphaBlend(accent.withValues(alpha: .04), Colors.white),
          dark
              ? Color.alphaBlend(
                  accent.withValues(alpha: .10),
                  const Color(0xFF1C1C1F),
                )
              : Color.alphaBlend(accent.withValues(alpha: .10), Colors.white),
          dark ? .10 : .08,
        ),
        _ => (
          Palette.plate(dark),
          dark
              ? Color.lerp(Palette.plate(true), accent, 0.10)!
              : Color.lerp(Palette.plate(false), accent, 0.06)!,
          dark ? .18 : .18,
        ),
      };
      final fillColor = (highlighted ? litFill : baseFill).withValues(
        alpha: alphaMul,
      );
      canvas.drawRSuperellipse(rse, Paint()..color = fillColor);

      final borderColor = highlighted
          ? accent.withValues(alpha: (dark ? .62 : .52) * alphaMul)
          : ink.withValues(alpha: idleBorderAlpha * alphaMul);
      canvas.drawRSuperellipse(
        rse,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = highlighted ? 1.2 : 0.9
          ..color = borderColor,
      );

      // Left status dot inside capsule
      final dotCenter = Offset(lay.pillLeft + (compact ? 9.0 : 10.5), sy);
      if (highlighted) {
        canvas.drawCircle(
          dotCenter,
          compact ? 4.4 : 5.4,
          Paint()..color = accent.withValues(alpha: .22 * alphaMul),
        );
        canvas.drawCircle(
          dotCenter,
          compact ? 2.3 : 2.8,
          Paint()..color = accent.withValues(alpha: alphaMul),
        );
      } else {
        canvas.drawCircle(
          dotCenter,
          compact ? 1.8 : 2.1,
          Paint()..color = soft.withValues(alpha: on ? .65 : .22),
        );
      }

      // Domain & traffic/count neatly stacked inside capsule
      final nameCol = (highlighted ? ink : ink.withValues(alpha: .90))
          .withValues(alpha: on ? (highlighted ? 1.0 : .90) : .32);
      final figureCol = highlighted
          ? (dark ? Color.lerp(accent, ink, 0.25)! : accent).withValues(
              alpha: alphaMul,
            )
          : soft.withValues(alpha: on ? 1.0 : .32);
      final name = buildText(site, domainFontSize, nameCol, FontWeight.w600);
      final figure = buildText(
        byTraffic ? bytesText(totalBytes) : '$totalOpen шт',
        figureFontSize,
        figureCol,
        FontWeight.w500,
      );

      final gap = compact ? 0.5 : 1.5;
      final totalTextH = name.height + gap + figure.height;
      final textTop = sy - totalTextH / 2;
      name.paint(canvas, Offset(textLeft, textTop));
      figure.paint(canvas, Offset(textLeft, textTop + name.height + gap));
      name.dispose();
      figure.dispose();
    }
  }

  @override
  bool shouldRepaint(_FlowPainter old) {
    if (old.dark != dark ||
        old.accent != accent ||
        old.byTraffic != byTraffic ||
        old.sel != sel ||
        old.lay.size != lay.size ||
        old.lay.lines.length != lay.lines.length ||
        old.lay.apps.length != lay.apps.length ||
        old.lay.sites.length != lay.sites.length ||
        old.lay.servers.length != lay.servers.length) {
      return true;
    }
    for (var i = 0; i < lay.apps.length; i++) {
      if (old.lay.apps[i] != lay.apps[i]) return true;
    }
    for (var i = 0; i < lay.sites.length; i++) {
      if (old.lay.sites[i] != lay.sites[i]) return true;
    }
    for (var i = 0; i < lay.servers.length; i++) {
      if (old.lay.servers[i] != lay.servers[i]) return true;
    }
    for (var i = 0; i < lay.lines.length; i++) {
      final a = old.lay.lines[i];
      final b = lay.lines[i];
      if (a.key != b.key ||
          (a.open > 0) != (b.open > 0) ||
          (byTraffic
              ? bytesText(a.bytes) != bytesText(b.bytes)
              : a.open != b.open)) {
        return true;
      }
    }
    return false;
  }
}

/// Sleek tapered comets gliding from app -> site capsule -> destination flag along live routes (zero muddy blobs).
class _FlowDots extends CustomPainter {
  _FlowDots({
    required this.lay,
    required this.sel,
    required this.dark,
    required this.accent,
    required this.clock,
  }) : super(repaint: clock) {
    var idx = 0;
    for (final f in lay.lines) {
      if (f.open <= 0 || !_matches(sel, f.key)) continue;
      final it1 = lay.first(f).computeMetrics().iterator;
      final it2 = lay.second(f).computeMetrics().iterator;
      if (it1.moveNext() && it2.moveNext()) {
        _tracks.add((it1.current, it2.current, (idx * 0.29) % 1.0));
        _liveKeys.add(f.key);
        idx++;
      }
    }
  }

  final _Layout lay;
  final _Pick? sel;
  final bool dark;
  final Color accent;
  final ValueListenable<double> clock;
  final _tracks = <(PathMetric, PathMetric, double)>[];
  final _liveKeys = <FlowKey>[];

  @override
  void paint(Canvas canvas, Size size) {
    if (reduceMotionNow || _tracks.isEmpty) return;
    final phase = clock.value;
    for (final (m1, m2, stagger) in _tracks) {
      final t = (phase + stagger) % 1.0;
      final metric = t < 0.5 ? m1 : m2;
      final u = t < 0.5 ? t * 2.0 : (t - 0.5) * 2.0;
      final len = metric.length;
      if (len <= 1.0) continue;

      // Smooth fade at start & end so comets glide silently in/out of icons, capsules, and flags.
      final fadeIn = (u / 0.08).clamp(0.0, 1.0);
      final fadeOut = ((1.0 - u) / 0.08).clamp(0.0, 1.0);
      final env = fadeIn * fadeOut;
      if (env <= 0.01) continue;

      final headDist = u * len;
      final tailTotal = len * 0.34;

      // 3-step tapered luminous tail
      const segs = [
        (0.0, 0.42, 0.16, 1.8),
        (0.42, 0.76, 0.44, 2.05),
        (0.76, 1.0, 0.86, 2.3),
      ];
      for (final (s0, s1, alpha, strokeW) in segs) {
        final d0 = (headDist - tailTotal * (1.0 - s0)).clamp(0.0, headDist);
        final d1 = (headDist - tailTotal * (1.0 - s1)).clamp(0.0, headDist);
        if (d1 - d0 <= 0.5) continue;
        final seg = metric.extractPath(d0, d1);
        canvas.drawPath(
          seg,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = strokeW
            ..color = accent.withValues(alpha: alpha * env),
        );
      }

      // Crisp pinpoint head
      final tangent = metric.getTangentForOffset(headDist);
      if (tangent != null) {
        final pos = tangent.position;
        canvas.drawCircle(
          pos,
          3.6,
          Paint()..color = accent.withValues(alpha: 0.26 * env),
        );
        canvas.drawCircle(
          pos,
          1.75,
          Paint()
            ..color = (dark ? const Color(0xFFFFF8F4) : accent).withValues(
              alpha: 0.96 * env,
            ),
        );
        canvas.drawCircle(
          pos,
          0.85,
          Paint()..color = Colors.white.withValues(alpha: 0.95 * env),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_FlowDots old) {
    if (old.dark != dark ||
        old.accent != accent ||
        old.sel != sel ||
        old.lay.size != lay.size ||
        old._liveKeys.length != _liveKeys.length ||
        old.lay.apps.length != lay.apps.length ||
        old.lay.sites.length != lay.sites.length ||
        old.lay.servers.length != lay.servers.length ||
        old.lay.lines.length != lay.lines.length) {
      return true;
    }
    for (var i = 0; i < _liveKeys.length; i++) {
      if (old._liveKeys[i] != _liveKeys[i]) return true;
    }
    for (var i = 0; i < lay.apps.length; i++) {
      if (old.lay.apps[i] != lay.apps[i]) return true;
    }
    for (var i = 0; i < lay.sites.length; i++) {
      if (old.lay.sites[i] != lay.sites[i]) return true;
    }
    for (var i = 0; i < lay.servers.length; i++) {
      if (old.lay.servers[i] != lay.servers[i]) return true;
    }
    for (var i = 0; i < lay.lines.length; i++) {
      final a = old.lay.lines[i];
      final b = lay.lines[i];
      if (a.key != b.key || (a.open > 0) != (b.open > 0)) return true;
    }
    return false;
  }
}

/// The flag emoji of a two-letter country code.
String isoFlag(String iso) => String.fromCharCodes([
  for (final c in iso.toUpperCase().codeUnits) 0x1F1E6 + c - 65,
]);

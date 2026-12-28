import 'dart:async';
import 'dart:io' show InternetAddressType, NetworkInterface;
import 'dart:math' as math;

import 'package:avet/config/config_builder.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/data/server_name.dart';
import 'package:avet/data/sub_name.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/dock_sheets.dart';
import 'package:avet/ui/home_page.dart' show gamesSaid;
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/pull_ping.dart';
import 'package:avet/ui/settings_page.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/toast.dart';
import 'package:avet/ui/widgets.dart';
import 'package:avet/ui/wordmark.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// «Фарфор» (Soft UI — style 4):
/// symmetrical 50 / 50 two-block architecture + floating dock on a solid uniform ground,
/// Manrope typography, tactile controls, bespoke SoftPingDisplay, and SoftPacketScale:
/// 1) Top Block (50%): Country + recessed flag frame + stepped 52dp bolt collar, reference-style
///    2-segment Авто | Выбрать switch + speed test tap + SoftPingDisplay, 24-capsule SoftPacketScale,
///    country dots, and recessed 3-stat trough (В сети · Стабильность · Активные);
/// 2) Bottom Block (50%): Calm open stage with stepped concentric SoftDial + matching 52dp
///    recessed 3-mode switch (Раздача · Суперлайт · Глобально). No user geolocation lookup or flows clutter.
class SoftHome extends ConsumerStatefulWidget {
  const SoftHome({super.key});

  @override
  ConsumerState<SoftHome> createState() => _SoftHomeState();
}

class _SoftHomeState extends ConsumerState<SoftHome> {
  String? _taken;
  DateTime? _takenAt;
  int _slideDir = 1;
  final _history = <String>[];
  List<String> _sideTags = const [];
  String? _sideFront;
  final List<String?> _pillKeys = [null, null, null];

  static const _evenBox = TextHeightBehavior(
    applyHeightToFirstAscent: false,
    applyHeightToLastDescent: false,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static StrutStyle _softStrut(double size, {double height = 1.15}) =>
      StrutStyle(
        fontFamily: 'Manrope',
        fontSize: size,
        height: height,
        forceStrutHeight: true,
      );

  static TextStyle _softText(
    double size,
    Color color, {
    FontWeight weight = FontWeight.w600,
    double letterSpacing = -0.2,
    double height = 1.15,
  }) => TextStyle(
    fontFamily: 'Manrope',
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    height: height,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static String _onlineText(Duration d) {
    if (d.inMinutes < 1) return clockText(d);
    if (d.inHours < 1) return '${d.inMinutes} мин';
    return '${d.inHours} ч ${d.inMinutes % 60} мин';
  }

  static String _cleanSubName(String raw, {int maxLen = 8}) {
    final s = shortSub(raw);
    if (s.isEmpty) return 'VPN';
    return s.length > maxLen ? s.substring(0, maxLen) : s;
  }

  String _cardKey(String tag) {
    final n = ServerName.of(tag);
    return n.whitelist ? n.title : n.country;
  }

  List<({String key, String tag, int delay})> _countryPool(EngineState s) {
    var pool = s.shown;
    if (s.network == 'mobile') {
      final wl = [
        for (final e in pool)
          if (Networks.isMobileOnly(e.tag)) e,
      ];
      if (wl.isNotEmpty) pool = wl;
    }
    final sorted = [
      for (final e in pool)
        if (e.delay != null && e.delay! > 0 && e.delay! < 65000) e,
    ]..sort((a, b) => a.delay!.compareTo(b.delay!));

    final seen = <String>{};
    final out = <({String key, String tag, int delay})>[];
    for (final e in sorted) {
      final k = _cardKey(e.tag);
      if (seen.add(k)) {
        out.add((key: k, tag: e.tag, delay: e.delay!));
      }
      if (out.length >= 5) break;
    }
    return out;
  }

  List<({String key, String tag, int? delay, bool active, int dir})>
  _resolvePillSlots({
    required List<({String key, String tag, int delay})> pool,
    required String? frontKey,
    required String? frontTag,
    required int? activeDelay,
    required bool auto,
  }) {
    final avail = [
      for (final e in pool)
        if (e.key != frontKey) e,
    ];
    if (avail.isEmpty) {
      _pillKeys[0] = _pillKeys[1] = _pillKeys[2] = null;
      return const [];
    }
    final byKey = {for (final e in pool) e.key: e};
    final availByKey = {for (final e in avail) e.key: e};

    if (auto) {
      final seen = <String>{};
      for (var i = 0; i < 3; i++) {
        final k = _pillKeys[i];
        if (k != null && availByKey.containsKey(k) && seen.add(k)) {
          continue;
        }
        _pillKeys[i] = null;
      }
      for (var i = 0; i < 3; i++) {
        if (_pillKeys[i] != null) continue;
        for (final e in avail) {
          if (seen.add(e.key)) {
            _pillKeys[i] = e.key;
            break;
          }
        }
      }
      return [
        for (var i = 0; i < 3; i++)
          if (_pillKeys[i] != null)
            (
              key: availByKey[_pillKeys[i]!]!.key,
              tag: availByKey[_pillKeys[i]!]!.tag,
              delay: availByKey[_pillKeys[i]!]!.delay,
              active: false,
              dir: i == 0 ? -1 : 1,
            ),
      ];
    }

    final hasFront = frontKey != null && frontTag != null;
    var activeIdx = frontKey == null ? -1 : _pillKeys.indexOf(frontKey);
    if (hasFront && activeIdx == -1) {
      activeIdx = avail.length >= 2 ? 1 : 0;
      _pillKeys[activeIdx] = frontKey;
    }

    final seen = <String>{
      if (hasFront && activeIdx != -1) frontKey,
    };
    for (var i = 0; i < 3; i++) {
      if (i == activeIdx) continue;
      final k = _pillKeys[i];
      if (k != null && availByKey.containsKey(k) && seen.add(k)) {
        continue;
      }
      _pillKeys[i] = null;
    }
    for (var i = 0; i < 3; i++) {
      if (_pillKeys[i] != null) continue;
      for (final e in avail) {
        if (seen.add(e.key)) {
          _pillKeys[i] = e.key;
          break;
        }
      }
    }
    return [
      for (var i = 0; i < 3; i++)
        if (i == activeIdx && hasFront)
          (
            key: frontKey,
            tag: frontTag,
            delay: byKey[frontKey]?.delay ?? activeDelay,
            active: true,
            dir: 0,
          )
        else if (_pillKeys[i] != null)
          (
            key: availByKey[_pillKeys[i]!]!.key,
            tag: availByKey[_pillKeys[i]!]!.tag,
            delay: availByKey[_pillKeys[i]!]!.delay,
            active: false,
            dir: i == 0 ? -1 : 1,
          ),
    ];
  }

  /// Stable list of up to 8 flanking country tags for panoramic unfolded & PC layouts.
  /// Mirrors Atlas's stability rule: avoids jumping tiles on every ping jitter.
  List<String> _resolveSideTags(EngineState s, String? frontTag) {
    final frontKey = frontTag == null ? null : _cardKey(frontTag);
    final delays = {for (final e in s.states) e.tag: e.delay};
    var pool = s.shown;
    if (s.network == 'mobile') {
      final wl = [
        for (final e in pool)
          if (Networks.isMobileOnly(e.tag)) e,
      ];
      if (wl.isNotEmpty) pool = wl;
    }

    final best = <String, String>{};
    final answering = [
      for (final e in pool)
        if (e.delay != null && e.delay! > 0 && e.delay! < 65000) e,
    ]..sort((a, b) => a.delay!.compareTo(b.delay!));
    for (final e in answering) {
      best.putIfAbsent(_cardKey(e.tag), () => e.tag);
    }

    // Backfill with remaining servers so flanking columns stay populated before pings arrive or when off.
    if (best.length < 9 || !s.on) {
      final fallback = pool.isNotEmpty
          ? [for (final e in pool) e.tag]
          : [
              for (final x in s.servers)
                if (s.network == 'mobile' ||
                    !Networks.isMobileOnly('${x['tag']}'))
                  '${x['tag']}',
            ];
      for (final tag in fallback) {
        best.putIfAbsent(_cardKey(tag), () => tag);
      }
    }

    final others = [
      for (final e in best.entries)
        if (e.key != frontKey) e.value,
    ];
    final validSet = others.toSet();
    final needsRefresh =
        frontTag != _sideFront ||
        _sideTags.length < math.min(8, others.length) ||
        _sideTags.any((t) => !validSet.contains(t)) ||
        (!s.on && _sideTags.isEmpty && others.isNotEmpty);

    if (needsRefresh) {
      int rank(String t) {
        final d = delays[t];
        return (d != null && d > 0 && d < 65000) ? d : (1 << 30);
      }

      others.sort((a, b) => rank(a).compareTo(rank(b)));
      _sideTags = others.length > 8 ? others.sublist(0, 8) : others;
      _sideFront = frontTag;
    }
    return _sideTags;
  }

  void _switchTo(String tag, {String? previous, int dir = 1}) {
    final engine = ref.read(engineProvider.notifier);
    if (previous != null && (_history.isEmpty || _history.last != previous)) {
      _history.add(previous);
      if (_history.length > 12) _history.removeAt(0);
    }
    if (!reduceMotionNow) unawaited(HapticFeedback.selectionClick());
    setState(() {
      _slideDir = dir;
      _taken = tag;
      _takenAt = DateTime.now();
    });
    unawaited(
      engine.choose(tag).then((_) {
        if (!tag.startsWith('auto')) engine.watchSwiped(tag);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (TickerMode.of(context)) {
      ref.watch(
        engineProvider.select(
          (e) => (
            e.phase,
            e.offline,
            e.current,
            e.selected,
            e.autoNow,
            e.network,
            e.ping,
            e.pings,
            e.probeSeq,
            e.states,
            e.servers,
            e.subs,
            e.updating,
            e.subErrors,
            e.rules,
            e.since,
            e.on
                ? bytesText(
                    e.rules.superLight
                        ? e.totalUp + e.totalDown
                        : e.vpnBytes + e.directBytes,
                  )
                : '',
          ),
        ),
      );
    }
    final s = ref.read(engineProvider);
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final top = MediaQuery.viewPaddingOf(context).top;
    final ink = SoftTokens.ink(dark);
    final muted = SoftTokens.muted(dark);
    final rawAccent = Palette.mark(dark);
    final accent = SoftTokens.m3
        ? SoftTokens.accentTint(dark, rawAccent)
        : rawAccent;
    final scale = MediaQuery.textScalerOf(context).scale(1);

    ref.listen(engineProvider.select((e) => e.error), (_, e) {
      if (e != null) toast(e, seconds: 6);
    });
    ref.listen(engineProvider.select((e) => e.note), (_, n) {
      if (n != null && homeVisibleNow) toast(n);
    });

    if (_taken != null) {
      final since = DateTime.now().difference(_takenAt!);
      if ((s.current == _taken && since > const Duration(seconds: 3)) ||
          since > const Duration(seconds: 8)) {
        _taken = null;
      }
    }

    final frontTag = _taken ?? s.current;
    final frontName = frontTag == null ? null : ServerName.of(frontTag);
    final frontKey = frontTag == null ? null : _cardKey(frontTag);
    final subs = s.subs.where((x) => x.enabled).toList();
    final auto =
        ((s.selected?.startsWith('auto') ?? true) ||
            (Engine.tempPick.value != null &&
                Engine.tempPick.value == s.selected)) &&
        _taken == null;
    final proto = frontTag == null
        ? null
        : s.servers
              .where((x) => '${x['tag']}' == frontTag)
              .map((x) => '${x['type']}'.toUpperCase())
              .firstOrNull;
    final wl = frontTag != null && Networks.isMobileOnly(frontTag);
    final netLabel = wl
        ? 'Обход БС'
        : (s.network == 'mobile' ? 'LTE' : 'Wi‑Fi');
    final activeSub = subs.length > 1 && frontTag != null
        ? shortSub(s.providers[frontTag] ?? '')
        : '';

    final pool = s.on
        ? _countryPool(s)
        : const <({String key, String tag, int delay})>[];
    final nextItem = pool.where((e) => e.key != frontKey).firstOrNull;

    final answers = s.pings.whereType<int>().toList();
    var jitter = 0.0;
    for (var i = 1; i < answers.length; i++) {
      jitter += (answers[i] - answers[i - 1]).abs();
    }
    if (answers.length > 1) jitter /= answers.length - 1;
    final stability = s.on ? (100 - s.loss).round().clamp(0, 100) : 0;

    final pingVal = s.on
        ? (s.pings.isNotEmpty ? s.pings.last : s.ping)
        : null;
    final pingSlow = s.on &&
        (pingVal == null && s.pings.isNotEmpty ||
            (pingVal ?? 0) >= s.slowAt);
    final arcProgress = s.on
        ? (pingVal == null ? 0.64 : (1.0 - (pingVal / 420.0)).clamp(0.24, 0.90))
        : 0.0;

    final manualBadge = Engine.bolted.value != null &&
            Engine.bolted.value == s.selected
        ? 'Быстрый'
        : 'Вручную';

    // --- Header (Symmetrical left [AVET] & right [Sync | Settings] capsules + equal-gap centered Subscription capsule) ---
    Widget buildHeader(
      bool narrow,
      double blockGap, {
      bool wideHeader = false,
    }) {
      final btnSize = wideHeader ? 54.0 : (narrow ? 44.0 : 50.0);
      final logoH = wideHeader ? 21.0 : (narrow ? 16.5 : 19.0);
      final sideW = wideHeader ? 114.0 : (narrow ? 82.0 : 96.0);
      final hdrGap = narrow ? 10.0 : blockGap;

      return Padding(
        padding: EdgeInsets.fromLTRB(blockGap, top + 8, blockGap, 0),
        child: LayoutBuilder(
          builder: (context, hdrBox) {
            final totalW = hdrBox.maxWidth;
            final minLeft = sideW + hdrGap;
            final maxRight = math.max(
              minLeft + 48.0,
              totalW - sideW - hdrGap,
            );
            final slotSpan = maxRight - minLeft;
            final availTextW = math.max(40.0, slotSpan - 12.0);

            final baseStyle = _softText(
              wideHeader ? 14.0 : 13.0,
              ink,
              weight: FontWeight.w700,
              letterSpacing: -0.15,
            );

            int? daysOf(SubInfo x) => x.expire == null
                ? null
                : math.max(x.expire!.difference(DateTime.now()).inDays, 0);

            double measureSpan(TextSpan span) {
              final tp = TextPainter(
                text: span,
                maxLines: 1,
                textDirection: TextDirection.ltr,
                textScaler: MediaQuery.textScalerOf(context),
              )..layout();
              final w = tp.width;
              tp.dispose();
              return w;
            }

            TextSpan buildFullSpan() => TextSpan(
              style: baseStyle,
              children: [
                for (final (i, x) in subs.indexed) ...[
                  if (i > 0)
                    TextSpan(
                      text: '  ·  ',
                      style: TextStyle(
                        color: muted.withValues(alpha: .55),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (s.subErrors.contains(x.url))
                    const TextSpan(
                      text: '● ',
                      style: TextStyle(color: Color(0xFFE6A23C), fontSize: 9),
                    ),
                  TextSpan(
                    text: _cleanSubName(x.name, maxLen: 10),
                    style: TextStyle(
                      color: activeSub.isNotEmpty &&
                              shortSub(x.name) == activeSub
                          ? accent
                          : ink,
                    ),
                  ),
                  if (daysOf(x) case final d?)
                    TextSpan(
                      text: ' · $d дн.',
                      style: TextStyle(
                        color: d < 7 ? Palette.alert : muted,
                        fontWeight: d < 7 ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                ],
              ],
            );

            TextSpan buildMediumSpan() => TextSpan(
              style: baseStyle.copyWith(fontSize: 12),
              children: [
                for (final (i, x) in subs.indexed) ...[
                  if (i > 0)
                    TextSpan(
                      text: ' · ',
                      style: TextStyle(
                        color: muted.withValues(alpha: .55),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (s.subErrors.contains(x.url))
                    const TextSpan(
                      text: '● ',
                      style: TextStyle(color: Color(0xFFE6A23C), fontSize: 9),
                    ),
                  TextSpan(
                    text: _cleanSubName(x.name, maxLen: 9),
                    style: TextStyle(
                      color: activeSub.isNotEmpty &&
                              shortSub(x.name) == activeSub
                          ? accent
                          : ink,
                    ),
                  ),
                  if (daysOf(x) case final d?)
                    TextSpan(
                      text: ' $dд',
                      style: TextStyle(
                        color: d < 7 ? Palette.alert : muted,
                        fontWeight: d < 7 ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                ],
              ],
            );

            TextSpan buildCompactSpan() => TextSpan(
              style: baseStyle.copyWith(fontSize: 11.5),
              children: [
                for (final (i, x) in subs.indexed) ...[
                  if (i > 0)
                    TextSpan(
                      text: ' · ',
                      style: TextStyle(
                        color: muted.withValues(alpha: .55),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (s.subErrors.contains(x.url))
                    const TextSpan(
                      text: '● ',
                      style: TextStyle(color: Color(0xFFE6A23C), fontSize: 9),
                    ),
                  TextSpan(
                    text: _cleanSubName(x.name, maxLen: 8),
                    style: TextStyle(
                      color: activeSub.isNotEmpty &&
                              shortSub(x.name) == activeSub
                          ? accent
                          : ink,
                    ),
                  ),
                  if (daysOf(x) case final d? when d <= 45)
                    TextSpan(
                      text: ' $dд',
                      style: TextStyle(
                        color: d < 7 ? Palette.alert : muted,
                        fontWeight: d < 7 ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                ],
              ],
            );

            TextSpan chosenSpan;
            if (subs.isEmpty) {
              chosenSpan = TextSpan(text: 'Нет подписки', style: baseStyle);
            } else if (subs.length == 1) {
              chosenSpan = buildFullSpan();
            } else {
              final full = buildFullSpan();
              if (measureSpan(full) <= availTextW) {
                chosenSpan = full;
              } else {
                final medium = buildMediumSpan();
                if (measureSpan(medium) <= availTextW) {
                  chosenSpan = medium;
                } else {
                  final compact = buildCompactSpan();
                  if (measureSpan(compact) <= availTextW) {
                    chosenSpan = compact;
                  } else {
                    final lead = activeSub.isNotEmpty
                        ? activeSub
                        : _cleanSubName(subs.first.name, maxLen: 8);
                    int? minDays;
                    for (final x in subs) {
                      final d = daysOf(x);
                      if (d != null && (minDays == null || d < minDays)) {
                        minDays = d;
                      }
                    }
                    chosenSpan = TextSpan(
                      style: baseStyle,
                      children: [
                        TextSpan(text: lead),
                        TextSpan(
                          text: '  +${subs.length - 1}',
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (minDays != null && minDays < 7)
                          TextSpan(
                            text: ' · $minDaysд',
                            style: TextStyle(
                              color: Palette.alert,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    );
                  }
                }
              }
            }

            // On phone widths (slotSpan <= 290), fill the exact slot between left & right capsules
            // so [AVET] <--14dp--> [Подписки] <--14dp--> [Sync | Settings] has identical 14dp gaps everywhere!
            final pillMax = wideHeader ? 380.0 : 290.0;
            final pillW = slotSpan <= pillMax
                ? slotSpan
                : (measureSpan(chosenSpan) + 28.0)
                      .clamp(120.0, math.min(slotSpan, pillMax))
                      .toDouble();
            final idealLeft = (totalW - pillW) / 2.0;
            final clampedLeft = idealLeft
                .clamp(minLeft, math.max(minLeft, maxRight - pillW))
                .toDouble();

            final m3 = SoftTokens.m3;
            final logoWidget = Semantics(
              button: true,
              label: 'О программе',
              child: m3
                  ? SoftPress(
                      onTap: () => openAbout(context),
                      child: Container(
                        width: sideW,
                        height: btnSize,
                        decoration: ShapeDecoration(
                          color: SoftTokens.well(dark),
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(btnSize / 2),
                          ),
                        ),
                        child: Center(child: AppWordmark(height: logoH)),
                      ),
                    )
                  : SoftRaised(
                      width: sideW,
                      height: btnSize,
                      radius: btnSize / 2,
                      onTap: () => openAbout(context),
                      child: Center(child: AppWordmark(height: logoH)),
                    ),
            );
            final subLabelWidget = FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                chosenSpan,
                maxLines: 1,
                textAlign: TextAlign.center,
                textHeightBehavior: _evenBox,
                strutStyle: _softStrut(12.5),
              ),
            );
            final rightButtons = m3
                ? SizedBox(
                    width: sideW,
                    height: btnSize,
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            button: true,
                            label: 'Обновить подписки',
                            child: SoftPress(
                              pressedScale: 0.92,
                              onTap: s.updating.isNotEmpty
                                  ? null
                                  : () => unawaited(engine.refreshAll()),
                              child: Container(
                                height: btnSize,
                                decoration: BoxDecoration(
                                  color: SoftTokens.well(dark),
                                  borderRadius: BorderRadius.horizontal(
                                    left: Radius.circular(btnSize / 2),
                                    right: const Radius.circular(8),
                                  ),
                                ),
                                child: Center(
                                  child: s.updating.isNotEmpty
                                      ? SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.1,
                                            color: ink,
                                          ),
                                        )
                                      : Icon(
                                          Icons.sync_rounded,
                                          size: wideHeader
                                              ? 22.0
                                              : (narrow ? 18.5 : 20.5),
                                          color: ink,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Semantics(
                            button: true,
                            label: 'Настройки',
                            child: SoftPress(
                              pressedScale: 0.92,
                              onTap: () => unawaited(
                                openPage(context, const SettingsPage()),
                              ),
                              child: Container(
                                height: btnSize,
                                decoration: BoxDecoration(
                                  color: SoftTokens.well(dark),
                                  borderRadius: BorderRadius.horizontal(
                                    left: const Radius.circular(8),
                                    right: Radius.circular(btnSize / 2),
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    Icons.settings_rounded,
                                    size: wideHeader
                                        ? 22.0
                                        : (narrow ? 18.5 : 20.5),
                                    color: ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : SoftRaised(
                    width: sideW,
                    height: btnSize,
                    radius: btnSize / 2,
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            button: true,
                            label: 'Обновить подписки',
                            child: SoftPress(
                              pressedScale: 0.90,
                              onTap: s.updating.isNotEmpty
                                  ? null
                                  : () => unawaited(engine.refreshAll()),
                              child: SizedBox(
                                height: btnSize,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 2),
                                    child: s.updating.isNotEmpty
                                        ? SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.1,
                                              color: ink,
                                            ),
                                          )
                                        : Icon(
                                            Icons.sync_rounded,
                                            size: wideHeader
                                                ? 22.0
                                                : (narrow ? 18.5 : 20.5),
                                            color: ink,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: narrow ? 18 : 21,
                          color: SoftTokens.divider(dark),
                        ),
                        Expanded(
                          child: Semantics(
                            button: true,
                            label: 'Настройки',
                            child: SoftPress(
                              pressedScale: 0.90,
                              onTap: () => unawaited(
                                openPage(context, const SettingsPage()),
                              ),
                              child: SizedBox(
                                height: btnSize,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 2),
                                    child: Icon(
                                      Icons.settings_rounded,
                                      size: wideHeader
                                          ? 22.0
                                          : (narrow ? 18.5 : 20.5),
                                      color: ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

            return SizedBox(
              height: btnSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: logoWidget,
                  ),
                  Positioned(
                    left: clampedLeft,
                    width: pillW,
                    child: Center(
                      child: SoftPress(
                        onTap: () =>
                            unawaited(openPage(context, subscriptionsPage())),
                        child: m3
                            ? Container(
                                width: pillW,
                                height: btnSize,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                color: Colors.transparent,
                                child: Center(child: subLabelWidget),
                              )
                            : SoftRaised(
                                width: pillW,
                                height: btnSize,
                                radius: btnSize / 2,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Center(child: subLabelWidget),
                              ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: rightButtons,
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    // --- Block 1 (TOP 50%): Country, SoftPacketScale right above SoftPingDisplay, Reference Авто|Выбор Switch & 3-Stat Trough ---
    final titleText = frontName?.title ??
        (s.servers.isEmpty
            ? 'Нет подписки'
            : s.phase == Phase.connecting
            ? 'Подключение…'
            : s.on
            ? 'Выберите страну'
            : 'Защита выключена');

    Widget buildTopBlock({
      required double packetBarHeight,
      required bool expandCard,
      required bool compact,
      bool spacious = false,
      bool showStats = true,
      bool showCountryStrip = true,
      double? availH,
      BorderRadius? cardRadius,
    }) {
      final troughHeight = spacious && availH != null
          ? (availH * 0.17).clamp(96.0, 114.0).toDouble()
          : ((compact ? 76.0 : 82.0) * math.max(1.0, scale * 0.88))
                .clamp(76.0, 98.0)
                .toDouble();
      final statCaptionSz = spacious ? 11.0 : 10.0;
      final statValSz = spacious ? 23.5 : 20.5;
      final statValH = spacious ? 30.0 : 26.0;
      final statSubSz = spacious ? 12.5 : 11.5;
      final statSubH = spacious ? 17.0 : 15.0;

      Widget statCol(
        String caption,
        String val,
        String sub, {
        Color? valColor,
        VoidCallback? onTap,
      }) {
        final col = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: spacious ? 15 : 14,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      caption,
                      maxLines: 1,
                      textHeightBehavior: _evenBox,
                      strutStyle: _softStrut(statCaptionSz, height: 1.05),
                      style: _softText(
                        statCaptionSz,
                        muted,
                        weight: FontWeight.w700,
                        letterSpacing: 0.9,
                        height: 1.05,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: spacious ? 4.5 : 3.5),
              SizedBox(
                height: statValH,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      val,
                      maxLines: 1,
                      textHeightBehavior: _evenBox,
                      strutStyle: _softStrut(statValSz, height: 1.08),
                      style: _softText(
                        statValSz,
                        valColor ?? ink,
                        weight: FontWeight.w800,
                        letterSpacing: -0.5,
                        height: 1.08,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: spacious ? 4.5 : 3.5),
              SizedBox(
                height: statSubH,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      sub,
                      maxLines: 1,
                      textHeightBehavior: _evenBox,
                      strutStyle: _softStrut(statSubSz, height: 1.08),
                      style: _softText(
                        statSubSz,
                        muted,
                        weight: FontWeight.w600,
                        letterSpacing: -0.05,
                        height: 1.08,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        return Expanded(
          child: onTap == null
              ? col
              : SoftPress(pressedScale: 0.96, onTap: onTap, child: col),
        );
      }

      // Reference-inspired 2-segment Soft UI pill switch (Sign in | Join -> Авто | Выбор)
      final modeToggleH = spacious ? 50.0 : 44.0;
      final modeToggleTextSz = spacious ? 13.5 : 12.5;
      Widget serverModeToggle() {
        if (SoftTokens.m3) {
          final tonalBg = SoftTokens.tonalContainer(dark, rawAccent);
          final onTonal = SoftTokens.onTonalContainer(dark, rawAccent);
          final well = SoftTokens.well(dark);
          final fullR = modeToggleH / 2;
          return SizedBox(
            height: modeToggleH,
            child: Row(
              children: [
                Expanded(
                  child: SoftPress(
                    pressedScale: 0.95,
                    onTap: () {
                      if (!auto && s.on) {
                        _history.clear();
                        setState(() => _taken = null);
                        unawaited(
                          engine.choose(ConfigBuilder.autoFor(s.network)),
                        );
                        toast('Снова автовыбор сервера');
                      } else if (!s.on) {
                        unawaited(showNetworkServers(context));
                      }
                    },
                    child: AnimatedContainer(
                      duration: reduceMotionNow
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        color: auto ? tonalBg : well,
                        borderRadius: auto
                            ? BorderRadius.circular(fullR)
                            : BorderRadius.horizontal(
                                left: Radius.circular(fullR),
                                right: const Radius.circular(8),
                              ),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              'Авто',
                              maxLines: 1,
                              textHeightBehavior: _evenBox,
                              strutStyle: _softStrut(modeToggleTextSz),
                              style: _softText(
                                modeToggleTextSz,
                                auto ? onTonal : muted,
                                weight: auto
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                letterSpacing: -0.1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: SoftPress(
                    pressedScale: 0.95,
                    onTap: () => unawaited(
                      s.subs.isEmpty
                          ? openPage(context, subscriptionsPage())
                          : showNetworkServers(context),
                    ),
                    child: AnimatedContainer(
                      duration: reduceMotionNow
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        color: !auto ? tonalBg : well,
                        borderRadius: !auto
                            ? BorderRadius.circular(fullR)
                            : BorderRadius.horizontal(
                                left: const Radius.circular(8),
                                right: Radius.circular(fullR),
                              ),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              auto ? 'Выбор' : manualBadge,
                              maxLines: 1,
                              textHeightBehavior: _evenBox,
                              strutStyle: _softStrut(modeToggleTextSz),
                              style: _softText(
                                modeToggleTextSz,
                                !auto ? onTonal : muted,
                                weight: !auto
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                letterSpacing: -0.1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return SoftRecessed(
        height: modeToggleH,
        radius: modeToggleH / 2,
        color: SoftTokens.well(dark),
        padding: const EdgeInsets.all(4),
        child: Stack(
          children: [
            AnimatedAlign(
              duration: reduceMotionNow
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              curve: const Cubic(0.28, 0.92, 0.32, 1),
              alignment: auto ? Alignment.centerLeft : Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 1,
                child: SoftPill(
                  radius: (modeToggleH - 8) / 2,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: SoftPress(
                    pressedScale: 0.96,
                    onTap: () {
                      if (!auto && s.on) {
                        _history.clear();
                        setState(() => _taken = null);
                        unawaited(
                          engine.choose(ConfigBuilder.autoFor(s.network)),
                        );
                        toast('Снова автовыбор сервера');
                      } else if (!s.on) {
                        unawaited(showNetworkServers(context));
                      }
                    },
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            'Авто',
                            maxLines: 1,
                            textHeightBehavior: _evenBox,
                            strutStyle: _softStrut(modeToggleTextSz),
                            style: _softText(
                              modeToggleTextSz,
                              auto ? ink : muted,
                              weight: auto ? FontWeight.w700 : FontWeight.w600,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: SoftPress(
                    pressedScale: 0.96,
                    onTap: () => unawaited(
                      s.subs.isEmpty
                          ? openPage(context, subscriptionsPage())
                          : showNetworkServers(context),
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            auto ? 'Выбор' : manualBadge,
                            maxLines: 1,
                            textHeightBehavior: _evenBox,
                            strutStyle: _softStrut(modeToggleTextSz),
                            style: _softText(
                              modeToggleTextSz,
                              !auto ? accent : muted,
                              weight: !auto ? FontWeight.w700 : FontWeight.w600,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      }

      final hdrRowH = spacious ? 62.0 : (compact ? 48.0 : 52.0);
      final flagSz = spacious ? 60.0 : (compact ? 46.0 : 52.0);
      final countryH = spacious ? 33.0 : (compact ? 25.0 : 29.0);
      final countrySz = spacious ? 30.0 : (compact ? 22.0 : 26.0);
      final subH = spacious ? 17.0 : 16.0;
      final subSz = spacious ? 12.2 : 12.5;
      final boltOuter = spacious ? 58.0 : 52.0;
      final boltInner = spacious ? 44.0 : 38.0;

      return SoftEnter(
        delayMs: 0,
        child: RepaintBoundary(
          child: SoftRaised(
            radius: 34,
            borderRadius: cardRadius,
            strong: true,
            padding: EdgeInsets.all(spacious ? 24 : (compact ? 15 : 18)),
            child: Column(
              mainAxisSize: expandCard ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Row 1: Recessed Flag Frame + Editorial Country/Subtitle + Stepped Bolt Collar
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragEnd: s.on
                      ? (d) {
                          final v = d.primaryVelocity ?? 0;
                          if (v < -220 && nextItem != null) {
                            _switchTo(nextItem.tag, previous: frontTag, dir: 1);
                          } else if (v > 220 && _history.isNotEmpty) {
                            _switchTo(_history.removeLast(), dir: -1);
                          }
                        }
                      : null,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: SoftPress(
                          pressedScale: 0.98,
                          onTap: () => unawaited(
                            s.subs.isEmpty
                                ? openPage(context, subscriptionsPage())
                                : showNetworkServers(context),
                          ),
                          child: SizedBox(
                            height: hdrRowH,
                            child: ClipRect(
                              child: () {
                                final headerKey = ValueKey(
                                  frontTag ?? titleText,
                                );
                                return AnimatedSwitcher(
                                  duration: reduceMotionNow
                                      ? Duration.zero
                                      : const Duration(milliseconds: 480),
                                  switchInCurve: kSoftProbeCurve,
                                  switchOutCurve: Curves.easeInOutCubic,
                                  layoutBuilder: (currentChild, previous) =>
                                      Stack(
                                        alignment: Alignment.centerLeft,
                                        children: [
                                          ...previous,
                                          ?currentChild,
                                        ],
                                      ),
                                  transitionBuilder: (child, anim) {
                                    final incoming = child.key == headerKey;
                                    final dir = _slideDir == 0 ? 1 : _slideDir;
                                    final beginOffset = incoming
                                        ? Offset(0.12 * dir, 0)
                                        : Offset(-0.12 * dir, 0);
                                    return FadeTransition(
                                      opacity: anim,
                                      child: SlideTransition(
                                        position: Tween<Offset>(
                                          begin: beginOffset,
                                          end: Offset.zero,
                                        ).animate(anim),
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: Row(
                                    key: headerKey,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                  SoftFlagMedallion(
                                    flag: frontName?.flag,
                                    size: flagSz,
                                  ),
                                  SizedBox(width: spacious ? 15 : 13),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          height: countryH,
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                titleText,
                                                maxLines: 1,
                                                textHeightBehavior: _evenBox,
                                                strutStyle: _softStrut(
                                                  countrySz,
                                                  height: 1.08,
                                                ),
                                                style: _softText(
                                                  countrySz,
                                                  ink,
                                                  weight: FontWeight.w800,
                                                  letterSpacing: -0.65,
                                                  height: 1.08,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        SizedBox(height: spacious ? 4 : 3),
                                        SizedBox(
                                          height: subH,
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              SoftLiveLed(
                                                active: s.on && !s.offline,
                                                pulse: pingSlow,
                                                color: s.on
                                                    ? (pingSlow
                                                          ? accent
                                                          : (SoftTokens.m3
                                                                ? SoftTokens.muted(
                                                                    dark,
                                                                  )
                                                                : (dark
                                                                      ? const Color(
                                                                          0xFF98948E,
                                                                        )
                                                                      : const Color(
                                                                          0xFF6E6B65,
                                                                        ))))
                                                    : muted,
                                                size: spacious ? 7.0 : 6.5,
                                              ),
                                              const SizedBox(width: 7),
                                              Expanded(
                                                child: Text(
                                                  s.subs.isEmpty
                                                      ? 'Добавьте подписку'
                                                      : s.phase ==
                                                            Phase.connecting
                                                      ? 'Поиск лучшего маршрута…'
                                                      : s.on
                                                      ? [
                                                          if (activeSub
                                                              .isNotEmpty)
                                                            activeSub,
                                                          if (defaultTargetPlatform !=
                                                              TargetPlatform
                                                                  .windows)
                                                            netLabel,
                                                          ?proto,
                                                        ].join(
                                                          spacious
                                                              ? ' · '
                                                              : '  ·  ',
                                                        )
                                                      : 'Готов к подключению',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  textHeightBehavior: _evenBox,
                                                  strutStyle: _softStrut(subSz),
                                                  style: _softText(
                                                    subSz,
                                                    muted,
                                                    weight: FontWeight.w600,
                                                    letterSpacing: -0.05,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              );
                              }(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ValueListenableBuilder<bool>(
                        valueListenable: Engine.bestRunning,
                        builder: (context, running, _) => Semantics(
                          button: true,
                          label: 'Быстрый сервер',
                          child: SoftPress(
                            pressedScale: 0.93,
                            onTap: !s.on || running
                                ? null
                                : () => unawaited(engine.chooseBest()),
                            onLongPress: !s.on || running
                                ? null
                                : () => unawaited(
                                    engine.probeSleepingAndFailed(),
                                  ),
                            child: SoftTokens.m3
                                ? Container(
                                    width: boltOuter,
                                    height: boltOuter,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: s.on
                                          ? SoftTokens.tonalContainer(
                                              dark,
                                              rawAccent,
                                            )
                                          : SoftTokens.well(dark),
                                    ),
                                    child: Center(
                                      child: running
                                          ? SizedBox(
                                              width: spacious ? 19 : 17,
                                              height: spacious ? 19 : 17,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color:
                                                    SoftTokens.onTonalContainer(
                                                      dark,
                                                      rawAccent,
                                                    ),
                                              ),
                                            )
                                          : Icon(
                                              Icons.bolt_rounded,
                                              size: spacious ? 24 : 22,
                                              color: s.on
                                                  ? SoftTokens.onTonalContainer(
                                                      dark,
                                                      rawAccent,
                                                    )
                                                  : muted,
                                            ),
                                    ),
                                  )
                                : SoftRecessed(
                                    circle: true,
                                    width: boltOuter,
                                    height: boltOuter,
                                    color: SoftTokens.well(dark),
                                    padding: const EdgeInsets.all(7),
                                    child: SoftRaised(
                                      circle: true,
                                      width: boltInner,
                                      height: boltInner,
                                      child: Center(
                                        child: running
                                            ? SizedBox(
                                                width: spacious ? 19 : 17,
                                                height: spacious ? 19 : 17,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2.2,
                                                      color: accent,
                                                    ),
                                              )
                                            : Icon(
                                                Icons.bolt_rounded,
                                                size: spacious ? 23 : 21,
                                                color: s.on ? accent : muted,
                                              ),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (expandCard)
                  Spacer(flex: spacious ? 8 : 10)
                else
                  SizedBox(height: compact ? 10 : 12),

                // Row 2: Sculpted Packet-Loss & Ping-Quality Scale (directly ABOVE Ping!)
                SoftPacketScale(
                  pings: s.pings,
                  probeSeq: s.probeSeq,
                  currentPing: pingVal,
                  lossPercent: s.loss,
                  slowAt: s.slowAt,
                  active: s.on && !s.offline,
                  accent: accent,
                  barHeight: packetBarHeight,
                ),
                if (expandCard)
                  const Spacer(flex: 7)
                else
                  SizedBox(height: compact ? 10 : 12),

                // Row 3: Reference-Style Авто|Выбор Switch + Centered Label (left) & Full-Height SoftPingDisplay (right)
                LayoutBuilder(
                  builder: (context, rowBox) {
                    // 12dp caption + 7dp gap (matching SoftPacketScale's 7dp gap!) + 44dp toggle = 63dp base
                    final leftH = !showStats && expandCard
                        ? (availH != null
                                  ? (availH * 0.25).clamp(66.0, 76.0).toDouble()
                                  : 68.0) +
                              math.max(0.0, (scale - 1.0) * 14.0)
                        : spacious && availH != null
                        ? (availH * 0.122).clamp(74.0, 78.0).toDouble()
                        : (compact ? 61.0 : 63.0) +
                              math.max(0.0, (scale - 1.0) * 22.0);
                    final toggleMaxW = spacious ? 156.0 : 158.0;
                    final maxPingW = rowBox.maxWidth >= 285
                        ? (rowBox.maxWidth - (toggleMaxW + 8.0))
                              .clamp(120.0, spacious ? 240.0 : 218.0)
                              .toDouble()
                        : (rowBox.maxWidth * 0.52)
                              .clamp(110.0, 176.0)
                              .toDouble();
                    final centerToggleStack = spacious || (!showStats && expandCard);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: toggleMaxW,
                              ),
                              child: SizedBox(
                                height: leftH,
                                width: double.infinity,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  mainAxisAlignment: centerToggleStack
                                      ? MainAxisAlignment.center
                                      : MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: SizedBox(
                                        width: double.infinity,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.topCenter,
                                          child: Text(
                                            'РЕЖИМ СЕРВЕРА',
                                            textHeightBehavior: _evenBox,
                                            style: _softText(
                                              spacious ? 11.5 : 10.5,
                                              muted,
                                              weight: FontWeight.w700,
                                              letterSpacing: 0.9,
                                              height: 1.0,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (centerToggleStack)
                                      const SizedBox(height: 7),
                                    ValueListenableBuilder<String?>(
                                      valueListenable: Engine.tempPick,
                                      builder: (_, _, _) => serverModeToggle(),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (s.on && s.offline)
                          SizedBox(
                            height: leftH,
                            child: Center(
                              child: NoNetwork(size: 20, colour: ink),
                            ),
                          )
                        else
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: maxPingW),
                            child: SizedBox(
                              height: leftH,
                              child: SoftPingDisplay(
                                ping: pingVal,
                                probeSeq: s.probeSeq,
                                active: s.on && !s.offline,
                                slow: pingSlow,
                                size: leftH,
                                color: pingSlow ? accent : ink,
                                unitColor: muted,
                                accent: accent,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),

                // Row 4: Fixed Country Switcher Slot (in Auto: 3 calm alternatives; in Manual: active pill stays in place and turns white)
                if (showCountryStrip) ...[
                  if (expandCard)
                    const Spacer(flex: 7)
                  else
                    const SizedBox(height: 6),
                  ValueListenableBuilder<String?>(
                    valueListenable: Engine.tempPick,
                    builder: (context, _, _) {
                      final autoNow =
                          ((s.selected?.startsWith('auto') ?? true) ||
                              (Engine.tempPick.value != null &&
                                  Engine.tempPick.value == s.selected)) &&
                          _taken == null;
                      final activeInPool = pool
                          .where((e) => e.key == frontKey)
                          .firstOrNull;
                      final activeDelay =
                          activeInPool?.delay ??
                          (frontTag == null
                              ? null
                              : s.states
                                    .where((e) => e.tag == frontTag)
                                    .map((e) => e.delay)
                                    .firstOrNull) ??
                          pingVal;
                      final cleanActiveDelay =
                          (activeDelay != null &&
                              activeDelay > 0 &&
                              activeDelay < 65000)
                          ? activeDelay
                          : null;
                      final slots = _resolvePillSlots(
                        pool: pool,
                        frontKey: frontKey,
                        frontTag: frontTag,
                        activeDelay: cleanActiveDelay,
                        auto: autoNow,
                      );
                      final pillH = spacious ? 34.0 : 30.0;
                      final gap = spacious ? 8.0 : 6.0;
                      final m3 = SoftTokens.m3;
                      final activeBg = m3
                          ? SoftTokens.tonalContainer(dark, rawAccent)
                          : SoftTokens.pillOn(dark);
                      final activeFg = m3
                          ? SoftTokens.onTonalContainer(dark, rawAccent)
                          : ink;
                      final altFg = ink.withValues(alpha: dark ? .76 : .72);
                      final altPing = ink.withValues(alpha: .52);
                      final dur = reduceMotionNow
                          ? Duration.zero
                          : const Duration(milliseconds: 220);
                      final bgDur = reduceMotionNow
                          ? Duration.zero
                          : const Duration(milliseconds: 380);
                      final fgDur = reduceMotionNow
                          ? Duration.zero
                          : const Duration(milliseconds: 360);

                      return SizedBox(
                        height: pillH,
                        child: IgnorePointer(
                          ignoring: slots.isEmpty,
                          child: AnimatedOpacity(
                            duration: dur,
                            curve: Curves.easeOutCubic,
                            opacity: slots.isNotEmpty ? 1.0 : 0.0,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < slots.length; i++) ...[
                                  if (i > 0) SizedBox(width: gap),
                                  Expanded(
                                    child: () {
                                      final slot = slots[i];
                                      final textFg = slot.active
                                          ? activeFg
                                          : altFg;
                                      final pingFg = slot.active
                                          ? activeFg.withValues(alpha: .66)
                                          : altPing;
                                      final pillBody = AnimatedContainer(
                                        duration: bgDur,
                                        curve: kSoftProbeCurve,
                                        height: pillH,
                                        padding: EdgeInsets.symmetric(
                                          horizontal: spacious ? 10 : 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: slot.active
                                              ? activeBg
                                              : SoftTokens.well(dark),
                                          borderRadius: BorderRadius.circular(
                                            pillH / 2,
                                          ),
                                          border: (!m3 && slot.active)
                                              ? Border.all(
                                                  color: accent.withValues(
                                                    alpha: dark ? .36 : .30,
                                                  ),
                                                  width: 1.0,
                                                )
                                              : null,
                                        ),
                                        child: TweenAnimationBuilder<Color?>(
                                          duration: fgDur,
                                          curve: kSoftProbeCurve,
                                          tween: ColorTween(end: textFg),
                                          builder: (context, animText, _) =>
                                              TweenAnimationBuilder<Color?>(
                                                duration: fgDur,
                                                curve: kSoftProbeCurve,
                                                tween: ColorTween(end: pingFg),
                                                builder: (context, animPing, _) =>
                                                    ClipRRect(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            pillH / 2,
                                                          ),
                                                      child: SoftDrumRoll(
                                                        valueKey: slot.key,
                                                        height: pillH,
                                                        dir: _slideDir == 0
                                                            ? 1
                                                            : _slideDir,
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .baseline,
                                                          textBaseline:
                                                              TextBaseline
                                                                  .alphabetic,
                                                          children: [
                                                            Flexible(
                                                              child: Text(
                                                                slot.key,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                textHeightBehavior:
                                                                    _evenBox,
                                                                style: _softText(
                                                                  spacious
                                                                      ? 12.2
                                                                      : 11.4,
                                                                  animText ??
                                                                      textFg,
                                                                  weight:
                                                                      slot.active
                                                                      ? FontWeight
                                                                            .w700
                                                                      : FontWeight
                                                                            .w600,
                                                                  letterSpacing:
                                                                      -0.15,
                                                                  height: 1.0,
                                                                ),
                                                              ),
                                                            ),
                                                            if (slot.delay !=
                                                                null) ...[
                                                              const SizedBox(
                                                                width: 4,
                                                              ),
                                                              Text(
                                                                '${slot.delay}',
                                                                maxLines: 1,
                                                                textHeightBehavior:
                                                                    _evenBox,
                                                                style: _softText(
                                                                  spacious
                                                                      ? 10.8
                                                                      : 10.2,
                                                                  animPing ??
                                                                      pingFg,
                                                                  weight:
                                                                      FontWeight
                                                                          .w600,
                                                                  height: 1.0,
                                                                ),
                                                              ),
                                                            ],
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                              ),
                                        ),
                                      );
                                      if (slot.active) return pillBody;
                                      return SoftPress(
                                        pressedScale: 0.96,
                                        haptic: false,
                                        onTap: () => _switchTo(
                                          slot.tag,
                                          previous: frontTag,
                                          dir: slot.dir,
                                        ),
                                        child: pillBody,
                                      );
                                    }(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
                if (showStats) ...[
                  if (expandCard)
                    const Spacer(flex: 7)
                  else
                    const SizedBox(height: 6),

                  // Row 5: Recessed 3-Stat Trough (editorial 3-tier typography: CAPTION / figure / detail)
                  SoftRecessed(
                    height: troughHeight,
                    radius: spacious ? 28 : 24,
                    color: SoftTokens.well(dark),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        _OnlineClockTick(
                          since: s.on ? s.since : null,
                          builder: (context) => statCol(
                            'В СЕТИ',
                            s.on && s.since != null
                                ? _onlineText(
                                    DateTime.now().difference(s.since!),
                                  )
                                : '—',
                            s.on
                                ? bytesText(
                                    s.rules.superLight
                                        ? s.totalUp + s.totalDown
                                        : s.vpnBytes + s.directBytes,
                                  )
                                : 'сессия',
                            onTap: s.on
                                ? () => unawaited(showSessionServers(context))
                                : null,
                          ),
                        ),
                        Container(
                          width: 1,
                          height: spacious ? 44 : 36,
                          color: SoftTokens.divider(dark),
                        ),
                        statCol(
                          'КАЧЕСТВО',
                          s.on ? '$stability%' : '—',
                          s.on && answers.length > 1
                              ? 'джиттер ±${jitter.round()} мс'
                              : 'стабильность',
                          valColor: s.on
                              ? (s.loss > 30 ? Palette.alert : accent)
                              : ink,
                        ),
                        Container(
                          width: 1,
                          height: spacious ? 44 : 36,
                          color: SoftTokens.divider(dark),
                        ),
                        statCol(
                          'СЕРВЕРЫ',
                          s.on ? '${s.answering.length}' : '—',
                          s.on
                              ? (s.sleeping.isEmpty
                                    ? 'из ${s.shown.length} серверов'
                                    : 'из ${s.shown.length} · спят ${s.sleeping.length}')
                              : 'в пуле',
                          onTap: s.on && s.answering.isNotEmpty
                              ? () => unawaited(showAnsweringServers(context))
                              : null,
                        ),
                      ],
                    ),
                  ),
                ] else if (expandCard)
                  const Spacer(flex: 2),
              ],
            ),
          ),
        ),
      );
    }

    // --- Block 2 (BOTTOM 50%): Pure Uncluttered Symmetrical Power Console + 52dp Modes Trough ---
    final sharing = s.rules.sharing &&
        !s.rules.superLight &&
        defaultTargetPlatform != TargetPlatform.windows;

    Future<void> restartIfOn() async {
      if (ref.read(engineProvider).on) await engine.restart();
    }

    Widget modeTab(
      String label,
      IconData icon,
      bool active,
      VoidCallback onTap, {
      bool spacious = false,
    }) {
      final labelSz = spacious ? 13.5 : 12.5;
      final iconSz = spacious ? 21.0 : 19.0;
      if (SoftTokens.m3) {
        final onTonal = SoftTokens.onTonalContainer(dark, rawAccent);
        return Expanded(
          child: SoftPress(
            pressedScale: 0.94,
            onTap: onTap,
            child: Container(
              color: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: reduceMotionNow
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: active
                        ? (spacious ? 60.0 : 54.0)
                        : (spacious ? 42.0 : 38.0),
                    height: spacious ? 30.0 : 28.0,
                    decoration: BoxDecoration(
                      color: active
                          ? SoftTokens.tonalContainer(dark, rawAccent)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Center(
                      child: Icon(
                        icon,
                        size: spacious ? 19.0 : 17.5,
                        color: active ? onTonal : muted.withValues(alpha: .82),
                      ),
                    ),
                  ),
                  SizedBox(height: spacious ? 5.0 : 4.0),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AnimatedDefaultTextStyle(
                      duration: reduceMotionNow
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      style: _softText(
                        labelSz,
                        active ? ink : muted,
                        weight: active ? FontWeight.w700 : FontWeight.w500,
                        letterSpacing: -0.1,
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        textHeightBehavior: _evenBox,
                        strutStyle: _softStrut(labelSz),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return Expanded(
        child: SoftPress(
          pressedScale: 0.94,
          onTap: onTap,
          child: Container(
            color: Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TweenAnimationBuilder<Color?>(
                  duration: reduceMotionNow
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  tween: ColorTween(
                    end: active ? accent : muted.withValues(alpha: .82),
                  ),
                  builder: (context, color, _) => Icon(
                    icon,
                    size: iconSz,
                    color: color,
                  ),
                ),
                SizedBox(height: spacious ? 6.0 : 5.0),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedDefaultTextStyle(
                    duration: reduceMotionNow
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    style: _softText(
                      labelSz,
                      active ? ink : muted,
                      weight: active ? FontWeight.w700 : FontWeight.w500,
                      letterSpacing: -0.1,
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      textHeightBehavior: _evenBox,
                      strutStyle: _softStrut(labelSz),
                    ),
                  ),
                ),
                const SizedBox(height: 5.0),
                AnimatedContainer(
                  duration: reduceMotionNow
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  width: active ? (spacious ? 24.0 : 20.0) : 0.0,
                  height: 3.0,
                  decoration: BoxDecoration(
                    color: active ? accent : accent.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget buildBottomBlock({
      required double dialSize,
      required bool expandCard,
      bool spacious = false,
      bool panoramic = false,
      BorderRadius? cardRadius,
    }) {
      // Variant B: a speed beside the button — caption, a large figure, the unit, and a vertical meter on the outer side
      // (the faster of the two speeds fills its meter). Tapping it measures again, as the capsules did.
      Widget sideSpeed({required bool isVpn}) => ValueListenableBuilder(
        valueListenable: Engine.speed,
        builder: (context, spd, _) {
          final val = isVpn ? spd.down : spd.direct;
          final other = isVpn ? spd.direct : spd.down;
          final top = math.max(val ?? 0, other ?? 0);
          final share = !s.on || val == null || top <= 0
              ? 0.0
              : (val / top).clamp(0.06, 1.0).toDouble();
          final unmeasured =
              !spd.running && spd.down == null && spd.direct == null;
          final dotCol = !s.on
              ? muted.withValues(alpha: .5)
              : (isVpn
                    ? accent
                    : (SoftTokens.m3
                          ? (dark
                                ? const Color(0xFF888888)
                                : const Color(0xFF6B6B6B))
                          : (dark
                                ? const Color(0xFF8C8882)
                                : const Color(0xFF6E6B65))));
          final align = isVpn
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end;

          Widget figure;
          if (s.on && spd.running) {
            figure = _SoftSpeedMeasureWave(color: isVpn ? accent : muted);
          } else if (s.on && unmeasured) {
            figure = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'замерить',
                  maxLines: 1,
                  textHeightBehavior: _evenBox,
                  style: _softText(
                    14,
                    isVpn ? accent : ink,
                    weight: FontWeight.w700,
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  Icons.refresh_rounded,
                  size: 15,
                  color: isVpn ? accent : muted,
                ),
              ],
            );
          } else {
            figure = Text(
              !s.on || val == null
                  ? '—'
                  : val.toStringAsFixed(val < 10 ? 1 : 0),
              maxLines: 1,
              textHeightBehavior: _evenBox,
              strutStyle: _softStrut(34, height: 1.0),
              style: _softText(
                34,
                s.on && val != null ? ink : muted,
                weight: FontWeight.w800,
                letterSpacing: -1.0,
                height: 1.0,
              ),
            );
          }

          final meter = SoftRecessed(
            width: 9,
            radius: 4.5,
            color: SoftTokens.well(dark),
            padding: const EdgeInsets.all(2),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: AnimatedFractionallySizedBox(
                duration: reduceMotionNow
                    ? Duration.zero
                    : const Duration(milliseconds: 520),
                curve: Curves.easeOutCubic,
                heightFactor: share,
                widthFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: dotCol,
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
              ),
            ),
          );

          final texts = Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: align,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      isVpn ? 'ЧЕРЕЗ VPN' : 'НАПРЯМУЮ',
                      maxLines: 1,
                      textHeightBehavior: _evenBox,
                      style: _softText(
                        10,
                        muted,
                        weight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Flexible(
                  flex: 2,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 38),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: isVpn
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: figure,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                // (the unit only under a figure: under «замерить» or a dash it said nothing)
                Flexible(
                  child: Opacity(
                    opacity: s.on && !spd.running && val != null ? 1 : 0,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Мбит/с',
                        maxLines: 1,
                        textHeightBehavior: _evenBox,
                        style: _softText(11, muted, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );

          return Semantics(
            button: s.on && !spd.running,
            label: isVpn ? 'Скорость через VPN' : 'Скорость напрямую',
            child: SoftPress(
              pressedScale: 0.96,
              onTap: s.on && !spd.running
                  ? () => unawaited(engine.measureSpeed(manual: true))
                  : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: isVpn
                    ? [meter, const SizedBox(width: 10), texts]
                    : [texts, const SizedBox(width: 10), meter],
              ),
            ),
          );
        },
      );

      final hPad = panoramic
          ? 16.0
          : (spacious ? 24.0 : (expandCard ? 18.0 : 15.0));
      final tPad = panoramic
          ? 12.0
          : (spacious ? 16.0 : (expandCard ? 14.0 : 12.0));
      final modesTrack = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (defaultTargetPlatform == TargetPlatform.windows)
                modeTab(
                  'Игры',
                  Icons.sports_esports_rounded,
                  s.rules.games,
                  () {
                    toast(gamesSaid(s.rules));
                    engine.setRules(s.rules.copyWith(games: !s.rules.games));
                    unawaited(restartIfOn());
                  },
                  spacious: spacious,
                )
              else
                modeTab(
                  'Раздача',
                  Icons.wifi_tethering_rounded,
                  s.rules.sharing,
                  () {
                    if (s.rules.sharing) {
                      toast('Раздача выключена');
                    } else {
                      toast(
                        'Раздача включена',
                        seconds: 10,
                        big: '${s.rules.sharePort}',
                        bigLabel: 'ПОРТ ПРОКСИ',
                      );
                    }
                    engine.setRules(
                      s.rules.copyWith(sharing: !s.rules.sharing),
                    );
                    unawaited(restartIfOn());
                  },
                  spacious: spacious,
                ),
              modeTab(
                'Суперлайт',
                Icons.eco_rounded,
                s.rules.superLight,
                () async {
                  void change() => engine.setRules(
                    s.rules.copyWith(superLight: !s.rules.superLight),
                  );
                  final motion = swapMotion;
                  if (motion != null) {
                    await motion(change, work: restartIfOn);
                  } else {
                    change();
                    unawaited(restartIfOn());
                  }
                },
                spacious: spacious,
              ),
              modeTab(
                'Глобально',
                Icons.public_rounded,
                s.rules.global,
                () {
                  toast(
                    s.rules.global
                        ? 'Глобальный режим выключен'
                        : 'Глобальный режим включён: всё через VPN',
                  );
                  engine.setRules(s.rules.copyWith(global: !s.rules.global));
                  unawaited(restartIfOn());
                },
                spacious: spacious,
              ),
            ],
          ),
          SizedBox(height: spacious ? 8.0 : 6.0),
          Container(height: 1, color: SoftTokens.divider(dark)),
        ],
      );

      final shareAnimated = AnimatedSize(
        duration: reduceMotionNow
            ? Duration.zero
            : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: sharing
            ? Padding(
                padding: EdgeInsets.only(bottom: expandCard ? 8 : 10),
                child: _SoftShareBar(
                  port: s.rules.sharePort,
                  password: s.rules.sharePass,
                  ink: ink,
                  muted: muted,
                  accent: accent,
                ),
              )
            : const SizedBox(width: double.infinity),
      );

      Widget buildDial(double sz) => SoftDial(
        size: sz,
        on: s.on,
        connecting: s.phase == Phase.connecting,
        accent: SoftTokens.m3 ? rawAccent : accent,
        progress: arcProgress,
        onTap: () => unawaited(engine.toggle()),
      );

      return SoftEnter(
        delayMs: 65,
        child: RepaintBoundary(
          child: SoftRaised(
            radius: 34,
            borderRadius: cardRadius,
            strong: true,
            padding: EdgeInsets.fromLTRB(hPad, tPad, hPad, hPad),
            child: panoramic
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      modesTrack,
                      const SizedBox(height: 12),
                      shareAnimated,
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, stageBox) {
                            final sideW = (stageBox.maxWidth * 0.255)
                                .clamp(120.0, 196.0)
                                .toDouble();
                            final finalDial = math
                                .min(
                                  stageBox.maxHeight * 0.94,
                                  math.max(
                                    108.0,
                                    stageBox.maxWidth - sideW * 2 - 24.0,
                                  ),
                                )
                                .clamp(112.0, 190.0)
                                .toDouble();
                            final sideH = math
                                .min(stageBox.maxHeight, finalDial * 0.72)
                                .clamp(80.0, 124.0)
                                .toDouble();
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: sideW,
                                  height: sideH,
                                  child: sideSpeed(isVpn: true),
                                ),
                                Expanded(
                                  child: Center(child: buildDial(finalDial)),
                                ),
                                SizedBox(
                                  width: sideW,
                                  height: sideH,
                                  child: sideSpeed(isVpn: false),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  )
                : expandCard
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      modesTrack,
                      const SizedBox(height: 12),
                      shareAnimated,
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, stageBox) {
                            // the speeds beside the button (variant B): a column on each side at the button's height,
                            // with a vertical meter of the speed (the faster of the two fills it)
                            final sw = stageBox.maxWidth;
                            final sh = stageBox.maxHeight;
                            const minSide = 76.0;
                            final finalDial = math
                                .min(
                                  dialSize,
                                  math.min(sh - 12.0, sw - minSide * 2 - 16.0),
                                )
                                .clamp(108.0, dialSize)
                                .toDouble();
                            final sideW = math
                                .max(minSide, (sw - finalDial) / 2.0 - 8.0)
                                .clamp(minSide, 120.0)
                                .toDouble();
                            final sideH = (finalDial * 0.66)
                                .clamp(86.0, 124.0)
                                .toDouble();
                            final cy = sh / 2.0;
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned(
                                  top: cy - finalDial / 2.0,
                                  left: (sw - finalDial) / 2.0,
                                  width: finalDial,
                                  height: finalDial,
                                  child: buildDial(finalDial),
                                ),
                                Positioned(
                                  top: cy - sideH / 2.0,
                                  left: 0,
                                  width: sideW,
                                  height: sideH,
                                  child: sideSpeed(isVpn: true),
                                ),
                                Positioned(
                                  top: cy - sideH / 2.0,
                                  right: 0,
                                  width: sideW,
                                  height: sideH,
                                  child: sideSpeed(isVpn: false),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  )
                : LayoutBuilder(
                    builder: (context, colBox) {
                      const minSide = 74.0;
                      final sw = colBox.maxWidth;
                      final finalDial = math
                          .min(dialSize, math.max(108.0, sw - minSide * 2 - 16.0))
                          .clamp(108.0, dialSize)
                          .toDouble();
                      final sideW = math
                          .max(minSide, (sw - finalDial) / 2.0 - 8.0)
                          .clamp(minSide, 120.0)
                          .toDouble();
                      final sideH = (finalDial * 0.68)
                          .clamp(84.0, 118.0)
                          .toDouble();
                      final cy = finalDial / 2.0;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          modesTrack,
                          const SizedBox(height: 12),
                          shareAnimated,
                          SizedBox(
                            height: finalDial,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned(
                                  top: 0,
                                  left: (sw - finalDial) / 2.0,
                                  width: finalDial,
                                  height: finalDial,
                                  child: buildDial(finalDial),
                                ),
                                Positioned(
                                  top: cy - sideH / 2.0,
                                  left: 0,
                                  width: sideW,
                                  height: sideH,
                                  child: sideSpeed(isVpn: true),
                                ),
                                Positioned(
                                  top: cy - sideH / 2.0,
                                  right: 0,
                                  width: sideW,
                                  height: sideH,
                                  child: sideSpeed(isVpn: false),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ),
      );
    }

    Widget buildPanoramicStatsStrip(double height) {
      Widget tile(
        String caption,
        String val,
        String sub, {
        Color? valColor,
        VoidCallback? onTap,
      }) => Expanded(
        child: SoftPress(
          pressedScale: 0.96,
          onTap: onTap,
          child: SoftRaised(
            radius: 26,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      caption,
                      maxLines: 1,
                      textHeightBehavior: _evenBox,
                      strutStyle: _softStrut(10.5, height: 1.05),
                      style: _softText(
                        10.5,
                        muted,
                        weight: FontWeight.w700,
                        letterSpacing: 0.9,
                        height: 1.05,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3.5),
                Flexible(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      val,
                      maxLines: 1,
                      textHeightBehavior: _evenBox,
                      strutStyle: _softStrut(23.0, height: 1.08),
                      style: _softText(
                        23.0,
                        valColor ?? ink,
                        weight: FontWeight.w800,
                        letterSpacing: -0.5,
                        height: 1.08,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3.5),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      sub,
                      maxLines: 1,
                      textHeightBehavior: _evenBox,
                      strutStyle: _softStrut(11.5, height: 1.08),
                      style: _softText(
                        11.5,
                        muted,
                        weight: FontWeight.w600,
                        letterSpacing: -0.05,
                        height: 1.08,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      return SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _OnlineClockTick(
              since: s.on ? s.since : null,
              builder: (context) => tile(
                'В СЕТИ',
                s.on && s.since != null
                    ? _onlineText(DateTime.now().difference(s.since!))
                    : '—',
                s.on
                    ? bytesText(
                        s.rules.superLight
                            ? s.totalUp + s.totalDown
                            : s.vpnBytes + s.directBytes,
                      )
                    : 'сессия',
                onTap: s.on
                    ? () => unawaited(showSessionServers(context))
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            tile(
              'КАЧЕСТВО',
              s.on ? '$stability%' : '—',
              s.on && answers.length > 1
                  ? 'джиттер ±${jitter.round()} мс'
                  : 'стабильность',
              valColor: s.on ? (s.loss > 30 ? Palette.alert : accent) : ink,
            ),
            const SizedBox(width: 12),
            tile(
              'СЕРВЕРЫ',
              s.on ? '${s.answering.length}' : '—',
              s.on
                  ? (s.sleeping.isEmpty
                        ? 'из ${s.shown.length} серверов'
                        : 'из ${s.shown.length} · спят ${s.sleeping.length}')
                  : 'в пуле',
              onTap: s.on && s.answering.isNotEmpty
                  ? () => unawaited(showAnsweringServers(context))
                  : null,
            ),
          ],
        ),
      );
    }

    Widget buildSideCountryTile(
      String? tag,
      Map<String, int?> delays, {
      int dir = 1,
    }) {
      if (tag == null) return const SizedBox.shrink();
      final n = ServerName.of(tag);
      final title = n.whitelist ? n.title : n.country;
      final d = delays[tag];
      final pingText = (d == null || d <= 0 || d >= 65000) ? '—' : '$d мс';
      final tileKey = ValueKey(title);
      return Semantics(
        button: s.on,
        label: '$title, $pingText',
        child: SoftPress(
          pressedScale: 0.96,
          haptic: false,
          onTap: s.on
              ? () => _switchTo(tag, previous: frontTag, dir: dir)
              : null,
          child: SoftRaised(
            radius: 20,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            child: AnimatedOpacity(
              duration: reduceMotionNow
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              opacity: s.on ? 1.0 : 0.72,
              child: ClipRect(
                child: AnimatedSwitcher(
                  duration: reduceMotionNow
                      ? Duration.zero
                      : const Duration(milliseconds: 360),
                  switchInCurve: Curves.easeOutQuart,
                  switchOutCurve: Curves.easeInOutCubic,
                  layoutBuilder: (currentChild, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, ?currentChild],
                  ),
                  transitionBuilder: (child, anim) {
                    final incoming = child.key == tileKey;
                    final beginOffset = incoming
                        ? const Offset(0, 0.24)
                        : const Offset(0, -0.20);
                    return FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: beginOffset,
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    );
                  },
                  child: Row(
                    key: tileKey,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SoftFlagMedallion(flag: n.flag, size: 30),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Flexible(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textHeightBehavior: _evenBox,
                                strutStyle: _softStrut(13.5, height: 1.08),
                                style: _softText(
                                  13.5,
                                  ink,
                                  weight: FontWeight.w700,
                                  letterSpacing: -0.25,
                                  height: 1.08,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Flexible(
                              child: Text(
                                pingText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textHeightBehavior: _evenBox,
                                strutStyle: _softStrut(11.5, height: 1.05),
                                style: _softText(
                                  11.5,
                                  muted,
                                  weight: FontWeight.w600,
                                  letterSpacing: -0.1,
                                  height: 1.05,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // --- Responsive 60 / 40 Balanced Assembly with Identical 14dp Block Gaps ---
    return LayoutBuilder(
      builder: (context, constraints) {
        const blockGap = 14.0;
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final narrow = w < 360;
        final wideHeader = w >= 620;
        // Shell adds 4dp top padding above _SoftDock (or 6dp + bottom in Superlight),
        // so padBottom makes BottomBlock -> Dock (and Superlight bottom) equal to blockGap (14dp)!
        final padBottom = s.rules.superLight
            ? (blockGap - 6.0)
            : (blockGap - 4.0);
        final headerH =
            top + 8.0 + (wideHeader ? 54.0 : (narrow ? 44.0 : 50.0));
        final availH = h - headerH - blockGap - padBottom;
        final panoramic = h.isFinite && w >= 660 && availH >= 530;
        final wide = h.isFinite && w >= 660 && w >= h * 0.85;
        final header = buildHeader(narrow, blockGap, wideHeader: wideHeader);

        // Panoramic Atlas-inspired 3-tier layout for unfolded foldables, tablets (portrait & landscape) & Windows PC:
        // Top band: 8 flanking country tiles + focused center hero card;
        // Middle band: 3 equal full-width stat tiles (В СЕТИ | КАЧЕСТВО | СЕРВЕРЫ);
        // Bottom band: full-width power console with speed wings + modes track.
        if (panoramic) {
          final maxW = math.min(w, 1040.0);
          final innerW = maxW - blockGap * 2;
          final effectiveAvailH = math.min(availH, 820.0);
          final sideTags = _resolveSideTags(s, frontTag);
          final delays = {for (final e in s.states) e.tag: e.delay};
          final statsBandH = (effectiveAvailH * 0.135)
              .clamp(72.0, 96.0)
              .toDouble();
          final bodyH = math.max(
            0.0,
            effectiveAvailH - statsBandH - blockGap * 2,
          );
          final topBandH = bodyH * 44 / 85;
          final bottomBandH = bodyH * 41 / 85;
          final panoramicDial = (bottomBandH * 0.56)
              .clamp(112.0, 164.0)
              .toDouble();
          final packetBarH = (topBandH * 0.155).clamp(34.0, 44.0).toDouble();
          final sideColW = (innerW * 0.215).clamp(138.0, 184.0).toDouble();
          final half = (sideTags.length + 1) ~/ 2;
          final leftTags = sideTags.sublist(0, half);
          final rightTags = sideTags.sublist(half);

          Widget sideColumn(List<String> tags, {int dir = 1}) => SizedBox(
            width: sideColW,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  Expanded(
                    child: buildSideCountryTile(
                      i < tags.length ? tags[i] : null,
                      delays,
                      dir: dir,
                    ),
                  ),
                ],
              ],
            ),
          );

          final centerHero = buildTopBlock(
            packetBarHeight: packetBarH,
            expandCard: true,
            compact: false,
            showStats: false,
            showCountryStrip: false,
            availH: topBandH,
          );

          return PullPing(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxW),
                    child: header,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: maxW,
                        maxHeight: effectiveAvailH + blockGap + padBottom,
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          blockGap,
                          blockGap,
                          blockGap,
                          padBottom,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 44,
                              child: sideTags.isEmpty
                                  ? Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 480,
                                        ),
                                        child: centerHero,
                                      ),
                                    )
                                  : Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        sideColumn(leftTags, dir: -1),
                                        const SizedBox(width: 12),
                                        Expanded(child: centerHero),
                                        const SizedBox(width: 12),
                                        sideColumn(rightTags, dir: 1),
                                      ],
                                    ),
                            ),
                            const SizedBox(height: blockGap),
                            buildPanoramicStatsStrip(statsBandH),
                            const SizedBox(height: blockGap),
                            Expanded(
                              flex: 41,
                              child: buildBottomBlock(
                                dialSize: panoramicDial,
                                expandCard: true,
                                panoramic: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        // Ultra-wide short / Car head unit / Landscape phone:
        // On wide car screens (w >= 860 with height fitting), show a 3-column cockpit:
        // left column of flanking countries + center status card + right power console.
        if (wide) {
          final sideFits = availH >= 350 * scale;
          final spacious = sideFits && availH >= 480 && scale <= 1.15;
          final sideTags = _resolveSideTags(s, frontTag);
          final delays = {for (final e in s.states) e.tag: e.delay};
          final carCockpit = sideFits && w >= 860 && sideTags.isNotEmpty;
          final dialSize = (availH * (carCockpit ? 0.50 : 0.54))
              .clamp(124.0, 204.0)
              .toDouble();
          return PullPing(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      blockGap,
                      blockGap,
                      blockGap,
                      padBottom,
                    ),
                    child: carCockpit
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: ((w - blockGap * 2) * 0.175)
                                    .clamp(152.0, 192.0)
                                    .toDouble(),
                                child: Builder(
                                  builder: (context) {
                                    final count = availH >= 420 ? 5 : 4;
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        for (var i = 0; i < count; i++) ...[
                                          if (i > 0) const SizedBox(height: 8),
                                          Expanded(
                                            child: buildSideCountryTile(
                                              i < sideTags.length
                                                  ? sideTags[i]
                                                  : null,
                                              delays,
                                              dir: -1,
                                            ),
                                          ),
                                        ],
                                      ],
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 52,
                                child: buildTopBlock(
                                  packetBarHeight: (availH * 0.095)
                                      .clamp(32.0, 44.0)
                                      .toDouble(),
                                  expandCard: true,
                                  compact: availH < 420,
                                  spacious: false,
                                  showCountryStrip: false,
                                  availH: availH,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 48,
                                child: buildBottomBlock(
                                  dialSize: dialSize,
                                  expandCard: true,
                                  spacious: false,
                                ),
                              ),
                            ],
                          )
                        : sideFits
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: buildTopBlock(
                                  packetBarHeight: spacious
                                      ? (availH * 0.088)
                                            .clamp(46.0, 58.0)
                                            .toDouble()
                                      : (availH * 0.10)
                                            .clamp(34.0, 46.0)
                                            .toDouble(),
                                  expandCard: true,
                                  compact: false,
                                  spacious: spacious,
                                  availH: availH,
                                ),
                              ),
                              const SizedBox(width: blockGap),
                              Expanded(
                                child: buildBottomBlock(
                                  dialSize: dialSize,
                                  expandCard: true,
                                  spacious: spacious,
                                ),
                              ),
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  physics: const ClampingScrollPhysics(),
                                  child: buildTopBlock(
                                    packetBarHeight: 32,
                                    expandCard: false,
                                    compact: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: blockGap),
                              Expanded(
                                child: SingleChildScrollView(
                                  physics: const ClampingScrollPhysics(),
                                  child: buildBottomBlock(
                                    dialSize: 146,
                                    expandCard: false,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          );
        }

        // Portrait phone / tablet: 60 / 40 balanced blocks (spacious top info console + compact power block)!
        const topSeamRadius = BorderRadius.vertical(
          top: Radius.circular(34),
          bottom: Radius.circular(12),
        );
        const bottomSeamRadius = BorderRadius.vertical(
          top: Radius.circular(12),
          bottom: Radius.circular(34),
        );
        const seamGap = 8.0;
        final maxCardW = w > 560 ? 520.0 : w;
        final alignedHeader = Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxCardW),
            child: header,
          ),
        );
        const topFlex = 59;
        const bottomFlex = 41;
        const totalFlex = topFlex + bottomFlex;
        final minTopBlock =
            340.0 + math.max(0.0, (scale - 1.0) * 95.0);
        final minBottomBlock = 220.0 + math.max(0.0, (scale - 1.0) * 56.0);
        final minCardsSpan = math.max(
          minTopBlock * totalFlex / topFlex,
          minBottomBlock * totalFlex / bottomFlex,
        );
        final minNeeded = headerH + minCardsSpan + blockGap + seamGap + padBottom;
        final fits = h.isFinite && h >= minNeeded;

        if (fits) {
          final cardsSpan = h - headerH - blockGap - seamGap - padBottom;
          final topH = cardsSpan * topFlex / totalFlex;
          final bottomH = cardsSpan * bottomFlex / totalFlex;
          final packetBarHeight =
              (topH * 0.105).clamp(36.0, 48.0).toDouble();
          final dialSize = narrow
              ? (bottomH * 0.56).clamp(136.0, 156.0).toDouble()
              : (bottomH * 0.58).clamp(146.0, 178.0).toDouble();
          return PullPing(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                alignedHeader,
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxCardW),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          blockGap,
                          blockGap,
                          blockGap,
                          padBottom,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: topFlex,
                              child: buildTopBlock(
                                packetBarHeight: packetBarHeight,
                                expandCard: true,
                                compact: false,
                                cardRadius: topSeamRadius,
                              ),
                            ),
                            const SizedBox(height: seamGap),
                            Expanded(
                              flex: bottomFlex,
                              child: buildBottomBlock(
                                dialSize: dialSize,
                                expandCard: true,
                                cardRadius: bottomSeamRadius,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return PullPing(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                alignedHeader,
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxCardW),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        blockGap,
                        blockGap,
                        blockGap,
                        padBottom,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          buildTopBlock(
                            packetBarHeight: 36,
                            expandCard: false,
                            compact: true,
                            cardRadius: topSeamRadius,
                          ),
                          const SizedBox(height: seamGap),
                          buildBottomBlock(
                            dialSize: narrow ? 142.0 : 162.0,
                            expandCard: false,
                            cardRadius: bottomSeamRadius,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Compact tappable proxy address bar at the top of Block 2 when Sharing mode is active on Android.
class _SoftShareBar extends StatefulWidget {
  const _SoftShareBar({
    required this.port,
    required this.password,
    required this.ink,
    required this.muted,
    required this.accent,
  });

  final int port;
  final String password;
  final Color ink;
  final Color muted;
  final Color accent;

  @override
  State<_SoftShareBar> createState() => _SoftShareBarState();
}

class _SoftShareBarState extends State<_SoftShareBar> {
  String? _ip;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
      String? pick;
      for (final iface in list) {
        for (final a in iface.addresses) {
          if (a.isLoopback) continue;
          if (a.address.startsWith('192.168.') || a.address.startsWith('10.')) {
            pick = a.address;
            break;
          }
          pick ??= a.address;
        }
        if (pick != null && pick.startsWith('192.168.')) break;
      }
      if (mounted) setState(() => _ip = pick);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final addr = '${_ip ?? '…'}:${widget.port}';
    return SoftPress(
      pressedScale: 0.97,
      onTap: () {
        unawaited(Clipboard.setData(ClipboardData(text: addr)));
        toast('Скопировано: $addr');
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Row(
          children: [
            Icon(Icons.wifi_tethering_rounded, size: 17, color: widget.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.password.isEmpty
                    ? 'Прокси $addr'
                    : 'Прокси $addr · ${widget.password}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: widget.ink,
                ),
              ),
            ),
            Icon(Icons.copy_rounded, size: 15, color: widget.muted),
          ],
        ),
      ),
    );
  }
}

/// Smooth tactile 4-capsule wave shown inside ЧЕРЕЗ VPN / НАПРЯМУЮ mini-blocks while speed measurement runs.
class _SoftSpeedMeasureWave extends StatefulWidget {
  const _SoftSpeedMeasureWave({required this.color});

  final Color color;

  @override
  State<_SoftSpeedMeasureWave> createState() => _SoftSpeedMeasureWaveState();
}

class _SoftSpeedMeasureWaveState extends State<_SoftSpeedMeasureWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    if (!reduceMotionNow) _ctrl.repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        height: 15,
        child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final phase = reduceMotionNow ? 0.25 : _ctrl.value;
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Builder(
                  builder: (context) {
                    final wave =
                        0.5 +
                        0.5 *
                            math.sin(
                              (phase * 2 * math.pi) - (i * math.pi * 0.48),
                            );
                    return Container(
                      width: 4.5,
                      height: 5.5 + 8.5 * wave,
                      decoration: BoxDecoration(
                        color: widget.color.withValues(
                          alpha: 0.36 + 0.60 * wave,
                        ),
                        borderRadius: BorderRadius.circular(2.5),
                      ),
                    );
                  },
                ),
              ],
            ],
          );
        },
      ),
      ),
    );
  }
}

/// Adaptive session clock ticker for «В СЕТИ»: ticks every 1s during the first 60s (`00:00..00:59`),
/// then switches to once-per-minute ticks on exact minute boundaries (`1 мин .. 8 ч 21 мин`), and rests completely when off.
class _OnlineClockTick extends StatefulWidget {
  const _OnlineClockTick({required this.since, required this.builder});

  final DateTime? since;
  final WidgetBuilder builder;

  @override
  State<_OnlineClockTick> createState() => _OnlineClockTickState();
}

class _OnlineClockTickState extends State<_OnlineClockTick> {
  Timer? _timer;

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    final since = widget.since;
    if (since == null) return;
    final now = DateTime.now();
    final elapsed = now.difference(since);
    final Duration wait;
    if (elapsed.inSeconds < 60) {
      final remMs = 1000 - (elapsed.inMilliseconds % 1000);
      wait = Duration(milliseconds: remMs.clamp(50, 1020) + 12);
    } else {
      final remMs = 60000 - (elapsed.inMilliseconds % 60000);
      wait = Duration(milliseconds: remMs.clamp(250, 60050) + 25);
    }
    _timer = Timer(wait, () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(_OnlineClockTick old) {
    super.didUpdateWidget(old);
    if (widget.since != old.since) _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

import 'dart:async';
import 'dart:math' as math;

import 'package:avet/data/history.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/shown.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The speed and the ping over a minute, ten minutes, an hour, a day or all the time, with embedded KPI headers,
/// interactive tap/long-press scrubbing, and integrated session losses.
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  Range _range = Range.minute;
  int? _speedIdx;
  int? _pingIdx;

  void _selectRange(Range r) {
    if (_range == r) return;
    setState(() {
      _range = r;
      _speedIdx = null;
      _pingIdx = null;
    });
  }

  void _setSpeedIdx(int? idx, {bool haptic = false}) {
    if (_speedIdx == idx) return;
    if (haptic && idx != null && hapticsNow && !reduceMotionNow) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(() => _speedIdx = idx);
  }

  void _setPingIdx(int? idx, {bool haptic = false}) {
    if (_pingIdx == idx) return;
    if (haptic && idx != null && hapticsNow && !reduceMotionNow) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(() => _pingIdx = idx);
  }

  @override
  Widget build(BuildContext context) {
    final s = watchShown(ref, context);
    final history = ref.read(engineProvider.notifier).history;
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final soft = Palette.soft(dark);
    final rawAccent = Palette.mark(dark);
    final accent = (Palette.style == 4 && SoftTokens.m3)
        ? SoftTokens.accentTint(dark, rawAccent)
        : rawAccent;
    final ok = SoftTokens.okDot(dark);

    final speed =
        history?.traffic.series(_range) ?? const <({double down, double up})>[];
    final ping = history?.ping.series(_range) ?? const <PingBucket>[];
    final moved = history?.traffic.total(_range) ?? Moved();
    final lossTotal = history?.ping.total(_range) ?? PingBucket();
    final answers = lossTotal.average;

    final List<int?> barSamples;
    final List<double> barLosses;
    if (_range == Range.minute) {
      final last = s.pings.length > 20
          ? s.pings.sublist(s.pings.length - 20)
          : s.pings;
      barSamples = [for (final v in last) v];
      barLosses = [for (final v in last) v == null ? 1.0 : 0.0];
    } else {
      barSamples = [
        for (final b in ping)
          b.count == 0 ? 0 : (b.average ?? (b.lost > 0 ? null : 0)),
      ];
      barLosses = [for (final b in ping) b.count == 0 ? 0.0 : b.lost / b.count];
    }

    final episodes =
        history?.ping.lossEpisodes(since: s.since) ?? const <LossEpisode>[];

    final sIdx = _speedIdx != null && _speedIdx! < speed.length
        ? _speedIdx
        : null;
    final pIdx = _pingIdx != null && _pingIdx! < barSamples.length
        ? _pingIdx
        : null;

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, box) {
          final wideHeader = box.maxWidth >= 600;
          final sideBySide =
              box.maxWidth >= 900 &&
              box.maxHeight >= 500 &&
              episodes.isEmpty &&
              textScale <= 1.2;
          final fill =
              !sideBySide &&
              box.maxHeight >= 660 &&
              episodes.isEmpty &&
              textScale <= 1.15;

          final rangeBar = _RangeBar(
            range: _range,
            dark: dark,
            ink: ink,
            soft: soft,
            onSelect: _selectRange,
          );

          final header = wideHeader
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      const Expanded(child: PageTitle('Статистика')),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 340),
                        child: rangeBar,
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PageTitle('Статистика'),
                    rangeBar,
                    const SizedBox(height: 10),
                  ],
                );

          final speedCard = _SpeedCard(
            speed: speed,
            range: _range,
            moved: moved,
            liveDown: s.down.toDouble(),
            liveUp: s.up.toDouble(),
            selectedIndex: sIdx,
            wideTotal: box.maxWidth >= 500,
            expand: fill || sideBySide,
            dark: dark,
            ink: ink,
            soft: soft,
            accent: accent,
            onScrub: _setSpeedIdx,
          );

          final pingCard = _PingCard(
            samples: barSamples,
            losses: barLosses,
            range: _range,
            average: answers,
            periodLost: lossTotal.lost,
            episodes: episodes,
            online: s.on,
            offline: s.offline,
            livePing: s.ping,
            slowAt: s.slowAt,
            selectedIndex: pIdx,
            expand: fill || sideBySide,
            dark: dark,
            ink: ink,
            soft: soft,
            accent: accent,
            ok: ok,
            onScrub: _setPingIdx,
          );

          if (sideBySide) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: speedCard),
                        const SizedBox(width: 12),
                        Expanded(child: pingCard),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          if (fill) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(flex: 11, child: speedCard),
                  const SizedBox(height: 12),
                  Expanded(flex: 10, child: pingCard),
                ],
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
            children: [
              header,
              speedCard,
              const SizedBox(height: 12),
              pingCard,
            ],
          );
        },
      ),
    );
  }
}

class _RangeBar extends StatelessWidget {
  const _RangeBar({
    required this.range,
    required this.dark,
    required this.ink,
    required this.soft,
    required this.onSelect,
  });

  final Range range;
  final bool dark;
  final Color ink;
  final Color soft;
  final ValueChanged<Range> onSelect;

  @override
  Widget build(BuildContext context) {
    if (Palette.style == 4 && SoftTokens.m3) {
      final rawAccent = Palette.mark(dark);
      final tonalBg = SoftTokens.tonalContainer(dark, rawAccent);
      final onTonal = SoftTokens.onTonalContainer(dark, rawAccent);
      final well = SoftTokens.well(dark);
      return SizedBox(
        height: 40,
        child: Row(
          children: [
            for (final (i, r) in Range.values.indexed) ...[
              Expanded(
                child: SoftPress(
                  pressedScale: 0.94,
                  onTap: () => onSelect(r),
                  child: AnimatedContainer(
                    duration: reduceMotionNow
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: r == range ? tonalBg : well,
                      borderRadius: r == range
                          ? BorderRadius.circular(19)
                          : BorderRadius.horizontal(
                              left: Radius.circular(i == 0 ? 19 : 7),
                              right: Radius.circular(
                                i == Range.values.length - 1 ? 19 : 7,
                              ),
                            ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        r.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 11.8,
                          fontWeight: r == range
                              ? FontWeight.w700
                              : FontWeight.w600,
                          letterSpacing: -0.1,
                          color: r == range ? onTonal : soft,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (i < Range.values.length - 1) const SizedBox(width: 3),
            ],
          ],
        ),
      );
    }
    if (Palette.style == 4) {
      final idx = Range.values.indexOf(range);
      final count = Range.values.length;
      final alignX = count <= 1 ? 0.0 : -1.0 + 2.0 * idx / (count - 1);
      return SoftRecessed(
        height: 44,
        radius: 22,
        color: SoftTokens.well(dark),
        padding: const EdgeInsets.all(4),
        child: Stack(
          children: [
            AnimatedAlign(
              duration: reduceMotionNow
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: const Cubic(0.28, 0.92, 0.32, 1),
              alignment: Alignment(alignX, 0),
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: const SoftPill(radius: 18, child: SizedBox.expand()),
              ),
            ),
            Row(
              children: [
                for (final r in Range.values)
                  Expanded(
                    child: SoftPress(
                      pressedScale: 0.95,
                      onTap: () => onSelect(r),
                      child: Container(
                        color: Colors.transparent,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              r.label,
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 12,
                                fontWeight: r == range
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                letterSpacing: -0.1,
                                color: r == range ? ink : soft,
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

    return Row(
      children: [
        for (final r in Range.values) ...[
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelect(r),
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: Palette.style == 3
                        ? BoxDecoration(
                            color: range == r
                                ? Palette.red
                                : (dark
                                      ? const Color(0xFF1B1E24)
                                      : Colors.white),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: dark ? .2 : .05,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          )
                        : BoxDecoration(
                            color: range == r
                                ? Palette.ink(dark)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Palette.ink(dark).withValues(alpha: .35),
                            ),
                          ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        r.label,
                        maxLines: 1,
                        style: mono(
                          context,
                          11,
                          weight: FontWeight.w800,
                          colour: range == r
                              ? (Palette.style == 3
                                    ? Palette.onAccent
                                    : Palette.paper(dark))
                              : null,
                          spacing: .4,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (r != Range.values.last) const SizedBox(width: 6),
        ],
      ],
    );
  }
}

class _HeroValue extends StatelessWidget {
  const _HeroValue({
    required this.value,
    required this.dark,
    required this.soft,
    this.color,
  });

  final String value;
  final bool dark;
  final Color soft;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final i = value.lastIndexOf(' ');
    final hasUnit =
        i > 0 && value != 'нет сети' && value != 'потеря' && value != '—';
    final figure = hasUnit ? value.substring(0, i) : value;
    final unit = hasUnit ? value.substring(i + 1) : '';
    final isSand = Palette.style == 4;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            figure,
            maxLines: 1,
            style: TextStyle(
              fontFamily: isSand ? 'Manrope' : 'Unbounded',
              fontWeight: FontWeight.w800,
              fontSize: hasUnit ? (isSand ? 30 : 28) : (isSand ? 22 : 20),
              letterSpacing: isSand ? -0.9 : -0.3,
              color: color ?? Palette.ink(dark),
              height: 1.05,
            ),
          ),
          if (unit.isNotEmpty) ...[
            const SizedBox(width: 6),
            Text(
              unit,
              maxLines: 1,
              style: TextStyle(
                fontFamily: isSand
                    ? 'Manrope'
                    : Palette.textFonts[Palette.textFont].$1,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: soft,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

int? _indexForDx(double dx, double chartWidth, int count) {
  if (count <= 0 || chartWidth <= 1) return null;
  if (count == 1) return 0;
  final ratio = (dx / chartWidth).clamp(0.0, 1.0);
  return (ratio * (count - 1)).round().clamp(0, count - 1);
}

class _SpeedCard extends StatelessWidget {
  const _SpeedCard({
    required this.speed,
    required this.range,
    required this.moved,
    required this.liveDown,
    required this.liveUp,
    required this.selectedIndex,
    required this.wideTotal,
    required this.expand,
    required this.dark,
    required this.ink,
    required this.soft,
    required this.accent,
    required this.onScrub,
  });

  final List<({double down, double up})> speed;
  final Range range;
  final Moved moved;
  final double liveDown;
  final double liveUp;
  final int? selectedIndex;
  final bool wideTotal;
  final bool expand;
  final bool dark;
  final Color ink;
  final Color soft;
  final Color accent;
  final void Function(int? idx, {bool haptic}) onScrub;

  @override
  Widget build(BuildContext context) {
    final totalSeconds = range.slot.inSeconds * range.slots;
    final scrubbing = selectedIndex != null && selectedIndex! < speed.length;
    final shownDown = scrubbing ? speed[selectedIndex!].down : liveDown;
    final shownUp = scrubbing ? speed[selectedIndex!].up : liveUp;
    final agoText = scrubbing
        ? _SpeedPainter.ago(
            totalSeconds *
                (speed.length - 1 - selectedIndex!) /
                math.max(1, speed.length - 1),
          )
        : '';
    final caption = scrubbing
        ? (selectedIndex == speed.length - 1
              ? 'СКОРОСТЬ · сейчас'
              : 'СКОРОСТЬ · $agoText')
        : 'СКОРОСТЬ';
    final totalText = moved.down + moved.up > 0
        ? (wideTotal
              ? '↓ ${bytesText(moved.down)} · ↑ ${bytesText(moved.up)}'
              : 'всего ${bytesText(moved.down + moved.up)}')
        : 'всего 0 Б';

    final chart = LayoutBuilder(
      builder: (context, c) {
        final chartW = c.maxWidth - _SpeedPainter.rightPad;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: speed.isEmpty
              ? null
              : (d) {
                  final idx = _indexForDx(
                    d.localPosition.dx,
                    chartW,
                    speed.length,
                  );
                  if (idx == selectedIndex) {
                    onScrub(null);
                  } else {
                    onScrub(idx, haptic: true);
                  }
                },
          onLongPressStart: speed.isEmpty
              ? null
              : (d) => onScrub(
                  _indexForDx(d.localPosition.dx, chartW, speed.length),
                  haptic: true,
                ),
          onLongPressMoveUpdate: speed.isEmpty
              ? null
              : (d) => onScrub(
                  _indexForDx(d.localPosition.dx, chartW, speed.length),
                  haptic: true,
                ),
          onLongPressEnd: speed.isEmpty ? null : (_) => onScrub(null),
          onLongPressCancel: speed.isEmpty ? null : () => onScrub(null),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _SpeedPainter(
                speed: speed,
                range: range,
                dark: dark,
                ink: ink,
                soft: soft,
                accent: accent,
                surface: Palette.plate(dark),
                selectedIndex: selectedIndex,
              ),
              size: Size.infinite,
            ),
          ),
        );
      },
    );

    return Paper(
      radius: 28,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: Palette.style == 4
                                  ? 'Manrope'
                                  : Palette.textFonts[Palette.textFont].$1,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                              color: soft,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _HeroValue(
                      value: bytesText(shownDown.round(), perSecond: true),
                      dark: dark,
                      soft: soft,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: ink.withValues(alpha: dark ? .42 : .34),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '↑ ${bytesText(shownUp.round(), perSecond: true)}',
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: Palette.style == 4
                                  ? 'Manrope'
                                  : Palette.textFonts[Palette.textFont].$1,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: ink.withValues(alpha: .82),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        totalText,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: Palette.style == 4
                              ? 'Manrope'
                              : Palette.textFonts[Palette.textFont].$1,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: soft,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (expand) Expanded(child: chart) else SizedBox(height: 185, child: chart),
        ],
      ),
    );
  }
}

class _PingCard extends StatelessWidget {
  const _PingCard({
    required this.samples,
    required this.losses,
    required this.range,
    required this.average,
    required this.periodLost,
    required this.episodes,
    required this.online,
    required this.offline,
    required this.livePing,
    required this.slowAt,
    required this.selectedIndex,
    required this.expand,
    required this.dark,
    required this.ink,
    required this.soft,
    required this.accent,
    required this.ok,
    required this.onScrub,
  });

  final List<int?> samples;
  final List<double> losses;
  final Range range;
  final int? average;
  final int periodLost;
  final List<LossEpisode> episodes;
  final bool online;
  final bool offline;
  final int? livePing;
  final int slowAt;
  final int? selectedIndex;
  final bool expand;
  final bool dark;
  final Color ink;
  final Color soft;
  final Color accent;
  final Color ok;
  final void Function(int? idx, {bool haptic}) onScrub;

  @override
  Widget build(BuildContext context) {
    final answered = samples.whereType<int>().where((v) => v > 0).toList();
    var jitter = 0.0;
    if (answered.length > 1) {
      var diffSum = 0;
      for (var i = 1; i < answered.length; i++) {
        diffSum += (answered[i] - answered[i - 1]).abs();
      }
      jitter = diffSum / (answered.length - 1);
    }
    final maxPing = answered.isEmpty ? null : answered.reduce(math.max);
    final hasLoss = episodes.isNotEmpty || periodLost > 0;
    final scrubbing = selectedIndex != null && selectedIndex! < samples.length;

    String heroText;
    Color? heroColor;
    if (scrubbing) {
      final v = samples[selectedIndex!];
      final l = losses[selectedIndex!];
      if (v == null || (v == 0 && l > 0) || l >= 0.5) {
        heroText = 'потеря';
        heroColor = Palette.alert;
      } else if (v > 0) {
        heroText = '$v мс';
        if (v >= slowAt) heroColor = accent;
      } else {
        heroText = '—';
      }
    } else if (online && offline) {
      heroText = 'нет сети';
      heroColor = Palette.alert;
    } else if (online && livePing != null) {
      heroText = '$livePing мс';
    } else {
      heroText = '—';
    }

    final caption = scrubbing
        ? 'ПИНГ · проба ${selectedIndex! + 1}/${samples.length}'
        : 'ПИНГ';
    final statusDotColor = !online
        ? soft
        : (offline || hasLoss ? Palette.alert : ok);

    final badgeText = !online
        ? 'нет данных'
        : hasLoss
        ? (episodes.isNotEmpty
              ? 'потери · ${episodes.length}'
              : 'потери · $periodLost')
        : '0 потерь';
    final badgeColor = !online ? soft : (hasLoss ? Palette.alert : ok);
    final badgeBg = !online
        ? ink.withValues(alpha: dark ? .08 : .06)
        : badgeColor.withValues(alpha: dark ? .15 : .12);

    final statLine = average == null
        ? 'нет ответов'
        : (range == Range.minute && answered.length > 1
              ? 'ср. $average · ±${jitter.round()} мс'
              : 'ср. $average · макс ${maxPing ?? average} мс');

    final chart = LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth - _PingBars.rightPad;
        final slots = math.max(samples.length, 18);
        final offset = slots - samples.length;
        int? barForDx(double dx) {
          if (samples.isEmpty || width <= 1) return null;
          final slot = width / slots;
          final rawSlot = (dx / slot).floor();
          final idx = rawSlot - offset;
          if (idx < 0) return 0;
          if (idx >= samples.length) return samples.length - 1;
          return idx;
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: samples.isEmpty
              ? null
              : (d) {
                  final idx = barForDx(d.localPosition.dx);
                  if (idx == selectedIndex) {
                    onScrub(null);
                  } else {
                    onScrub(idx, haptic: true);
                  }
                },
          onLongPressStart: samples.isEmpty
              ? null
              : (d) => onScrub(barForDx(d.localPosition.dx), haptic: true),
          onLongPressMoveUpdate: samples.isEmpty
              ? null
              : (d) => onScrub(barForDx(d.localPosition.dx), haptic: true),
          onLongPressEnd: samples.isEmpty ? null : (_) => onScrub(null),
          onLongPressCancel: samples.isEmpty ? null : () => onScrub(null),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PingBars(
                samples: samples,
                losses: losses,
                average: average,
                slowAt: slowAt,
                selectedIndex: selectedIndex,
                dark: dark,
                ink: ink,
                soft: soft,
                accent: accent,
                lost: Palette.alert,
              ),
              size: Size.infinite,
            ),
          ),
        );
      },
    );

    return Paper(
      radius: 28,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: statusDotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: Palette.style == 4
                                  ? 'Manrope'
                                  : Palette.textFonts[Palette.textFont].$1,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                              color: soft,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _HeroValue(
                      value: heroText,
                      dark: dark,
                      soft: soft,
                      color: heroColor,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Container(
                        height: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (online) ...[
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: badgeColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                            ],
                            Text(
                              badgeText,
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: Palette.style == 4
                                    ? 'Manrope'
                                    : Palette.textFonts[Palette.textFont].$1,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: badgeColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        statLine,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: Palette.style == 4
                              ? 'Manrope'
                              : Palette.textFonts[Palette.textFont].$1,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: soft,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (expand) Expanded(child: chart) else SizedBox(height: 145, child: chart),
          if (episodes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              height: 1,
              color: Palette.style == 4
                  ? SoftTokens.divider(dark)
                  : ink.withValues(alpha: .10),
            ),
            const SizedBox(height: 10),
            Text(
              'ПОТЕРИ ЗА СЕССИЮ',
              style: TextStyle(
                fontFamily: Palette.style == 4
                    ? 'Manrope'
                    : Palette.textFonts[Palette.textFont].$1,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: soft,
              ),
            ),
            const SizedBox(height: 4),
            for (final e in episodes.reversed.take(4)) _LossRow(episode: e),
          ],
        ],
      ),
    );
  }
}

class _LossRow extends StatelessWidget {
  const _LossRow({required this.episode});

  final LossEpisode episode;

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _clock(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final m = episode.minutes;
    final lasted = m >= 60 ? '${m ~/ 60} ч ${m % 60} мин' : '$m мин';
    final part = episode.sent == 0 ? 0.0 : episode.lost / episode.sent;
    final percent = part == 0
        ? '0%'
        : part < .001
        ? '<0,1%'
        : '${(part * 100).toStringAsFixed(part < .1 ? 1 : 0).replaceAll('.', ',')}%';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Palette.ink(dark).withValues(alpha: .08)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: Palette.alert,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                m <= 1
                    ? _clock(episode.start)
                    : '${_clock(episode.start)}–${_clock(episode.start.add(Duration(minutes: m)))}',
                maxLines: 1,
                style: mono(context, 14, weight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              lasted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mono(context, 11, colour: soft),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            percent,
            style: mono(context, 13, weight: FontWeight.w800, colour: soft),
          ),
        ],
      ),
    );
  }
}

/// A round number at or over [value] (bytes a second): 1, 2, 5, 10, 20, 50... KB/s.
double _niceMax(double value) {
  if (value <= 1024) return 1024;
  final kb = value / 1024;
  final e = math.pow(10, (math.log(kb) / math.ln10).floor()).toDouble();
  final m = kb / e;
  final nice = m <= 1 ? 1 : (m <= 2 ? 2 : (m <= 5 ? 5 : 10));
  return nice * e * 1024;
}

String _rate(double v) => bytesText(v, perSecond: true);

/// Dual-series smooth Speed chart: accent download curve with vertical gradient fill + subtle upload curve,
/// minimal horizontal hairlines (no vertical grid cage), live endpoint dot, and optional scrub cursor.
class _SpeedPainter extends CustomPainter {
  _SpeedPainter({
    required this.speed,
    required this.range,
    required this.dark,
    required this.ink,
    required this.soft,
    required this.accent,
    required this.surface,
    required this.selectedIndex,
  });

  static const rightPad = 58.0;
  static const bottomPad = 18.0;

  final List<({double down, double up})> speed;
  final Range range;
  final bool dark;
  final Color ink;
  final Color soft;
  final Color accent;
  final Color surface;
  final int? selectedIndex;

  static String ago(double seconds) {
    if (seconds >= 86400) return '-${(seconds / 86400).round()} д';
    if (seconds >= 3600) return '-${(seconds / 3600).round()} ч';
    if (seconds >= 60) return '-${(seconds / 60).round()} м';
    return '-${seconds.round()} с';
  }

  static void paintText(
    Canvas canvas,
    String text,
    Offset at,
    Color colour,
    double size, {
    FontWeight weight = FontWeight.w500,
    double maxAlignRight = -1,
    double alignCenterX = -1,
  }) {
    final fontFam = Palette.style == 4
        ? 'Manrope'
        : Palette.textFonts[Palette.textFont].$1;
    final fontScale = Palette.style == 4
        ? 1.0
        : Palette.textFonts[Palette.textFont].$3;
    final p = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFam,
          fontSize: size * fontScale,
          fontWeight: weight,
          color: colour,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = at.dx;
    if (alignCenterX >= 0) {
      dx = alignCenterX - p.width / 2;
    } else if (maxAlignRight >= 0) {
      dx = maxAlignRight - p.width;
    }
    p.paint(canvas, Offset(dx, at.dy));
    p.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - rightPad;
    final h = size.height - bottomPad;
    if (w <= 12 || h <= 12) return;

    final top = _niceMax(
      speed.fold<double>(0, (m, e) => math.max(m, math.max(e.down, e.up))),
    );
    final grid = Paint()
      ..color = ink.withValues(alpha: dark ? .07 : .08)
      ..strokeWidth = 1;

    // 3 subtle horizontal guide lines (no vertical grid cage, no outer box)
    for (var i = 0; i <= 3; i++) {
      final y = h - h * i / 3;
      canvas.drawLine(Offset(0, y), Offset(w, y), grid);
      if (i > 0) {
        final labelY = (y - 6).clamp(0.0, math.max(0.0, h - 12)).toDouble();
        paintText(canvas, _rate(top * i / 3), Offset(w + 7, labelY), soft, 9.8);
      }
    }

    // Bottom X-axis time labels (3 on narrow, 5 on wider)
    final total = range.slot.inSeconds * range.slots;
    final steps = w < 260 ? 2 : 4;
    for (var i = 0; i <= steps; i++) {
      final x = w * i / steps;
      final label = i == steps ? 'сейчас' : ago(total * (steps - i) / steps);
      if (i == 0) {
        paintText(canvas, label, Offset(0, h + 4), soft, 9.8);
      } else if (i == steps) {
        paintText(canvas, label, Offset(0, h + 4), soft, 9.8, maxAlignRight: w);
      } else {
        paintText(canvas, label, Offset(0, h + 4), soft, 9.8, alignCenterX: x);
      }
    }

    if (speed.length < 2) return;

    Offset at(int i, double Function(({double down, double up})) pick) => Offset(
      w * i / (speed.length - 1),
      h - h * (pick(speed[i]) / top).clamp(0.0, 1.0),
    );

    Path buildSmooth(double Function(({double down, double up})) pick) {
      final p = Path();
      final p0 = at(0, pick);
      p.moveTo(p0.dx, p0.dy);
      for (var i = 1; i < speed.length - 1; i++) {
        final a = at(i, pick);
        final b = at(i + 1, pick);
        p.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      }
      final last = at(speed.length - 1, pick);
      p.lineTo(last.dx, last.dy);
      return p;
    }

    // 1. Subtle upload series
    final upStrokeCol = ink.withValues(alpha: dark ? .36 : .28);
    final upPath = buildSmooth((e) => e.up);
    final upArea = Path.from(upPath)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      upArea,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [ink.withValues(alpha: .06), ink.withValues(alpha: .0)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    canvas.drawPath(
      upPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = upStrokeCol
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // 2. Primary download series
    final dnPath = buildSmooth((e) => e.down);
    final dnArea = Path.from(dnPath)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      dnArea,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: dark ? .28 : .20),
            accent.withValues(alpha: .0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    canvas.drawPath(
      dnPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..color = accent
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // 3. Live endpoint halo or interactive scrub cursor
    if (selectedIndex != null && selectedIndex! < speed.length) {
      final ptDn = at(selectedIndex!, (e) => e.down);
      final ptUp = at(selectedIndex!, (e) => e.up);
      canvas.drawLine(
        Offset(ptDn.dx, 0),
        Offset(ptDn.dx, h),
        Paint()
          ..color = ink.withValues(alpha: .26)
          ..strokeWidth = 1.1,
      );
      if (speed[selectedIndex!].up > 0) {
        canvas.drawCircle(ptUp, 3.0, Paint()..color = upStrokeCol);
      }
      canvas.drawCircle(ptDn, 8.0, Paint()..color = accent.withValues(alpha: .22));
      canvas.drawCircle(ptDn, 4.2, Paint()..color = surface);
      canvas.drawCircle(
        ptDn,
        4.2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.3
          ..color = accent,
      );
    } else {
      final end = at(speed.length - 1, (e) => e.down);
      final safeEnd = Offset(end.dx, math.min(end.dy, h - 3.0));
      canvas.drawCircle(
        safeEnd,
        6.5,
        Paint()..color = accent.withValues(alpha: .22),
      );
      canvas.drawCircle(safeEnd, 3.2, Paint()..color = accent);
    }
  }

  @override
  bool shouldRepaint(_SpeedPainter old) {
    if (old.range != range ||
        old.dark != dark ||
        old.ink != ink ||
        old.soft != soft ||
        old.accent != accent ||
        old.surface != surface ||
        old.selectedIndex != selectedIndex ||
        old.speed.length != speed.length) {
      return true;
    }
    for (var i = 0; i < speed.length; i++) {
      if (old.speed[i].down != speed[i].down ||
          old.speed[i].up != speed[i].up) {
        return true;
      }
    }
    return false;
  }
}

/// Calm capsule ping bars on subtle full-height tracks with a dashed average line and right-side scale.
class _PingBars extends CustomPainter {
  _PingBars({
    required this.samples,
    required this.losses,
    required this.average,
    required this.slowAt,
    required this.selectedIndex,
    required this.dark,
    required this.ink,
    required this.soft,
    required this.accent,
    required this.lost,
  });

  static const rightPad = 58.0;

  final List<int?> samples;
  final List<double> losses;
  final int? average;
  final int slowAt;
  final int? selectedIndex;
  final bool dark;
  final Color ink;
  final Color soft;
  final Color accent;
  final Color lost;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width - rightPad;
    if (width <= 12 || size.height <= 12) return;

    final slots = math.max(samples.length, 18);
    final slot = width / slots;
    final barWidth = (slot * (slots > 40 ? 0.62 : 0.48)).clamp(3.0, 11.0);
    final pillRadius = Radius.circular(barWidth / 2);

    final answered = samples.whereType<int>().where((v) => v > 0).toList()
      ..sort();
    final median = answered.isEmpty ? 50 : answered[answered.length ~/ 2];
    final topVal = answered.isEmpty ? 50 : answered.last;
    final peak = topVal.clamp(50, median * 3 < 50 ? 50 : median * 3).toDouble();

    final grid = Paint()
      ..color = ink.withValues(alpha: dark ? .06 : .07)
      ..strokeWidth = 1;
    canvas.drawLine(Offset.zero, Offset(width, 0), grid);
    final midY = size.height * 0.5;
    canvas.drawLine(Offset(0, midY), Offset(width, midY), grid);

    // Subtle full-height pill tracks
    final trackPaint = Paint()
      ..color = dark
          ? Colors.white.withValues(alpha: .045)
          : Colors.black.withValues(alpha: .045);
    for (var i = 0; i < slots; i++) {
      final x = i * slot + (slot - barWidth) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 0, barWidth, size.height),
          pillRadius,
        ),
        trackPaint,
      );
    }

    // Capsule bars with calm color hierarchy
    final m3Sand = Palette.style == 4 && SoftTokens.m3;
    final classicSand = Palette.style == 4 && !SoftTokens.m3;
    final normalColor = m3Sand
        ? SoftTokens.muted(dark).withValues(alpha: dark ? .78 : .72)
        : classicSand
        ? (dark ? const Color(0xFFA8A39B) : const Color(0xFF56534E))
        : Palette.soft(dark).withValues(alpha: dark ? .78 : .72);
    final hiColor = m3Sand
        ? SoftTokens.ink(dark)
        : classicSand
        ? (dark ? const Color(0xFFE6E1D8) : const Color(0xFF1F1D1B))
        : Palette.ink(dark);
    final slowColor = accent.withValues(alpha: .85);
    final offset = slots - samples.length;

    for (var k = 0; k < samples.length; k++) {
      final i = offset + k;
      final x = i * slot + (slot - barWidth) / 2;
      final sample = samples[k];
      final loss = losses[k].clamp(0.0, 1.0);
      final isHighlighted = selectedIndex == null
          ? k == samples.length - 1
          : selectedIndex == k;

      if (sample != null && sample > 0) {
        final h = (size.height * (sample / peak))
            .clamp(math.min(barWidth, size.height), size.height)
            .toDouble();
        final Color col;
        if (loss > 0) {
          col = lost;
        } else if (sample >= slowAt) {
          col = slowColor;
        } else if (isHighlighted) {
          col = hiColor;
        } else {
          col = normalColor;
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, size.height - h, barWidth, h),
            pillRadius,
          ),
          Paint()..color = col,
        );
      } else if (loss > 0) {
        final h = (size.height * 0.26)
            .clamp(math.min(barWidth, size.height), size.height)
            .toDouble();
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, size.height - h, barWidth, h),
            pillRadius,
          ),
          Paint()..color = lost,
        );
      }
    }

    // Dashed horizontal average line
    double? avgY;
    if (average != null && average! > 0) {
      avgY = size.height * (1 - (average! / peak).clamp(0.0, 1.0));
      final dashPaint = Paint()
        ..color = accent.withValues(alpha: .55)
        ..strokeWidth = 1.3;
      const dash = 4.5;
      const gap = 4.5;
      var x = 0.0;
      while (x < width) {
        final xEnd = math.min(width, x + dash);
        canvas.drawLine(Offset(x, avgY), Offset(xEnd, avgY), dashPaint);
        x += dash + gap;
      }
    }

    // Right-side scale labels (avoiding collision with average label)
    _SpeedPainter.paintText(
      canvas,
      '${peak.round()} мс',
      Offset(width + 7, 0),
      soft,
      9.8,
    );
    final midLabelY = (midY - 6)
        .clamp(0.0, math.max(0.0, size.height - 12))
        .toDouble();
    final avgLabelY = avgY == null
        ? null
        : (avgY - 6).clamp(12.0, math.max(12.0, size.height - 12)).toDouble();
    if (avgLabelY == null || (avgLabelY - midLabelY).abs() >= 13) {
      _SpeedPainter.paintText(
        canvas,
        '${(peak / 2).round()} мс',
        Offset(width + 7, midLabelY),
        soft,
        9.8,
      );
    }
    if (avgLabelY != null) {
      _SpeedPainter.paintText(
        canvas,
        'ср. $average',
        Offset(width + 7, avgLabelY),
        accent.withValues(alpha: .90),
        9.8,
        weight: FontWeight.w700,
      );
    }
  }

  @override
  bool shouldRepaint(_PingBars old) {
    if (old.average != average ||
        old.slowAt != slowAt ||
        old.selectedIndex != selectedIndex ||
        old.dark != dark ||
        old.ink != ink ||
        old.soft != soft ||
        old.accent != accent ||
        old.lost != lost ||
        old.samples.length != samples.length ||
        old.losses.length != losses.length) {
      return true;
    }
    for (var i = 0; i < samples.length; i++) {
      if (old.samples[i] != samples[i] || old.losses[i] != losses[i]) {
        return true;
      }
    }
    return false;
  }
}

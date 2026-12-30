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
    if (hapticsNow && !reduceMotionNow) {
      unawaited(HapticFeedback.selectionClick());
    }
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

    final int? answers;
    final int periodLost;
    if (_range == Range.minute && barSamples.isNotEmpty) {
      var sum = 0;
      var cnt = 0;
      var lost = 0;
      for (final v in barSamples) {
        if (v == null) {
          lost++;
        } else if (v > 0) {
          sum += v;
          cnt++;
        }
      }
      answers = cnt == 0 ? null : (sum / cnt).round();
      periodLost = lost;
    } else {
      answers = lossTotal.average;
      periodLost = lossTotal.lost;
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
            periodLost: periodLost,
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
    Range rangeAt(double dx, double width) {
      if (width <= 1) return range;
      final idx = ((dx / width) * Range.values.length)
          .floor()
          .clamp(0, Range.values.length - 1);
      return Range.values[idx];
    }

    Widget wrapSwipe(Widget child) => LayoutBuilder(
      builder: (context, box) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (d) =>
            onSelect(rangeAt(d.localPosition.dx, box.maxWidth)),
        onHorizontalDragUpdate: (d) =>
            onSelect(rangeAt(d.localPosition.dx, box.maxWidth)),
        child: child,
      ),
    );

    if (Palette.style == 4 && SoftTokens.m3) {
      final rawAccent = Palette.mark(dark);
      final tonalBg = SoftTokens.tonalContainer(dark, rawAccent);
      final onTonal = SoftTokens.onTonalContainer(dark, rawAccent);
      final well = SoftTokens.well(dark);
      return wrapSwipe(
        SizedBox(
          height: 40,
          child: Row(
          children: [
            for (final (i, r) in Range.values.indexed) ...[
              Expanded(
                child: SoftPress(
                  pressedScale: 0.94,
                  haptic: false,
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
      ),
      );
    }
    if (Palette.style == 4) {
      final idx = Range.values.indexOf(range);
      final count = Range.values.length;
      final alignX = count <= 1 ? 0.0 : -1.0 + 2.0 * idx / (count - 1);
      return wrapSwipe(
        SoftRecessed(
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
                      haptic: false,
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
      ),
      );
    }

    return wrapSwipe(
      Row(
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
    ),
    );
  }
}

class _HeroValue extends StatefulWidget {
  const _HeroValue({
    required this.value,
    required this.dark,
    required this.soft,
    this.color,
    this.numericValue,
  });

  final String value;
  final bool dark;
  final Color soft;
  final Color? color;
  final double? numericValue;

  @override
  State<_HeroValue> createState() => _HeroValueState();
}

class _HeroValueState extends State<_HeroValue> {
  int _dir = 1;

  @override
  void didUpdateWidget(covariant _HeroValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.numericValue;
    final prev = oldWidget.numericValue;
    if (next != null && prev != null && next != prev) {
      _dir = next > prev ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final dark = widget.dark;
    final soft = widget.soft;
    final color = widget.color;
    final i = value.lastIndexOf(' ');
    final hasUnit =
        i > 0 && value != 'нет сети' && value != 'потеря' && value != '—';
    final figure = hasUnit ? value.substring(0, i) : value;
    final unit = hasUnit ? value.substring(i + 1) : '';
    final isSand = Palette.style == 4;
    final figKey = ValueKey<String>(figure);
    final figureText = Text(
      figure,
      key: figKey,
      maxLines: 1,
      style: TextStyle(
        fontFamily: isSand ? 'Manrope' : 'Unbounded',
        fontWeight: FontWeight.w800,
        fontSize: hasUnit ? (isSand ? 30 : 28) : (isSand ? 22 : 20),
        letterSpacing: isSand ? -0.9 : -0.3,
        color: color ?? Palette.ink(dark),
        height: 1.05,
      ),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRect(
            child: AnimatedSwitcher(
              duration: reduceMotionNow
                  ? Duration.zero
                  : const Duration(milliseconds: 170),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeOutCubic,
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previousChildren, ?currentChild],
              ),
              transitionBuilder: (child, animation) {
                if (reduceMotionNow) return child;
                final isIncoming = child.key == figKey;
                final offsetTween = isIncoming
                    ? Tween<Offset>(
                        begin: Offset(0, _dir * 0.36),
                        end: Offset.zero,
                      )
                    : Tween<Offset>(
                        begin: Offset(0, -_dir * 0.30),
                        end: Offset.zero,
                      );
                return SlideTransition(
                  position: offsetTween.animate(animation),
                  child: FadeTransition(opacity: animation, child: child),
                );
              },
              child: figureText,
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

    final chart = _AnimatedSpeedChart(
      speed: speed,
      range: range,
      dark: dark,
      ink: ink,
      soft: soft,
      accent: accent,
      surface: Palette.plate(dark),
      selectedIndex: selectedIndex,
      onScrub: onScrub,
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
                      numericValue: shownDown,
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
    final hasLoss = periodLost > 0;
    final scrubbing = selectedIndex != null && selectedIndex! < samples.length;

    String heroText;
    double? heroNumeric;
    Color? heroColor;
    if (scrubbing) {
      final v = samples[selectedIndex!];
      final l = losses[selectedIndex!];
      if (v == null || (v == 0 && l > 0) || l >= 0.5) {
        heroText = 'потеря';
        heroColor = Palette.alert;
      } else if (v > 0) {
        heroText = '$v мс';
        heroNumeric = v.toDouble();
        if (v >= slowAt) heroColor = accent;
      } else {
        heroText = '—';
      }
    } else if (online && offline) {
      heroText = 'нет сети';
      heroColor = Palette.alert;
    } else if (online && livePing != null) {
      heroText = '$livePing мс';
      heroNumeric = livePing!.toDouble();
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
        : (hasLoss ? 'потери · $periodLost' : '0 потерь');
    final badgeColor = !online ? soft : (hasLoss ? Palette.alert : ok);
    final badgeBg = !online
        ? ink.withValues(alpha: dark ? .08 : .06)
        : badgeColor.withValues(alpha: dark ? .15 : .12);

    final statLine = average == null
        ? 'нет ответов'
        : (range == Range.minute && answered.length > 1
              ? 'ср. $average · ±${jitter.round()} мс'
              : 'ср. $average · макс ${maxPing ?? average} мс');

    final chart = _AnimatedPingBars(
      samples: samples,
      losses: losses,
      average: average,
      slowAt: slowAt,
      selectedIndex: selectedIndex,
      dark: dark,
      ink: ink,
      soft: soft,
      accent: accent,
      surface: Palette.plate(dark),
      lost: Palette.alert,
      onScrub: onScrub,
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
                      numericValue: heroNumeric,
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
            Row(
              children: [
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
                const Spacer(),
                Text(
                  episodes.length > 4
                      ? '4 из ${episodes.length}'
                      : '${episodes.length}',
                  style: TextStyle(
                    fontFamily: Palette.style == 4
                        ? 'Manrope'
                        : Palette.textFonts[Palette.textFont].$1,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: soft,
                  ),
                ),
              ],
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
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    m <= 1
                        ? _clock(episode.start)
                        : '${_clock(episode.start)}–${_clock(episode.start.add(Duration(minutes: m)))}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(context, 14, weight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  lasted,
                  maxLines: 1,
                  style: mono(context, 11, colour: soft),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            percent,
            textAlign: TextAlign.right,
            style: mono(context, 13, weight: FontWeight.w800, colour: soft),
          ),
        ],
      ),
    );
  }
}

/// Clean display-unit ceiling for the Speed chart (bytes/s) so both top and mid (top / 2) grid labels are crisp round numbers.
double niceSpeedMax(double value) {
  if (value <= 0) return 2048;
  final v = value * 1.15;
  const kb = 1024.0;
  const mb = 1024.0 * 1024.0;
  const gb = 1024.0 * 1024.0 * 1024.0;
  final double unit;
  if (v < kb) {
    unit = 1;
  } else if (v < mb) {
    unit = kb;
  } else if (v < gb) {
    unit = mb;
  } else {
    unit = gb;
  }
  final x = v / unit;
  final e = math.pow(10, (math.log(x) / math.ln10).floor()).toDouble();
  final m = x / e;
  const steps = [1, 2, 3, 4, 6, 8, 10];
  var nice = 10;
  for (final s in steps) {
    if (m <= s + 1e-9) {
      nice = s;
      break;
    }
  }
  final val = nice * e;
  if (val >= 1000 && unit < gb) return unit * 1024.0;
  return val * unit;
}

/// Clean round ceiling for the Ping chart (ms); every returned step divides cleanly by 2.
double nicePingMax(double value) {
  final v = math.max(50.0, value) * 1.15;
  const steps = [60, 80, 100, 120, 160, 200, 240, 300, 400, 500, 600, 800, 1000];
  for (final s in steps) {
    if (v <= s) return s.toDouble();
  }
  return (v / 200.0).ceil() * 200.0;
}

/// Outlier-resistant ceiling for the Ping bar chart so one extreme spike does not crush normal bars flat.
double pingChartPeak(List<int?> samples) {
  final pos = [
    for (final v in samples)
      if (v != null && v > 0) v,
  ]..sort();
  if (pos.isEmpty) return nicePingMax(50.0);
  if (pos.length < 5) return nicePingMax(pos.last.toDouble());
  final refIdx = ((pos.length - 1) * 0.90).ceil().clamp(0, pos.length - 2);
  final ref = pos[refIdx];
  if (pos.last > math.max(ref, 120) * 2.5) {
    return nicePingMax(math.max(ref * 1.25, 200.0));
  }
  return nicePingMax(pos.last.toDouble());
}

String _rate(double v) => bytesText(v, perSecond: true);

class _AnimatedSpeedChart extends StatefulWidget {
  const _AnimatedSpeedChart({
    required this.speed,
    required this.range,
    required this.dark,
    required this.ink,
    required this.soft,
    required this.accent,
    required this.surface,
    required this.selectedIndex,
    required this.onScrub,
  });

  final List<({double down, double up})> speed;
  final Range range;
  final bool dark;
  final Color ink;
  final Color soft;
  final Color accent;
  final Color surface;
  final int? selectedIndex;
  final void Function(int? idx, {bool haptic}) onScrub;

  @override
  State<_AnimatedSpeedChart> createState() => _AnimatedSpeedChartState();
}

class _AnimatedSpeedChartState extends State<_AnimatedSpeedChart>
    with TickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final AnimationController _scrubMoveCtrl;
  late final AnimationController _scrubVisCtrl;
  double _fromScrubIdx = 0.0;
  double _toScrubIdx = 0.0;
  late List<({double down, double up})> _fromSpeed;
  late List<({double down, double up})> _toSpeed;
  List<({double down, double up})>? _slideStrip;
  bool _sliding = false;
  late double _fromTop;
  late double _toTop;

  static double _maxOf(List<({double down, double up})> s) =>
      s.fold<double>(0, (m, e) => math.max(m, math.max(e.down, e.up)));

  static bool _allZero(List<({double down, double up})> s) {
    for (final e in s) {
      if (e.down > 0.01 || e.up > 0.01) return false;
    }
    return true;
  }

  static bool _sameSeries(
    List<({double down, double up})> a,
    List<({double down, double up})> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i].down - b[i].down).abs() > 0.01 ||
          (a[i].up - b[i].up).abs() > 0.01) {
        return false;
      }
    }
    return true;
  }

  static bool _isOneSlotShift(
    List<({double down, double up})> prev,
    List<({double down, double up})> next,
  ) {
    if (prev.length != next.length || next.length < 4) return false;
    for (var i = 0; i < next.length - 2; i++) {
      if ((prev[i + 1].down - next[i].down).abs() >= 0.5 ||
          (prev[i + 1].up - next[i].up).abs() >= 0.5) {
        return false;
      }
    }
    return !_allZero(prev) || !_allZero(next);
  }

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: 1.0,
    );
    _scrubMoveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 115),
      value: 1.0,
    );
    _scrubVisCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      value: widget.selectedIndex != null ? 1.0 : 0.0,
    );
    if (widget.selectedIndex != null) {
      _fromScrubIdx = widget.selectedIndex!.toDouble();
      _toScrubIdx = widget.selectedIndex!.toDouble();
    }
    _fromSpeed = List.of(widget.speed);
    _toSpeed = List.of(widget.speed);
    final top = niceSpeedMax(_maxOf(widget.speed));
    _fromTop = top;
    _toTop = top;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scrubMoveCtrl.dispose();
    _scrubVisCtrl.dispose();
    super.dispose();
  }

  double _currentScrubIdx() {
    final t = Curves.easeOutCubic.transform(_scrubMoveCtrl.value);
    return _fromScrubIdx + (_toScrubIdx - _fromScrubIdx) * t;
  }

  double get _t => Curves.easeOutCubic.transform(_ctrl.value);

  double _currentTop() => _fromTop + (_toTop - _fromTop) * _t;

  List<({double down, double up})> _currentSeries() {
    if (_ctrl.value >= 1.0 || _sliding || _fromSpeed.length != _toSpeed.length) {
      return _toSpeed;
    }
    final t = _t;
    return [
      for (var i = 0; i < _toSpeed.length; i++)
        (
          down: _fromSpeed[i].down + (_toSpeed[i].down - _fromSpeed[i].down) * t,
          up: _fromSpeed[i].up + (_toSpeed[i].up - _fromSpeed[i].up) * t,
        ),
    ];
  }

  @override
  void didUpdateWidget(covariant _AnimatedSpeedChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      final prevIdx = oldWidget.selectedIndex;
      final nextIdx = widget.selectedIndex;
      if (nextIdx != null && prevIdx == null) {
        _fromScrubIdx = nextIdx.toDouble();
        _toScrubIdx = nextIdx.toDouble();
        _scrubMoveCtrl.value = 1.0;
        if (reduceMotionNow) {
          _scrubVisCtrl.value = 1.0;
        } else {
          _scrubVisCtrl.forward();
        }
      } else if (nextIdx != null && prevIdx != null) {
        if (reduceMotionNow) {
          _fromScrubIdx = nextIdx.toDouble();
          _toScrubIdx = nextIdx.toDouble();
          _scrubMoveCtrl.value = 1.0;
          _scrubVisCtrl.value = 1.0;
        } else {
          _fromScrubIdx = _currentScrubIdx();
          _toScrubIdx = nextIdx.toDouble();
          _scrubMoveCtrl.forward(from: 0.0);
          if (_scrubVisCtrl.value < 1.0 &&
              _scrubVisCtrl.status != AnimationStatus.forward) {
            _scrubVisCtrl.forward();
          }
        }
      } else if (nextIdx == null && prevIdx != null) {
        final cur = _currentScrubIdx();
        _fromScrubIdx = cur;
        _toScrubIdx = cur;
        _scrubMoveCtrl.value = 1.0;
        if (reduceMotionNow) {
          _scrubVisCtrl.value = 0.0;
        } else {
          _scrubVisCtrl.reverse();
        }
      }
    }

    final next = widget.speed;
    final nextTop = niceSpeedMax(_maxOf(next));
    final rangeChanged = widget.range != oldWidget.range;
    final dataChanged = !_sameSeries(_toSpeed, next);
    final topChanged = (nextTop - _toTop).abs() > 0.01;

    if (!rangeChanged && !dataChanged && !topChanged) return;

    // Never wake a ticker for idle all-zero rebuilds.
    if (!rangeChanged && _allZero(_toSpeed) && _allZero(next) && !topChanged) {
      _fromSpeed = List.of(next);
      _toSpeed = List.of(next);
      _slideStrip = null;
      _sliding = false;
      return;
    }

    if (reduceMotionNow || widget.selectedIndex != null) {
      _sliding = false;
      _slideStrip = null;
      _fromSpeed = List.of(next);
      _toSpeed = List.of(next);
      _fromTop = nextTop;
      _toTop = nextTop;
      _ctrl.value = 1.0;
      return;
    }

    final prevTop = _currentTop();
    final prevSeries = _toSpeed;

    if (!rangeChanged && _isOneSlotShift(prevSeries, next)) {
      _sliding = true;
      _slideStrip = [prevSeries.first, ...next];
      _fromSpeed = List.of(prevSeries);
      _toSpeed = List.of(next);
      _fromTop = prevTop;
      _toTop = nextTop;
      _ctrl.forward(from: 0.0);
      return;
    }

    _sliding = false;
    _slideStrip = null;
    _fromSpeed = List.of(_currentSeries());
    _toSpeed = List.of(next);
    _fromTop = prevTop;
    _toTop = nextTop;
    _ctrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final chartW = c.maxWidth - _SpeedPainter.rightPad;
        final scrubActive = widget.selectedIndex != null && widget.speed.isNotEmpty;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: widget.speed.isEmpty
              ? null
              : (d) {
                  final idx = _indexForDx(
                    d.localPosition.dx,
                    chartW,
                    widget.speed.length,
                  );
                  if (idx == widget.selectedIndex) {
                    widget.onScrub(null);
                  } else {
                    widget.onScrub(idx, haptic: true);
                  }
                },
          onHorizontalDragStart: !scrubActive
              ? null
              : (d) => widget.onScrub(
                  _indexForDx(d.localPosition.dx, chartW, widget.speed.length),
                  haptic: true,
                ),
          onHorizontalDragUpdate: !scrubActive
              ? null
              : (d) => widget.onScrub(
                  _indexForDx(d.localPosition.dx, chartW, widget.speed.length),
                  haptic: true,
                ),
          onHorizontalDragEnd: !scrubActive
              ? null
              : (_) => widget.onScrub(null),
          onHorizontalDragCancel: !scrubActive
              ? null
              : () => widget.onScrub(null),
          onLongPressStart: widget.speed.isEmpty
              ? null
              : (d) => widget.onScrub(
                  _indexForDx(d.localPosition.dx, chartW, widget.speed.length),
                  haptic: true,
                ),
          onLongPressMoveUpdate: widget.speed.isEmpty
              ? null
              : (d) => widget.onScrub(
                  _indexForDx(d.localPosition.dx, chartW, widget.speed.length),
                  haptic: true,
                ),
          onLongPressEnd: widget.speed.isEmpty
              ? null
              : (_) => widget.onScrub(null),
          onLongPressCancel: widget.speed.isEmpty
              ? null
              : () => widget.onScrub(null),
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([_ctrl, _scrubMoveCtrl, _scrubVisCtrl]),
              builder: (context, _) {
                final t = _t;
                final slideActive =
                    _sliding && _slideStrip != null && _ctrl.value < 1.0;
                final vis = Curves.easeOutCubic.transform(_scrubVisCtrl.value);
                final sIdx = vis > 0.01 ? _currentScrubIdx() : null;
                return CustomPaint(
                  painter: _SpeedPainter(
                    speed: _currentSeries(),
                    slideStrip: slideActive ? _slideStrip : null,
                    slideProgress: slideActive ? t : 1.0,
                    top: _currentTop(),
                    range: widget.range,
                    dark: widget.dark,
                    ink: widget.ink,
                    soft: widget.soft,
                    accent: widget.accent,
                    surface: widget.surface,
                    scrubIndex: sIdx,
                    scrubVis: vis,
                  ),
                  size: Size.infinite,
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Dual-series monotone cubic Speed chart: accent download curve with vertical gradient fill + subtle thin upload
/// stroke, 2 clean horizontal intervals (no vertical cage), live endpoint dot locked onto the curve, and optional
/// smooth horizontal slide animation.
class _SpeedPainter extends CustomPainter {
  _SpeedPainter({
    required this.speed,
    required this.top,
    required this.range,
    required this.dark,
    required this.ink,
    required this.soft,
    required this.accent,
    required this.surface,
    this.scrubIndex,
    this.scrubVis = 0.0,
    this.slideStrip,
    this.slideProgress = 1.0,
  });

  static const rightPad = 58.0;
  static const topPad = 6.0;
  static const basePad = 4.0;
  static const bottomPad = 22.0;

  final List<({double down, double up})> speed;
  final List<({double down, double up})>? slideStrip;
  final double slideProgress;
  final double top;
  final Range range;
  final bool dark;
  final Color ink;
  final Color soft;
  final Color accent;
  final Color surface;
  final double? scrubIndex;
  final double scrubVis;

  static String ago(double seconds) {
    if (seconds >= 86400) return '-${(seconds / 86400).round()} д';
    if (seconds >= 3600) return '-${(seconds / 3600).round()} ч';
    if (seconds >= 60) return '-${(seconds / 60).round()} м';
    return '-${seconds.round()} с';
  }

  /// Fritsch–Carlson monotone cubic Hermite spline: passes exactly through every point with zero overshoot.
  static Path buildMonotonePath(List<Offset> pts) {
    final p = Path();
    final n = pts.length;
    if (n < 2) return p;
    p.moveTo(pts[0].dx, pts[0].dy);
    if (n == 2) {
      p.lineTo(pts[1].dx, pts[1].dy);
      return p;
    }
    final slopes = _monotoneTangents(pts);
    for (var i = 0; i < n - 1; i++) {
      final dx = pts[i + 1].dx - pts[i].dx;
      final c1 = Offset(pts[i].dx + dx / 3, pts[i].dy + slopes[i] * dx / 3);
      final c2 = Offset(
        pts[i + 1].dx - dx / 3,
        pts[i + 1].dy - slopes[i + 1] * dx / 3,
      );
      p.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, pts[i + 1].dx, pts[i + 1].dy);
    }
    return p;
  }

  static List<double> _monotoneTangents(List<Offset> pts) {
    final n = pts.length;
    final d = List<double>.filled(n - 1, 0.0);
    for (var i = 0; i < n - 1; i++) {
      final dx = pts[i + 1].dx - pts[i].dx;
      d[i] = dx.abs() < 1e-9 ? 0.0 : (pts[i + 1].dy - pts[i].dy) / dx;
    }
    final m = List<double>.filled(n, 0.0);
    m[0] = d[0];
    m[n - 1] = d[n - 2];
    for (var i = 1; i < n - 1; i++) {
      m[i] = d[i - 1] * d[i] <= 0 ? 0.0 : (d[i - 1] + d[i]) / 2.0;
    }
    for (var i = 0; i < n - 1; i++) {
      if (d[i] == 0.0) {
        m[i] = 0.0;
        m[i + 1] = 0.0;
      } else {
        final a = m[i] / d[i];
        final b = m[i + 1] / d[i];
        final s = a * a + b * b;
        if (s > 9.0) {
          final tau = 3.0 / math.sqrt(s);
          m[i] = tau * a * d[i];
          m[i + 1] = tau * b * d[i];
        }
      }
    }
    return m;
  }

  static Offset _sampleCubicAtX(List<Offset> pts, List<double> slopes, double x) {
    if (pts.length < 2) return pts.first;
    var seg = pts.length - 2;
    for (var i = 0; i < pts.length - 1; i++) {
      if (x <= pts[i + 1].dx) {
        seg = i;
        break;
      }
    }
    final p0 = pts[seg];
    final p1 = pts[seg + 1];
    final dx = p1.dx - p0.dx;
    if (dx.abs() < 1e-9) return p1;
    final u = ((x - p0.dx) / dx).clamp(0.0, 1.0);
    final h00 = (1 + 2 * u) * (1 - u) * (1 - u);
    final h10 = u * (1 - u) * (1 - u);
    final h01 = u * u * (3 - 2 * u);
    final h11 = u * u * (u - 1);
    final y = h00 * p0.dy + h10 * dx * slopes[seg] + h01 * p1.dy + h11 * dx * slopes[seg + 1];
    return Offset(x, y);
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
    final plotH = h - topPad - basePad;
    if (w <= 12 || plotH <= 12) return;

    final safeTop = top <= 0 ? 2048.0 : top;
    final baseY = h - basePad;
    double yFor(double v) => baseY - plotH * (v / safeTop).clamp(0.0, 1.0);

    final grid = Paint()
      ..color = ink.withValues(alpha: dark ? .07 : .08)
      ..strokeWidth = 1;

    // 2 clean horizontal intervals (3 hairlines: baseline, mid, top)
    final ys = [baseY, topPad + plotH / 2, topPad];
    for (var i = 0; i < ys.length; i++) {
      final y = ys[i];
      canvas.drawLine(Offset(0, y), Offset(w, y), grid);
      if (i > 0) {
        final labelY = (y - 6).clamp(0.0, math.max(0.0, h - 12)).toDouble();
        paintText(
          canvas,
          _rate(i == 1 ? safeTop / 2 : safeTop),
          Offset(w + 7, labelY),
          soft,
          9.8,
        );
      }
    }

    // Bottom X-axis time labels (3 on narrow, 5 on wider)
    final total = range.slot.inSeconds * range.slots;
    final steps = w < 260 ? 2 : 4;
    for (var i = 0; i <= steps; i++) {
      final x = w * i / steps;
      final label = i == steps ? 'сейчас' : ago(total * (steps - i) / steps);
      if (i == 0) {
        paintText(canvas, label, Offset(0, h + 5), soft, 9.8);
      } else if (i == steps) {
        paintText(canvas, label, Offset(0, h + 5), soft, 9.8, maxAlignRight: w);
      } else {
        paintText(canvas, label, Offset(0, h + 5), soft, 9.8, alignCenterX: x);
      }
    }

    final strip = slideStrip;
    final series = strip ?? speed;
    if (series.length < 2) return;

    final int nSlots = strip != null ? strip.length - 1 : series.length;
    final stepX = w / (nSlots - 1);
    double xFor(int k) => strip != null ? (k - slideProgress) * stepX : k * stepX;

    final dnPts = [
      for (var k = 0; k < series.length; k++) Offset(xFor(k), yFor(series[k].down)),
    ];
    final upPts = [
      for (var k = 0; k < series.length; k++) Offset(xFor(k), yFor(series[k].up)),
    ];

    final dnPath = buildMonotonePath(dnPts);
    final upPath = buildMonotonePath(upPts);
    final upStrokeCol = ink.withValues(alpha: dark ? .28 : .22);

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h));

    // 1. Subtle thin upload stroke (no competing area fill)
    canvas.drawPath(
      upPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = upStrokeCol
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // 2. Primary download monotone spline + clean vertical gradient fill
    final dnArea = Path.from(dnPath)
      ..lineTo(dnPts.last.dx, baseY)
      ..lineTo(dnPts.first.dx, baseY)
      ..close();
    canvas.drawPath(
      dnArea,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: dark ? .26 : .18),
            accent.withValues(alpha: .0),
          ],
        ).createShader(Rect.fromLTWH(0, topPad, w, plotH)),
    );
    canvas.drawPath(
      dnPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = accent
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore();

    // Helper to draw a dashed vertical scrub guide and compact floating pill tooltip.
    void drawDashedVertical(double x, double yTop, double yBottom, double alpha) {
      final p = Paint()
        ..color = ink.withValues(alpha: alpha)
        ..strokeWidth = 1.1;
      var y = yTop;
      while (y < yBottom) {
        final yEnd = math.min(yBottom, y + 4.0);
        canvas.drawLine(Offset(x, y), Offset(x, yEnd), p);
        y += 8.0;
      }
    }

    void drawTooltipPill(
      String text,
      double centerX,
      double topY,
      Color bg,
      Color fg,
      double vis,
    ) {
      final fontFam = Palette.style == 4
          ? 'Manrope'
          : Palette.textFonts[Palette.textFont].$1;
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: fontFam,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: fg.withValues(alpha: vis),
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pillW = tp.width + 16.0;
      const pillH = 21.0;
      final left = (centerX - pillW / 2)
          .clamp(2.0, math.max(2.0, w - pillW - 2.0))
          .toDouble();
      final rect = Rect.fromLTWH(left, topY, pillW, pillH);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(10)),
        Paint()..color = bg.withValues(alpha: 0.92 * vis),
      );
      tp.paint(canvas, Offset(left + 8.0, topY + (pillH - tp.height) / 2));
      tp.dispose();
    }

    // 3. Live endpoint halo locked onto the curve, dimmed while scrubbing; smooth spring-tracked scrub cursor + pill.
    final liveAlpha = (1.0 - scrubVis).clamp(0.0, 1.0);
    if (liveAlpha > 0.01) {
      final Offset end = strip != null
          ? _sampleCubicAtX(dnPts, _monotoneTangents(dnPts), w)
          : dnPts.last;
      canvas.drawCircle(
        end,
        6.5,
        Paint()..color = accent.withValues(alpha: .22 * liveAlpha),
      );
      canvas.drawCircle(
        end,
        3.2,
        Paint()..color = accent.withValues(alpha: liveAlpha),
      );
    }

    if (scrubVis > 0.01 && scrubIndex != null && speed.length >= 2) {
      final x = (scrubIndex! * (w / (speed.length - 1))).clamp(0.0, w);
      final basePts = strip != null
          ? [
              for (var k = 0; k < speed.length; k++)
                Offset(k * (w / (speed.length - 1)), yFor(speed[k].down)),
            ]
          : dnPts;
      final ptDn = _sampleCubicAtX(basePts, _monotoneTangents(basePts), x);
      final nearestIdx = scrubIndex!.round().clamp(0, speed.length - 1);
      final ptUp = Offset(x, yFor(speed[nearestIdx].up));

      drawDashedVertical(x, topPad, baseY, 0.28 * scrubVis);
      if (speed[nearestIdx].up > 0) {
        canvas.drawCircle(
          ptUp,
          2.8,
          Paint()..color = upStrokeCol.withValues(alpha: upStrokeCol.a * scrubVis),
        );
      }
      final markerScale = 0.65 + 0.35 * scrubVis;
      canvas.drawCircle(
        ptDn,
        8.0 * markerScale,
        Paint()..color = accent.withValues(alpha: .22 * scrubVis),
      );
      canvas.drawCircle(
        ptDn,
        4.2 * markerScale,
        Paint()..color = surface.withValues(alpha: scrubVis),
      );
      canvas.drawCircle(
        ptDn,
        4.2 * markerScale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.3
          ..color = accent.withValues(alpha: scrubVis),
      );

      final tipTop = ptDn.dy < topPad + 28.0
          ? math.min(baseY - 22.0, ptDn.dy + 11.0)
          : ptDn.dy - 31.0;
      drawTooltipPill(
        _rate(speed[nearestIdx].down),
        x,
        tipTop.clamp(0.0, math.max(0.0, h - 22.0)).toDouble(),
        ink,
        surface,
        scrubVis,
      );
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
        old.scrubIndex != scrubIndex ||
        (old.scrubVis - scrubVis).abs() > 0.005 ||
        (old.top - top).abs() > 0.01 ||
        old.slideProgress != slideProgress ||
        old.slideStrip != slideStrip ||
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

class _AnimatedPingBars extends StatefulWidget {
  const _AnimatedPingBars({
    required this.samples,
    required this.losses,
    required this.average,
    required this.slowAt,
    required this.selectedIndex,
    required this.dark,
    required this.ink,
    required this.soft,
    required this.accent,
    required this.surface,
    required this.lost,
    required this.onScrub,
  });

  final List<int?> samples;
  final List<double> losses;
  final int? average;
  final int slowAt;
  final int? selectedIndex;
  final bool dark;
  final Color ink;
  final Color soft;
  final Color accent;
  final Color surface;
  final Color lost;
  final void Function(int? idx, {bool haptic}) onScrub;

  @override
  State<_AnimatedPingBars> createState() => _AnimatedPingBarsState();
}

class _AnimatedPingBarsState extends State<_AnimatedPingBars>
    with TickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final AnimationController _scrubMoveCtrl;
  late final AnimationController _scrubVisCtrl;
  double _fromScrubIdx = 0.0;
  double _toScrubIdx = 0.0;
  late double _fromPeak;
  late double _toPeak;
  late List<double> _fromValues;
  late List<double> _toValues;

  static double _peakOf(List<int?> samples) => pingChartPeak(samples);

  static List<double> _valuesOf(
    List<int?> samples,
    List<double> losses,
    double peak,
  ) {
    final slots = math.max(samples.length, 18);
    final offset = slots - samples.length;
    final out = List<double>.filled(slots, 0.0);
    for (var k = 0; k < samples.length; k++) {
      final s = samples[k];
      final l = losses[k].clamp(0.0, 1.0);
      if (s != null && s > 0) {
        out[offset + k] = s.toDouble();
      } else if (l > 0) {
        out[offset + k] = peak * 0.26;
      }
    }
    return out;
  }

  static bool _sameInts(List<int?> a, List<int?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameDoubles(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 0.001) return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: 1.0,
    );
    _scrubMoveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 115),
      value: 1.0,
    );
    _scrubVisCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      value: widget.selectedIndex != null ? 1.0 : 0.0,
    );
    if (widget.selectedIndex != null) {
      _fromScrubIdx = widget.selectedIndex!.toDouble();
      _toScrubIdx = widget.selectedIndex!.toDouble();
    }
    _toPeak = _peakOf(widget.samples);
    _fromPeak = _toPeak;
    _toValues = _valuesOf(widget.samples, widget.losses, _toPeak);
    _fromValues = List.of(_toValues);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scrubMoveCtrl.dispose();
    _scrubVisCtrl.dispose();
    super.dispose();
  }

  double _currentScrubIdx() {
    final t = Curves.easeOutCubic.transform(_scrubMoveCtrl.value);
    return _fromScrubIdx + (_toScrubIdx - _fromScrubIdx) * t;
  }

  double get _t => Curves.easeOutCubic.transform(_ctrl.value);

  double _currentPeak() => _fromPeak + (_toPeak - _fromPeak) * _t;

  List<double> _currentValues() {
    if (_ctrl.value >= 1.0) return _toValues;
    final t = _t;
    final n = _toValues.length;
    final out = List<double>.filled(n, 0.0);
    for (var i = 0; i < n; i++) {
      final a = i < _fromValues.length ? _fromValues[i] : 0.0;
      out[i] = a + (_toValues[i] - a) * t;
    }
    return out;
  }

  @override
  void didUpdateWidget(covariant _AnimatedPingBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      final prevIdx = oldWidget.selectedIndex;
      final nextIdx = widget.selectedIndex;
      if (nextIdx != null && prevIdx == null) {
        _fromScrubIdx = nextIdx.toDouble();
        _toScrubIdx = nextIdx.toDouble();
        _scrubMoveCtrl.value = 1.0;
        if (reduceMotionNow) {
          _scrubVisCtrl.value = 1.0;
        } else {
          _scrubVisCtrl.forward();
        }
      } else if (nextIdx != null && prevIdx != null) {
        if (reduceMotionNow) {
          _fromScrubIdx = nextIdx.toDouble();
          _toScrubIdx = nextIdx.toDouble();
          _scrubMoveCtrl.value = 1.0;
          _scrubVisCtrl.value = 1.0;
        } else {
          _fromScrubIdx = _currentScrubIdx();
          _toScrubIdx = nextIdx.toDouble();
          _scrubMoveCtrl.forward(from: 0.0);
          if (_scrubVisCtrl.value < 1.0 &&
              _scrubVisCtrl.status != AnimationStatus.forward) {
            _scrubVisCtrl.forward();
          }
        }
      } else if (nextIdx == null && prevIdx != null) {
        final cur = _currentScrubIdx();
        _fromScrubIdx = cur;
        _toScrubIdx = cur;
        _scrubMoveCtrl.value = 1.0;
        if (reduceMotionNow) {
          _scrubVisCtrl.value = 0.0;
        } else {
          _scrubVisCtrl.reverse();
        }
      }
    }

    final changed = !_sameInts(oldWidget.samples, widget.samples) ||
        !_sameDoubles(oldWidget.losses, widget.losses);
    if (!changed) return;

    final nextPeak = _peakOf(widget.samples);
    final nextValues = _valuesOf(widget.samples, widget.losses, nextPeak);
    if (reduceMotionNow) {
      _fromPeak = nextPeak;
      _toPeak = nextPeak;
      _fromValues = List.of(nextValues);
      _toValues = List.of(nextValues);
      _ctrl.value = 1.0;
      return;
    }
    _fromPeak = _currentPeak();
    _toPeak = nextPeak;
    _fromValues = _currentValues();
    _toValues = nextValues;
    _ctrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth - _PingBars.rightPad;
        final slots = math.max(widget.samples.length, 18);
        final offset = slots - widget.samples.length;
        int? barForDx(double dx) {
          if (widget.samples.isEmpty || width <= 1) return null;
          final slot = width / slots;
          final rawSlot = (dx / slot).floor();
          final idx = rawSlot - offset;
          if (idx < 0) return 0;
          if (idx >= widget.samples.length) return widget.samples.length - 1;
          return idx;
        }

        final scrubActive = widget.selectedIndex != null && widget.samples.isNotEmpty;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: widget.samples.isEmpty
              ? null
              : (d) {
                  final idx = barForDx(d.localPosition.dx);
                  if (idx == widget.selectedIndex) {
                    widget.onScrub(null);
                  } else {
                    widget.onScrub(idx, haptic: true);
                  }
                },
          onHorizontalDragStart: !scrubActive
              ? null
              : (d) => widget.onScrub(barForDx(d.localPosition.dx), haptic: true),
          onHorizontalDragUpdate: !scrubActive
              ? null
              : (d) => widget.onScrub(barForDx(d.localPosition.dx), haptic: true),
          onHorizontalDragEnd: !scrubActive
              ? null
              : (_) => widget.onScrub(null),
          onHorizontalDragCancel: !scrubActive
              ? null
              : () => widget.onScrub(null),
          onLongPressStart: widget.samples.isEmpty
              ? null
              : (d) => widget.onScrub(barForDx(d.localPosition.dx), haptic: true),
          onLongPressMoveUpdate: widget.samples.isEmpty
              ? null
              : (d) => widget.onScrub(barForDx(d.localPosition.dx), haptic: true),
          onLongPressEnd: widget.samples.isEmpty
              ? null
              : (_) => widget.onScrub(null),
          onLongPressCancel: widget.samples.isEmpty
              ? null
              : () => widget.onScrub(null),
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([_ctrl, _scrubMoveCtrl, _scrubVisCtrl]),
              builder: (context, _) {
                final vis = Curves.easeOutCubic.transform(_scrubVisCtrl.value);
                final sIdx = vis > 0.01 ? _currentScrubIdx() : null;
                return CustomPaint(
                  painter: _PingBars(
                    samples: widget.samples,
                    losses: widget.losses,
                    animatedValues: _currentValues(),
                    peak: _currentPeak(),
                    average: widget.average,
                    slowAt: widget.slowAt,
                    selectedIndex: widget.selectedIndex,
                    scrubIndex: sIdx,
                    scrubVis: vis,
                    dark: widget.dark,
                    ink: widget.ink,
                    soft: widget.soft,
                    accent: widget.accent,
                    surface: widget.surface,
                    lost: widget.lost,
                  ),
                  size: Size.infinite,
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Calm capsule ping bars on subtle full-height tracks with a dashed average line and clean round right-side scale.
class _PingBars extends CustomPainter {
  _PingBars({
    required this.samples,
    required this.losses,
    required this.animatedValues,
    required this.peak,
    required this.average,
    required this.slowAt,
    required this.selectedIndex,
    required this.dark,
    required this.ink,
    required this.soft,
    required this.accent,
    required this.surface,
    required this.lost,
    this.scrubIndex,
    this.scrubVis = 0.0,
  });

  static const rightPad = 58.0;

  final List<int?> samples;
  final List<double> losses;
  final List<double> animatedValues;
  final double peak;
  final int? average;
  final int slowAt;
  final int? selectedIndex;
  final double? scrubIndex;
  final double scrubVis;
  final bool dark;
  final Color ink;
  final Color soft;
  final Color accent;
  final Color surface;
  final Color lost;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width - rightPad;
    if (width <= 12 || size.height <= 12) return;

    final slots = math.max(samples.length, 18);
    final slot = width / slots;
    final barWidth = (slot * (slots > 40 ? 0.62 : 0.48)).clamp(3.0, 11.0);
    final pillRadius = Radius.circular(barWidth / 2);
    final safePeak = peak <= 0 ? 60.0 : peak;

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
    final activeIdx = scrubIndex?.round().clamp(0, math.max(0, samples.length - 1));
    final dimFactor = (1.0 - 0.62 * scrubVis).clamp(0.38, 1.0);

    for (var k = 0; k < samples.length; k++) {
      final i = offset + k;
      final x = i * slot + (slot - barWidth) / 2;
      final sample = samples[k];
      final loss = losses[k].clamp(0.0, 1.0);
      final val = i < animatedValues.length ? animatedValues[i] : 0.0;
      final isHighlighted = selectedIndex == null
          ? k == samples.length - 1
          : selectedIndex == k;
      final dim = scrubVis > 0.01 && activeIdx != null && k != activeIdx;

      if (sample != null && sample > 0) {
        final h = (size.height * (val / safePeak))
            .clamp(math.min(barWidth, size.height), size.height)
            .toDouble();
        Color col;
        if (loss > 0) {
          col = lost;
        } else if (sample >= slowAt) {
          col = slowColor;
        } else if (isHighlighted) {
          col = hiColor;
        } else {
          col = normalColor;
        }
        if (dim) col = col.withValues(alpha: col.a * dimFactor);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, size.height - h, barWidth, h),
            pillRadius,
          ),
          Paint()..color = col,
        );
        if (sample > safePeak) {
          final breakY = math.min(barWidth + 2.5, size.height * 0.25);
          canvas.drawRect(
            Rect.fromLTWH(x - 0.5, breakY, barWidth + 1.0, 2.2),
            Paint()..color = surface,
          );
        }
      } else if (loss > 0) {
        final h = (size.height * (val / safePeak))
            .clamp(math.min(barWidth, size.height), size.height)
            .toDouble();
        final col = dim ? lost.withValues(alpha: lost.a * dimFactor) : lost;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, size.height - h, barWidth, h),
            pillRadius,
          ),
          Paint()..color = col,
        );
      }
    }

    // Dashed horizontal average line
    double? avgY;
    if (average != null && average! > 0) {
      avgY = size.height * (1 - (average! / safePeak).clamp(0.0, 1.0));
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
      '${safePeak.round()} мс',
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
        '${(safePeak / 2).round()} мс',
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

    // Smoothly tracked dashed scrub guide and floating pill tooltip
    if (scrubVis > 0.01 && scrubIndex != null && samples.isNotEmpty) {
      final idx = scrubIndex!.round().clamp(0, samples.length - 1);
      final guideX = ((offset + scrubIndex! + 0.5) * slot).clamp(0.0, width);
      final guidePaint = Paint()
        ..color = ink.withValues(alpha: 0.26 * scrubVis)
        ..strokeWidth = 1.1;
      var y = 0.0;
      while (y < size.height) {
        final yEnd = math.min(size.height, y + 4.0);
        canvas.drawLine(Offset(guideX, y), Offset(guideX, yEnd), guidePaint);
        y += 8.0;
      }

      final v = samples[idx];
      final l = losses[idx];
      final isLoss = v == null || (v == 0 && l > 0) || l >= 0.5;
      final tipText = isLoss ? 'потеря' : (v > 0 ? '$v мс' : '—');
      final iVal = offset + idx;
      final barVal = iVal < animatedValues.length ? animatedValues[iVal] : 0.0;
      final barH = barVal > 0
          ? (size.height * (barVal / safePeak))
                .clamp(math.min(barWidth, size.height), size.height)
                .toDouble()
          : 0.0;
      final barTop = size.height - barH;
      final tipTop = (barTop - 27.0)
          .clamp(2.0, math.max(2.0, size.height - 23.0))
          .toDouble();

      final fontFam = Palette.style == 4
          ? 'Manrope'
          : Palette.textFonts[Palette.textFont].$1;
      final tp = TextPainter(
        text: TextSpan(
          text: tipText,
          style: TextStyle(
            fontFamily: fontFam,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: (isLoss ? Colors.white : surface).withValues(alpha: scrubVis),
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pillW = tp.width + 16.0;
      const pillH = 21.0;
      final pillLeft = (guideX - pillW / 2)
          .clamp(2.0, math.max(2.0, width - pillW - 2.0))
          .toDouble();
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(pillLeft, tipTop, pillW, pillH),
          const Radius.circular(10),
        ),
        Paint()..color = (isLoss ? lost : ink).withValues(alpha: 0.92 * scrubVis),
      );
      tp.paint(canvas, Offset(pillLeft + 8.0, tipTop + (pillH - tp.height) / 2));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_PingBars old) {
    if (old.average != average ||
        old.slowAt != slowAt ||
        old.selectedIndex != selectedIndex ||
        old.scrubIndex != scrubIndex ||
        (old.scrubVis - scrubVis).abs() > 0.005 ||
        old.dark != dark ||
        old.ink != ink ||
        old.soft != soft ||
        old.accent != accent ||
        old.surface != surface ||
        old.lost != lost ||
        (old.peak - peak).abs() > 0.05 ||
        old.samples.length != samples.length ||
        old.losses.length != losses.length ||
        old.animatedValues.length != animatedValues.length) {
      return true;
    }
    for (var i = 0; i < animatedValues.length; i++) {
      if ((old.animatedValues[i] - animatedValues[i]).abs() > 0.05) {
        return true;
      }
    }
    for (var i = 0; i < samples.length; i++) {
      if (old.samples[i] != samples[i] || old.losses[i] != losses[i]) {
        return true;
      }
    }
    return false;
  }
}

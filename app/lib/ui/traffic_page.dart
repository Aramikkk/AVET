import 'dart:math' as math;

import 'package:avet/data/app_names.dart';
import 'package:avet/data/flows.dart';
import 'package:avet/data/treemap.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/app_icon.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The session's traffic: how much went through the VPN and how much direct, and a tile for each app as big as its share.
class TrafficPage extends ConsumerWidget {
  const TrafficPage({super.key});

  /// the most tiles: the rest in one tile of their own
  static const _most = 11;

  /// the least an app must have moved to get a tile: 10 MB
  static const _least = 10 * 1024 * 1024;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (TickerMode.of(context)) {
      ref.watch(
        engineProvider.select(
          (e) => (
            e.on,
            bytesText(e.vpnBytes),
            bytesText(e.directBytes),
            e.vpnBytes ~/ 262144,
            e.directBytes ~/ 262144,
            e.rules.style,
          ),
        ),
      );
    }
    final s = ref.read(engineProvider);
    final flows = ref.read(engineProvider.notifier).flows;
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final groups = s.on
        ? flows.groups(byApp: true).where((g) => g.bytes >= _least).toList()
        : const <FlowGroup>[];
    final shown = groups
        .take(groups.length > _most ? _most - 1 : _most)
        .toList();
    final rest = groups.skip(shown.length).toList();

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageTitle('Трафик'),
            Expanded(
              child: Paper(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _Total(
                            label: 'Через VPN',
                            bytes: s.on ? flows.vpnBytes : 0,
                            accent: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _Total(
                            label: 'Обход',
                            bytes: s.on ? flows.directBytes : 0,
                          ),
                        ),
                      ],
                    ),
                    Expanded(
                      child: shown.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.donut_large_rounded,
                                    size: 44,
                                    color: soft.withValues(alpha: .5),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    s.on
                                        ? 'Приложений с трафиком от 10 МБ пока нет'
                                        : 'Включите VPN',
                                    textAlign: TextAlign.center,
                                    style: mono(context, 11, colour: soft),
                                  ),
                                ],
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: LayoutBuilder(
                                builder: (context, box) {
                                  final tiles = <_Tile>[
                                    for (final g in shown) _Tile(g, g.bytes),
                                    if (rest.isNotEmpty)
                                      _Tile(
                                        null,
                                        rest.fold(0, (n, g) => n + g.bytes),
                                        more: rest.length,
                                      ),
                                  ];
                                  final laid = layoutTiles<_Tile>(
                                    tiles,
                                    (t) => t.bytes.toDouble(),
                                    Offset.zero & box.biggest,
                                  );
                                  return Stack(
                                    children: [
                                      for (final (rect, tile) in laid)
                                        Positioned.fromRect(
                                          rect: rect.deflate(4),
                                          child: _TileView(tile: tile),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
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

class _Tile {
  const _Tile(this.group, this.bytes, {this.more = 0});

  final FlowGroup? group;
  final int bytes;
  final int more;
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.bytes, this.accent = false});

  final String label;
  final int bytes;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final parts = bytesText(bytes).split(' ');
    return Paper(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: mono(
              context,
              11,
              colour: accent ? Palette.red : Palette.soft(dark),
              spacing: 1,
              weight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: parts.first,
                  style: TextStyle(
                    fontFamily: Palette.style == 4 ? 'Manrope' : 'Unbounded',
                    fontWeight: Palette.style == 4
                        ? FontWeight.w700
                        : FontWeight.w800,
                    fontSize: 22,
                    letterSpacing: Palette.style == 4 ? -0.5 : 0,
                    color: Palette.ink(isDark(context)),
                  ),
                ),
                TextSpan(
                  text: ' ${parts.last}',
                  style: mono(context, 11, colour: Palette.soft(dark)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TileView extends StatelessWidget {
  const _TileView({required this.tile});

  final _Tile tile;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final g = tile.group;
    // mostly through the VPN: the accent; mostly direct: grey
    final accent = g == null ? false : g.vpnShare >= .5;
    final colour = accent ? Palette.red : Palette.soft(dark);
    final parts = bytesText(tile.bytes).split(' ');
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colour.withValues(alpha: dark ? .22 : .16),
            colour.withValues(alpha: dark ? .32 : .24),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Palette.style == 4
            ? null
            : Border.all(color: colour.withValues(alpha: .7)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // only the icon, the name and the amount; a block too small for the name: the icon alone, in its middle
          final name = g == null ? 'ещё ${tile.more}' : AppNames.label(g.key);
          final side = math.min(box.maxWidth, box.maxHeight);
          final big = box.maxHeight > 220 && box.maxWidth > 150;
          final iconSize = (side * (big ? .3 : .34)).clamp(24.0, 60.0);
          final nameStyle = mono(
            context,
            big ? 14 : 12,
            weight: FontWeight.w700,
          );
          final amountSize = big ? 40.0 : (box.maxHeight > 130 ? 28.0 : 20.0);
          final amountStyle = TextStyle(
            fontFamily: Palette.style == 4 ? 'Manrope' : 'Unbounded',
            fontWeight: Palette.style == 4 ? FontWeight.w700 : FontWeight.w800,
            fontSize: amountSize,
            letterSpacing: Palette.style == 4 ? -amountSize * 0.03 : 0,
            height: 1.15,
            color: Palette.ink(dark),
          );
          final unitStyle = mono(
            context,
            big ? 14 : 11,
            colour: Palette.soft(dark),
          );
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final needHeight = iconSize + 8 + (18 + amountSize * 1.15) * scale;
          // (a long name is cut with an ellipsis and the amount drawn smaller: only the height decides, a name too long
          // for the width left the tile with its icon alone)
          final fits = needHeight <= box.maxHeight && box.maxWidth >= 64;
          Widget amount(double size) => FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: parts.first,
                    style: amountStyle.copyWith(fontSize: size),
                  ),
                  TextSpan(text: ' ${parts.last}', style: unitStyle),
                ],
              ),
              maxLines: 1,
            ),
          );
          // a low tile: the icon and the amount side by side, the name under them
          final compact =
              !fits &&
              g != null &&
              box.maxWidth >= 64 &&
              box.maxHeight >= 26 + 18 * scale + 4;
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    AppIcon(g.key, size: 26),
                    const SizedBox(width: 8),
                    Expanded(child: amount(20)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mono(context, 11, weight: FontWeight.w700),
                ),
              ],
            );
          }
          if (!fits) {
            final tall = box.maxHeight > box.maxWidth * 1.5;
            final small = math.min(box.maxWidth, box.maxHeight);
            final icon = g == null
                ? Text(
                    '+${tile.more}',
                    style: mono(context, 13, weight: FontWeight.w800),
                  )
                : AppIcon(g.key, size: (small * .42).clamp(16.0, 40.0));
            // a tall narrow tile: the icon at the top, the name and the amount along it, reading downwards
            if (tall && g != null && box.maxWidth >= 44) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  icon,
                  const SizedBox(height: 10),
                  Expanded(
                    child: RotatedBox(
                      quarterTurns: 1,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.topLeft,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, maxLines: 1, style: nameStyle),
                              Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: parts.first,
                                      style: amountStyle,
                                    ),
                                    TextSpan(
                                      text: ' ${parts.last}',
                                      style: unitStyle,
                                    ),
                                  ],
                                ),
                                maxLines: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }
            // a small tile: the icon alone, in its top left corner as in the others
            return Align(alignment: Alignment.topLeft, child: icon);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (g != null) ...[
                AppIcon(g.key, size: iconSize),
                const SizedBox(height: 8),
              ],
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: nameStyle,
              ),
              amount(amountSize),
            ],
          );
        },
      ),
    );
  }
}

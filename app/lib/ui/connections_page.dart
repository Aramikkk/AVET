import 'dart:async';

import 'package:avet/data/app_names.dart';
import 'package:avet/data/flows.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/app_icon.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/route_badge.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What is open and what went through: the apps (or the sites), each a card, the choices over them.
class ConnectionsPage extends ConsumerStatefulWidget {
  const ConnectionsPage({super.key});

  @override
  ConsumerState<ConnectionsPage> createState() => _ConnectionsPageState();
}

class _ConnectionsPageState extends ConsumerState<ConnectionsPage> {
  bool _byApp = true;
  String? _only;
  bool _small = false;
  final _expanded = <String>{};

  void _toggleExpanded(String key) {
    if (hapticsNow && !reduceMotionNow) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(() {
      if (!_expanded.add(key)) _expanded.remove(key);
    });
  }

  /// the least an app or a site has moved to be listed: 1 MB (the rest are a button away)
  static const _least = 1024 * 1024;

  @override
  Widget build(BuildContext context) {
    if (TickerMode.of(context)) {
      ref.watch(
        engineProvider.select(
          (e) => (
            e.on,
            e.rev,
            e.open,
            e.vpnConnections,
            e.directConnections,
            e.rules.style,
          ),
        ),
      );
    }
    final s = ref.read(engineProvider);
    final flows = ref.read(engineProvider.notifier).flows;
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final all = s.on
        ? flows.groups(byApp: _byApp, only: _only)
        : const <FlowGroup>[];
    final large = all.where((g) => g.bytes >= _least).toList();
    // nothing is that large yet (a fresh session): everything is shown, not an empty list
    final shown = _small || large.isEmpty ? all : large;
    final hidden = all.length - shown.length;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageTitle('Соединения'),
            Row(
              children: [
                for (final (label, value, muted) in [
                  ('ОТКРЫТО', s.open, false),
                  ('ЧЕРЕЗ VPN', s.vpnConnections, false),
                  ('НАПРЯМУЮ', s.directConnections, true),
                ]) ...[
                  Expanded(
                    child: Paper(
                      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              label,
                              maxLines: 1,
                              style: mono(context, 12, colour: soft, spacing: .8),
                            ),
                          ),
                          RollTicker(
                            text: '$value',
                            numericValue: value.toDouble(),
                            style: mono(
                              context,
                              21,
                              weight: FontWeight.w700,
                              colour: muted ? soft : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (label != 'НАПРЯМУЮ') const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Paper(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedChoice(
                    labels: const ['Приложения', 'Сайты'],
                    icons: const [Icons.apps_rounded, Icons.public_rounded],
                    selected: _byApp ? 0 : 1,
                    onChanged: (i) => setState(() => _byApp = i == 0),
                  ),
                  const SizedBox(height: 10),
                  SegmentedChoice(
                    height: 38,
                    compact: true,
                    labels: const ['Все', 'VPN', 'Напрямую'],
                    icons: const [Icons.circle, Icons.circle, Icons.circle],
                    selected: switch (_only) {
                      'vpn' => 1,
                      'direct' => 2,
                      _ => 0,
                    },
                    onChanged: (i) => setState(
                      () => _only = const [null, 'vpn', 'direct'][i],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Paper(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                child: !s.on
                    ? Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 30),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.link_off_rounded,
                                size: 46,
                                color: soft,
                              ),
                              const SizedBox(height: 18),
                              Text(
                                'Подключитесь к VPN — здесь появятся приложения, их сайты и маршрут каждого соединения',
                                textAlign: TextAlign.center,
                                style: mono(context, 13, colour: soft),
                              ),
                            ],
                          ),
                        ),
                      )
                    : EdgeFade(
                        child: ClipRect(
                          child: AnimatedSwitcher(
                            duration: reduceMotionNow
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeOutCubic,
                            transitionBuilder: (child, animation) =>
                                reduceMotionNow
                                ? child
                                : FadeTransition(
                                    opacity: animation,
                                    child: SlideTransition(
                                      position: Tween<Offset>(
                                        begin: const Offset(0, 0.025),
                                        end: Offset.zero,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                            child: KeyedSubtree(
                            key: ValueKey('$_byApp-$_only'),
                            child: shown.isEmpty && hidden == 0
                                ? ListView(
                                    padding: const EdgeInsets.only(bottom: 36),
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 40),
                                        child: Center(
                                          child: Text(
                                            'Пока нет соединений',
                                            style: mono(
                                              context,
                                              12,
                                              colour: soft,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.only(bottom: 36),
                                    itemCount:
                                        shown.length +
                                        ((hidden > 0 || _small) ? 1 : 0),
                                    itemBuilder: (context, index) {
                                      if (index < shown.length) {
                                        final g = shown[index];
                                        final ek = '${_byApp ? 'a' : 'h'}:${g.key}';
                                        return RepaintBoundary(
                                          key: ValueKey(ek),
                                          child: _Card(
                                            group: g,
                                            byApp: _byApp,
                                            expanded: _expanded.contains(ek),
                                            onToggle: () => _toggleExpanded(ek),
                                          ),
                                        );
                                      }
                                      return Center(
                                        child: TextButton.icon(
                                          onPressed: () =>
                                              setState(() => _small = !_small),
                                          icon: Icon(
                                            _small
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                            color: Palette.ink(dark),
                                          ),
                                          label: Text(
                                            _small
                                                ? 'Скрыть меньше 1 МБ'
                                                : 'Показать меньше 1 МБ: $hidden',
                                            style: mono(
                                              context,
                                              14,
                                              weight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                        ),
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

class _Card extends StatelessWidget {
  const _Card({
    required this.group,
    required this.byApp,
    required this.expanded,
    required this.onToggle,
  });

  final FlowGroup group;
  final bool byApp;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final name = byApp
        ? AppNames.label(group.key)
        : (group.key.isEmpty ? '—' : group.key);
    final sites = group.others.length;
    final topOthers = expanded
        ? (group.others.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value)))
              .take(4)
              .toList()
        : const <MapEntry<String, int>>[];
    final rowBody = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (byApp)
              AppIcon(group.key, size: 45)
            else
              Container(
                width: 45,
                height: 45,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Palette.ink(dark).withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(12.6),
                ),
                child: Icon(Icons.public_rounded, size: 21.6, color: soft),
              ),
            const SizedBox(width: 12.6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(context, 12.7, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3.6),
                  Row(
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: RouteLine(group: group, pill: true, size: 10),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Text(
                        byApp ? 'сайтов: $sites' : 'приложений: $sites',
                        style: mono(context, 12, colour: soft),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 7.2),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  bytesText(group.bytes),
                  style: mono(context, 12.7, weight: FontWeight.w700),
                ),
                const SizedBox(height: 5.4),
                Text(
                  group.open > 0
                      ? 'открыто ${group.open} из ${group.connections}'
                      : '${group.connections} соед.',
                  style: mono(
                    context,
                    group.open > 0 ? 8.1 : 9.9,
                    colour: soft,
                  ),
                ),
              ],
            ),
          ],
        ),
        AnimatedSize(
          duration: reduceMotionNow
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: expanded && (topOthers.isNotEmpty || group.topRule != null)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 9),
                    Container(
                      height: 1,
                      color: Palette.style == 4
                          ? SoftTokens.divider(dark)
                          : Palette.ink(dark).withValues(alpha: .10),
                    ),
                    const SizedBox(height: 6),
                    if (group.topRule != null)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: topOthers.isNotEmpty ? 4 : 0,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.alt_route_rounded,
                              size: 12.5,
                              color: soft,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                'Правило: ${group.topRule}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mono(
                                  context,
                                  11,
                                  colour: soft,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    for (final e in topOthers)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                byApp
                                    ? (e.key.isEmpty ? '—' : e.key)
                                    : AppNames.label(e.key),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mono(context, 11.5, colour: soft),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              bytesText(e.value),
                              style: mono(
                                context,
                                11.5,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
    final canExpand = group.others.isNotEmpty || group.topRule != null;
    if (Palette.style == 4) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SoftPress(
          pressedScale: 0.985,
          haptic: false,
          onTap: canExpand ? onToggle : null,
          child: SoftRecessed(
            radius: 18,
            color: SoftTokens.well(dark),
            padding: const EdgeInsets.fromLTRB(12, 9, 13, 9),
            child: rowBody,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 5.4),
      child: SoftPress(
        pressedScale: 0.985,
        haptic: false,
        onTap: canExpand ? onToggle : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 8, 12.6, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Palette.ink(dark).withValues(alpha: .35)),
          ),
          child: rowBody,
        ),
      ),
    );
  }
}

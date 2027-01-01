import 'dart:async';

import 'package:avet/config/config_builder.dart';
import 'package:avet/data/server_name.dart';
import 'package:avet/data/sub_name.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/figures.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/pixel_flag.dart';
import 'package:avet/ui/pull_ping.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/widgets.dart';
import 'package:avet/ui/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the servers over the home screen as a sheet from the bottom.
Future<void> showServersSheet(BuildContext context) => showSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black54,
  builder: (context) => const ServersPage(),
);

/// The servers of the network the phone is on, each with its delay; a tap chooses one, "Авто" leaves it to the core.
class ServersPage extends ConsumerStatefulWidget {
  const ServersPage({super.key});

  @override
  ConsumerState<ServersPage> createState() => _ServersPageState();
}

class _ServersPageState extends ConsumerState<ServersPage> {
  bool _onlyStarred = false;

  @override
  Widget build(BuildContext context) {
    // (built again only when what the page shows changes: see [EngineState.settled])
    ref.watch(engineProvider.select((e) => e.settled));
    final s = ref.read(engineProvider);
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final pinnedSet = s.rules.pinned.toSet();
    final allSorted = [...s.shown]
      ..sort((a, b) => (a.delay ?? 99999).compareTo(b.delay ?? 99999));
    final starredCount =
        allSorted.where((e) => pinnedSet.contains(e.tag)).length;
    if (_onlyStarred && starredCount == 0) {
      _onlyStarred = false;
    }
    final showStarFilter = _onlyStarred && starredCount > 0;
    final sorted = showStarFilter
        ? [
            for (final e in allSorted)
              if (pinnedSet.contains(e.tag)) e,
          ]
        : allSorted;
    final auto = ConfigBuilder.autoFor(s.network);
    final autoName = s.autoNow == null ? null : ServerName.of(s.autoNow!);
    final autoDelay = s.states
        .where((e) => e.tag == s.autoNow)
        .map((e) => e.delay)
        .firstOrNull;
    final type = {
      for (final x in s.servers) '${x['tag']}': '${x['type']}'.toUpperCase(),
    };
    final insecureTags = {
      for (final x in s.servers)
        if (Engine.isInsecureServer(x)) '${x['tag']}',
    };
    final autoCaption = s.rules.onlyPinned && starredCount > 0
        ? 'ТОЛЬКО ИЗБРАННЫЕ · $starredCount'
        : null;
    return Container(
      // (lower on the screen, and all of it 35% smaller than it was: the rows were large for a list of servers)
      height: MediaQuery.sizeOf(context).height * .52,
      decoration: BoxDecoration(
        color: Palette.style == 4
            ? Palette.paper(dark)
            : (dark ? const Color(0xFF1B1B1B) : const Color(0xFFF7F9FA)),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 34,
            height: 4,
            decoration: BoxDecoration(
              color: soft.withValues(alpha: .7),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 10),
          if (s.on && starredCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: SegmentedChoice(
                height: 36,
                compact: true,
                labels: ['Все', 'Избранные ($starredCount)'],
                icons: const [Icons.dns_outlined, Icons.star_rounded],
                selected: showStarFilter ? 1 : 0,
                onChanged: (i) => setState(() => _onlyStarred = i == 1),
              ),
            )
          else
            const SizedBox(height: 2),
          Expanded(
            child: !s.on
                ? Center(
                    child: Text(
                      s.servers.isEmpty
                          ? 'Загрузите подписку в настройках'
                          : 'Включите VPN: ${s.servers.length} ${serversWord(s.servers.length).toLowerCase()}',
                      textAlign: TextAlign.center,
                      style: mono(context, 11, colour: soft),
                    ),
                  )
                : PullPing(
                    local: true,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 18),
                      itemCount: sorted.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return _Row(
                            lead: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 26,
                            ),
                            caption: autoCaption,
                            title:
                                '${autoName == null ? '' : '${autoName.label} · '}АВТО'
                                    .toUpperCase(),
                            delay: autoDelay,
                            chosen: s.selected == auto,
                            onTap: () {
                              unawaited(engine.choose(auto));
                              Navigator.of(context).pop();
                            },
                            flag: autoName?.flag,
                          );
                        }
                        final e = sorted[index - 1];
                        return _Row(
                          flag: ServerName.of(e.tag).flag,
                          caption: [
                            if (s.subs.where((x) => x.enabled).length > 1 &&
                                (s.providers[e.tag] ?? '').isNotEmpty)
                              shortSub(s.providers[e.tag]!),
                            ?type[e.tag],
                          ].join(' · '),
                          title: ServerName.of(e.tag).label.toUpperCase(),
                          delay: e.delay,
                          chosen: s.selected == e.tag,
                          pinned: pinnedSet.contains(e.tag),
                          insecure: insecureTags.contains(e.tag),
                          onToggleStar: () => engine.togglePin(e.tag),
                          onLongPress: () => engine.togglePin(e.tag),
                          onTap: () {
                            unawaited(engine.choose(e.tag));
                            Navigator.of(context).pop();
                          },
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.delay,
    required this.chosen,
    required this.onTap,
    this.flag,
    this.lead,
    this.caption,
    this.pinned = false,
    this.insecure = false,
    this.onToggleStar,
    this.onLongPress,
  });

  final String? flag;
  final Widget? lead;
  final String? caption;
  final String title;
  final int? delay;
  final bool chosen;
  final VoidCallback onTap;

  /// starred/pinned by tapping the star or long pressing: Auto keeps it awake (and can restrict Auto to starred)
  final bool pinned;
  final bool insecure;
  final VoidCallback? onToggleStar;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final soft = Palette.soft(dark);
    final accent = (Palette.style == 4 && SoftTokens.m3)
        ? SoftTokens.accentTint(dark, Palette.mark(dark))
        : Palette.red;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // (a mouse's right button does what holding does)
        onSecondaryTap: onLongPress,
        onLongPress: onLongPress == null
            ? null
            : () {
                if (hapticsNow && !reduceMotionNow) {
                  unawaited(HapticFeedback.mediumImpact());
                }
                onLongPress!();
              },
        child: Container(
          height: 55,
          padding: EdgeInsets.fromLTRB(
            10,
            0,
            onToggleStar != null ? 2 : 10,
            0,
          ),
          decoration: BoxDecoration(
            color: chosen
                ? accent.withValues(alpha: .14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: chosen ? accent : ink.withValues(alpha: .3),
              width: chosen ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              if (lead != null) ...[
                SizedBox(
                  width: 31,
                  child: IconTheme(
                    data: IconThemeData(color: ink),
                    child: lead!,
                  ),
                ),
                const SizedBox(width: 10),
                if (flag != null) ...[
                  flagMark(flag, width: 26),
                  const SizedBox(width: 8),
                ],
              ] else ...[
                flagMark(flag, width: 38),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (caption != null && caption!.isNotEmpty)
                      Text(
                        caption!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mono(context, 8, colour: soft, spacing: 1),
                      ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: mono(
                          context,
                          lead != null ? 10.5 : 12,
                          weight: FontWeight.w800,
                          spacing: .8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (insecure) ...[
                const Tooltip(
                  message: 'TLS без проверки сертификата (allowInsecure)',
                  child: Icon(
                    Icons.gpp_maybe_rounded,
                    size: 14,
                    color: Color(0xFFE6A23C),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Figure(
                delay == null ? '—' : '$delay',
                size: 17,
                colour: delay != null && delay! >= 400 ? Palette.alert : ink,
              ),
              if (onToggleStar != null) ...[
                const SizedBox(width: 2),
                Tooltip(
                  message: pinned ? 'Убрать из избранного' : 'В избранное',
                  child: Semantics(
                    button: true,
                    label: pinned ? 'Убрать из избранного' : 'В избранное',
                    child: SoftPress(
                      pressedScale: 0.85,
                      haptic: false,
                      onTap: () {
                        if (hapticsNow && !reduceMotionNow) {
                          unawaited(HapticFeedback.selectionClick());
                        }
                        onToggleStar!();
                      },
                      onLongPress: () {
                        if (hapticsNow && !reduceMotionNow) {
                          unawaited(HapticFeedback.mediumImpact());
                        }
                        onToggleStar!();
                      },
                      child: SizedBox(
                        width: 44,
                        height: 48,
                        child: Center(
                          child: Icon(
                            pinned
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 19,
                            color: pinned ? accent : soft.withValues(alpha: .6),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

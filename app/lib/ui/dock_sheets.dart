import 'dart:async';
import 'dart:math' as math;

import 'package:avet/platform/window_chrome.dart';
import 'package:avet/config/config_builder.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/core/control.dart' show ServerState;
import 'package:avet/data/server_groups.dart';
import 'package:avet/data/server_name.dart';
import 'package:avet/data/sub_name.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/figures.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/pixel_flag.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> _sheet(BuildContext context, Widget child) => showSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black54,
  builder: (context) => child,
);

/// The servers answering their ping, the fastest first: a tap on one chooses it.
Future<void> showAnsweringServers(BuildContext context) =>
    _sheet(context, const _Panel(session: false));

/// The servers this session went through: each with what went through it and its share.
Future<void> showSessionServers(BuildContext context) =>
    _sheet(context, const _Panel(session: true));

/// All the servers of the network the phone is on, the fastest first, under a row for Auto: a tap chooses one (a long
/// press pins it). Atlas's list, in the look of the answering servers', as a small window in the middle of the screen
/// (it grows in from a little smaller as it shows; a tap beside it or "back" closes it).
Future<void> showNetworkServers(BuildContext context) =>
    Palette.style == 3 || Palette.style == 4
    // (Atlas / Фарфор: a sheet from the foot with a row for each country)
    ? _sheet(context, const _PullClose(child: _Countries()))
    : showGeneralDialog<void>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: true,
        barrierLabel: 'Серверы',
        barrierColor: Colors.black54,
        transitionDuration: Duration(milliseconds: reduceMotionNow ? 0 : 220),
        pageBuilder: (context, _, _) => const _Popup(),
        transitionBuilder: (context, a, _, child) {
          final t = Curves.easeOutCubic.transform(a.value);
          return Opacity(
            opacity: t,
            child: Transform.scale(scale: .94 + .06 * t, child: child),
          );
        },
      );

/// The window of [showNetworkServers]: the panel in a rounded card in the middle, a little in from the sides.
class _Popup extends StatelessWidget {
  const _Popup();

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: const Material(
            type: MaterialType.transparency,
            child: _Panel(session: false, all: true, popup: true),
          ),
        ),
      ),
    ),
  );
}

class _Panel extends ConsumerStatefulWidget {
  const _Panel({required this.session, this.all = false, this.popup = false});

  final bool session;
  final bool all;

  /// in the window in the middle: rounded all round, no handle, not pulled down to close
  final bool popup;

  @override
  ConsumerState<_Panel> createState() => _PanelState();
}

class _PanelState extends ConsumerState<_Panel> {
  bool _onlyStarred = false;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final all = widget.all;
    final popup = widget.popup;
    ref.watch(
      engineProvider.select(
        (e) => (
          e.selected,
          e.current,
          e.autoNow,
          e.network,
          e.slowAt,
          e.states,
          e.servers,
          e.subs,
          e.rules.pinned,
          e.rules.onlyPinned,
          e.rules.style,
          session ? e.vpnBytes ~/ 65536 : 0,
        ),
      ),
    );
    final s = ref.read(engineProvider);
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final pinnedSet = s.rules.pinned.toSet();
    final type = {
      for (final x in s.servers) '${x['tag']}': '${x['type']}'.toUpperCase(),
    };
    final insecureTags = {
      for (final x in s.servers)
        if (Engine.isInsecureServer(x)) '${x['tag']}',
    };
    final delays = {for (final e in s.states) e.tag: e.delay};
    final rows = <({String tag, int? delay, int bytes})>[];
    var total = 0;
    var starredCount = 0;
    var showStarFilter = false;
    if (session) {
      for (final e in engine.flows.byServer.entries) {
        if (e.key == 'direct' || e.value <= 0) continue;
        rows.add((tag: e.key, delay: delays[e.key], bytes: e.value));
        total += e.value;
      }
      rows.sort((a, b) => b.bytes.compareTo(a.bytes));
    } else if (all) {
      int key(int? d) => d == null || d <= 0 || d >= 65000 ? 1 << 30 : d;
      final list = [...s.shown]
        ..sort((a, b) => key(a.delay).compareTo(key(b.delay)));
      starredCount = list.where((e) => pinnedSet.contains(e.tag)).length;
      if (_onlyStarred && starredCount == 0) _onlyStarred = false;
      showStarFilter = _onlyStarred && starredCount > 0;
      for (final e in list) {
        if (showStarFilter && !pinnedSet.contains(e.tag)) continue;
        rows.add((tag: e.tag, delay: e.delay, bytes: 0));
      }
    } else {
      for (final e in s.answering) {
        rows.add((tag: e.tag, delay: e.delay, bytes: 0));
      }
    }
    final title = session
        ? 'Серверы сессии'
        : all
        ? 'Серверы'
        : 'Активные серверы';
    final caption = session
        ? 'через них шёл трафик'
        : all
        ? '${onComputer
              ? 'все страны'
              : s.network == 'mobile'
              ? 'сеть LTE'
              : 'сеть Wi-Fi'}${rows.any((r) => ServerName.of(r.tag).whitelist) ? ' · через БС' : ''}'
        : s.sleeping.isEmpty
        ? 'отвечают на пинг'
        : 'отвечают на пинг · ещё ${s.sleeping.length} спят до проверки';
    final auto = ConfigBuilder.autoFor(s.network);
    final panel = Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * (popup ? .5 : .66),
      ),
      decoration: BoxDecoration(
        color: Palette.style == 4
            ? Palette.paper(dark)
            : (dark ? const Color(0xFF1B1B1B) : const Color(0xFFF7F9FA)),
        borderRadius: popup
            ? BorderRadius.circular(30)
            : const BorderRadius.vertical(top: Radius.circular(34)),
        boxShadow: popup
            ? const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 40,
                  offset: Offset(0, 16),
                ),
              ]
            : null,
      ),
      child: SafeArea(
        top: false,
        bottom: !popup,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (popup)
              const SizedBox(height: 4)
            else ...[
              const SizedBox(height: 14),
              Container(
                width: 52,
                height: 6,
                decoration: BoxDecoration(
                  color: soft.withValues(alpha: .7),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
            Padding(
              padding: popup
                  ? const EdgeInsets.fromLTRB(20, 12, 20, 8)
                  : const EdgeInsets.fromLTRB(24, 16, 24, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: mono(
                            context,
                            popup ? 15 : 17,
                            weight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          caption,
                          style: mono(context, popup ? 10 : 11, colour: soft),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${rows.length}',
                    style: mono(
                      context,
                      popup ? 18 : 22,
                      weight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            if (all && starredCount > 0)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  popup ? 12 : 16,
                  0,
                  popup ? 12 : 16,
                  8,
                ),
                child: SegmentedChoice(
                  height: 36,
                  compact: true,
                  labels: ['Все', 'Избранные ($starredCount)'],
                  icons: const [Icons.dns_outlined, Icons.star_rounded],
                  selected: showStarFilter ? 1 : 0,
                  onChanged: (i) => setState(() => _onlyStarred = i == 1),
                ),
              ),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Text(
                  session ? 'трафика через серверы ещё не было' : 'нет ответов',
                  style: mono(context, 12, colour: soft),
                ),
              )
            else
              Flexible(
                child: _FootFade(
                  on: popup,
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: popup
                        ? const EdgeInsets.fromLTRB(12, 0, 12, 22)
                        : const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: rows.length + (all ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (all && index == 0) {
                        // Auto first: the server it is on now in its line
                        return _Row(
                          compact: popup,
                          tag: s.autoNow ?? '',
                          name: 'Авто',
                          lead: Icons.auto_awesome_rounded,
                          type: [
                            s.autoNow == null
                                ? 'выбирает лучший сервер'
                                : 'сейчас ${ServerName.of(s.autoNow!).label}',
                            if (s.rules.onlyPinned && starredCount > 0)
                              'избранные ($starredCount)',
                          ].join(' · '),
                          delay: s.autoNow == null ? null : delays[s.autoNow],
                          bytes: null,
                          share: null,
                          chosen: s.selected == auto,
                          now: false,
                          slowAt: s.slowAt,
                          onTap: () {
                            unawaited(engine.choose(auto));
                            Navigator.of(context).pop();
                          },
                        );
                      }
                      final r = rows[all ? index - 1 : index];
                      return _Row(
                        compact: popup,
                        tag: r.tag,
                        type: [
                          if (s.subs.where((x) => x.enabled).length > 1 &&
                              (s.providers[r.tag] ?? '').isNotEmpty)
                            shortSub(s.providers[r.tag]!),
                          if ((type[r.tag] ?? '').isNotEmpty) type[r.tag]!,
                        ].join(' · '),
                        delay: r.delay,
                        bytes: session ? r.bytes : null,
                        share: session && total > 0 ? r.bytes / total : null,
                        chosen: all
                            ? s.selected == r.tag
                            : r.tag == s.current,
                        now: r.tag == s.current,
                        pinned: pinnedSet.contains(r.tag),
                        insecure: insecureTags.contains(r.tag),
                        onToggleStar: all
                            ? () => engine.togglePin(r.tag)
                            : null,
                        onLongPress: all
                            ? () {
                                if (hapticsNow && !reduceMotionNow) {
                                  unawaited(HapticFeedback.mediumImpact());
                                }
                                engine.togglePin(r.tag);
                              }
                            : null,
                        slowAt: s.slowAt,
                        onTap: session
                            ? null
                            : () {
                                unawaited(engine.choose(r.tag));
                                Navigator.of(context).pop();
                              },
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return popup
        ? ClipRRect(borderRadius: BorderRadius.circular(30), child: panel)
        : _PullClose(child: panel);
  }
}

/// Closes the sheet when the list in it is pulled down past its top: the whole sheet follows the finger (the list
/// itself stays where it is), and on release it goes if it was pulled far or flung, else it comes back.
class _PullClose extends StatefulWidget {
  const _PullClose({required this.child});

  final Widget child;

  @override
  State<_PullClose> createState() => _PullCloseState();
}

class _PullCloseState extends State<_PullClose>
    with SingleTickerProviderStateMixin {
  late final AnimationController _back = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double _dy = 0;
  double _from = 0;

  @override
  void initState() {
    super.initState();
    _back.addListener(() {
      setState(
        () => _dy = _from * (1 - Curves.easeOutCubic.transform(_back.value)),
      );
    });
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is OverscrollNotification &&
        n.overscroll < 0 &&
        n.dragDetails != null) {
      _back.stop();
      setState(() => _dy = _dy - n.overscroll);
    } else if (n is ScrollEndNotification && _dy > 0) {
      final v = n.dragDetails?.primaryVelocity ?? 0;
      if (_dy > 110 || (v > 900 && _dy > 12)) {
        Navigator.of(context).pop();
      } else {
        _from = _dy;
        _back.forward(from: 0);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Transform.translate(offset: Offset(0, _dy), child: widget.child),
      );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.tag,
    required this.type,
    required this.delay,
    required this.bytes,
    required this.share,
    required this.chosen,
    required this.slowAt,
    required this.onTap,
    this.now,
    this.name,
    this.lead,
    this.pinned = false,
    this.insecure = false,
    this.onToggleStar,
    this.onLongPress,
    this.compact = false,
  });

  /// a fifth smaller (in the window in the middle)
  final bool compact;

  /// the server traffic goes through now ("сейчас" in its line); [chosen] when not told
  final bool? now;

  /// a name of its own instead of the server's (Auto's row), with [lead] before its flag
  final String? name;
  final IconData? lead;

  /// pinned by a star tap or long press: Auto keeps it awake
  final bool pinned;
  final bool insecure;
  final VoidCallback? onToggleStar;
  final VoidCallback? onLongPress;

  final String tag;
  final String type;
  final int? delay;
  final int? bytes;
  final double? share;
  final bool chosen;
  final int slowAt;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final soft = Palette.soft(dark);
    final accent = (Palette.style == 4 && SoftTokens.m3)
        ? SoftTokens.accentTint(dark, Palette.mark(dark))
        : Palette.red;
    final server = ServerName.of(tag);
    final title = server.title.contains(' - ')
        ? server.title.split(' - ').last.trim()
        : server.title;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 6 : 8),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        // (a mouse's right button does what holding does)
        onSecondaryTap: onLongPress,
        child: Container(
          padding: compact
              ? EdgeInsets.fromLTRB(11, 7, onToggleStar != null ? 3 : 13, 7)
              : EdgeInsets.fromLTRB(14, 10, onToggleStar != null ? 4 : 16, 10),
          decoration: Palette.style == 4
              ? SoftTokens.raisedDeco(
                  dark,
                  radius: 20,
                  color: chosen
                      ? Color.alphaBlend(
                          accent.withValues(alpha: .09),
                          SoftTokens.slab(dark),
                        )
                      : SoftTokens.slab(dark),
                  borderColor: chosen ? accent : null,
                  borderWidth: 1.5,
                )
              : BoxDecoration(
                  // (a calm row: a faint fill and a hairline, not a heavy outline; the chosen one in the accent)
                  color: chosen
                      ? accent.withValues(alpha: .12)
                      : ink.withValues(alpha: dark ? .06 : .04),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: chosen ? accent : ink.withValues(alpha: .08),
                    width: chosen ? 1.6 : 1,
                  ),
                ),
          child: Column(
            children: [
              Row(
                children: [
                  if (lead != null) ...[
                    Icon(lead, size: compact ? 19 : 24, color: ink),
                    SizedBox(width: compact ? 8 : 10),
                  ],
                  if (lead == null || tag.isNotEmpty)
                    flagMark(
                      server.flag,
                      width: (lead != null ? 30 : 38) * (compact ? .8 : 1),
                    ),
                  SizedBox(width: compact ? 10 : 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            name ?? title,
                            maxLines: 1,
                            style: mono(
                              context,
                              compact ? 12.5 : 15,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          [
                            if (type.isNotEmpty) type,
                            if (now ?? chosen) 'сейчас',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono(
                            context,
                            compact ? 9.5 : 11,
                            colour: soft,
                            spacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (insecure) ...[
                    Tooltip(
                      message: 'TLS без проверки сертификата (allowInsecure)',
                      child: Icon(
                        Icons.gpp_maybe_rounded,
                        size: compact ? 14 : 16,
                        color: const Color(0xFFE6A23C),
                      ),
                    ),
                    const SizedBox(width: 5),
                  ],
                  if (pinned && onToggleStar == null) ...[
                    Icon(Icons.star_rounded, size: 15, color: accent),
                    const SizedBox(width: 6),
                  ],
                  if (bytes != null)
                    Text(
                      bytesText(bytes!),
                      style: mono(context, 13, weight: FontWeight.w800),
                    )
                  else
                    Figure(
                      delay == null ? '—' : '$delay',
                      size: compact ? 17 : 19,
                      // (slow in red itself: the accent is blue in some looks)
                      colour: delay != null && delay! >= slowAt
                          ? Palette.alert
                          : ink,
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
                            width: 40,
                            height: 44,
                            child: Center(
                              child: Icon(
                                pinned
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                size: compact ? 17 : 19,
                                color: pinned
                                    ? accent
                                    : soft.withValues(alpha: .55),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (share != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: share,
                          minHeight: 4,
                          color: Palette.red,
                          backgroundColor: ink.withValues(alpha: .1),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text(
                        '${(share! * 100).round()}%',
                        textAlign: TextAlign.right,
                        style: mono(context, 11, colour: soft),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The list's foot fading out ([on]): the last row goes soft into the window's edge, not cut straight by it.
class _FootFade extends StatelessWidget {
  const _FootFade({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) => !on
      ? child
      : ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [Colors.black, Colors.black, Colors.transparent],
            stops: [0, 1 - (28 / r.height).clamp(0.0, .3), 1],
          ).createShader(r),
          child: child,
        );
}

/// Atlas's list of the servers: cards with an edge, tall enough for a finger. Auto first, then one for each country with its
/// fastest answer; a country of several opens its servers under it, a country of one is chosen by the tap.
class _Countries extends ConsumerStatefulWidget {
  const _Countries();

  @override
  ConsumerState<_Countries> createState() => _CountriesState();
}

class _CountriesState extends ConsumerState<_Countries> {
  final _open = <String>{};
  bool _onlyStarred = false;

  @override
  Widget build(BuildContext context) {
    // built anew only when something the list shows has changed: the state changes every second (the traffic, the
    // probes), and the whole list made again under a scrolling finger stuttered
    ref.watch(
      engineProvider.select(
        (e) =>
            '${e.selected}|${e.current}|${e.autoNow}|${e.network}|${e.rules.pinned.join(',')}|${e.rules.onlyPinned}|'
            '${e.shown.map((x) => '${x.tag}=${x.delay}').join(';')}',
      ),
    );
    final s = ref.read(engineProvider);
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final softStyle = Palette.style == 4;
    final card = softStyle
        ? SoftTokens.slab(dark)
        : (dark ? const Color(0xFF1B1E24) : Colors.white);
    final ink = Palette.ink(dark);
    final soft = Palette.soft(dark);
    // the page of the sheet and the cards on it, as on the home screen; each card with its edge
    final page = Palette.paper(dark);
    final edge = softStyle
        ? Colors.transparent
        : (dark ? const Color(0xFF343A46) : const Color(0xFFDEE3ED));
    final line = softStyle ? soft.withValues(alpha: .35) : edge;
    final accent = (Palette.style == 4 && SoftTokens.m3)
        ? SoftTokens.accentTint(dark, Palette.mark(dark))
        : Palette.mark(dark);
    final plate = Color.alphaBlend(accent.withValues(alpha: .1), card);
    final auto = ConfigBuilder.autoFor(s.network);
    final delays = {for (final e in s.states) e.tag: e.delay};
    final pinnedSet = s.rules.pinned.toSet();
    final insecureTags = {
      for (final x in s.servers)
        if (Engine.isInsecureServer(x)) '${x['tag']}',
    };
    // When disconnected (`s.shown` empty), synthesize offline entries from `s.servers` so users can
    // still browse and star servers before connecting.
    final pool = s.shown.isNotEmpty
        ? s.shown
        : [
            for (final x in s.servers)
              if (!s.rules.byNetwork ||
                  Networks.isMobileOnly('${x['tag']}') ==
                      (s.network == 'mobile'))
                ServerState('${x['tag']}', null),
          ];
    final starredCount =
        pool.where((e) => pinnedSet.contains(e.tag)).length;
    if (_onlyStarred && starredCount == 0) _onlyStarred = false;
    final showStarFilter = _onlyStarred && starredCount > 0;
    final visible = showStarFilter
        ? [
            for (final e in pool)
              if (pinnedSet.contains(e.tag)) e,
          ]
        : pool;
    final groups = groupServers([
      for (final e in visible) (tag: e.tag, delay: e.delay),
    ]);
    final type = {
      for (final x in s.servers) '${x['tag']}': '${x['type']}'.toUpperCase(),
    };
    final white = pool.any((e) => ServerName.of(e.tag).whitelist);
    final manySubs = s.subs.where((x) => x.enabled).length > 1;

    Widget starButton({
      required bool starred,
      bool partial = false,
      required VoidCallback onToggle,
    }) => Tooltip(
      message: starred || partial ? 'Убрать из избранного' : 'В избранное',
      child: Semantics(
        button: true,
        label: starred || partial ? 'Убрать из избранного' : 'В избранное',
        child: SoftPress(
          pressedScale: 0.85,
          haptic: false,
          onTap: () {
            if (hapticsNow && !reduceMotionNow) {
              unawaited(HapticFeedback.selectionClick());
            }
            onToggle();
          },
          onLongPress: () {
            if (hapticsNow && !reduceMotionNow) {
              unawaited(HapticFeedback.mediumImpact());
            }
            onToggle();
          },
          child: SizedBox(
            width: 44,
            height: 48,
            child: Center(
              child: Icon(
                starred
                    ? Icons.star_rounded
                    : partial
                    ? Icons.star_half_rounded
                    : Icons.star_outline_rounded,
                size: 19,
                color: (starred || partial)
                    ? accent
                    : soft.withValues(alpha: .55),
              ),
            ),
          ),
        ),
      ),
    );

    Color pingColour(int? d) => d == null || d <= 0 || d >= 65000
        ? soft
        : d >= s.slowAt
        ? Palette.alert
        : d < 80
        ? (dark ? const Color(0xFF34C77B) : const Color(0xFF16965A))
        : d >= 100
        ? (dark ? const Color(0xFFFFB830) : const Color(0xFFC88200))
        : ink;
    Widget ping(int? d, double size) => Figure(
      d == null || d <= 0 || d >= 65000 ? '—' : '$d',
      size: size,
      colour: pingColour(d),
    );
    void pick(String tag) {
      unawaited(engine.choose(tag));
      Navigator.of(context).pop();
    }

    // a row is a card of its own, tall enough for a finger. When [trailingStar] is provided, it sits
    // outside the InkWell so tapping ★ never ripples the card or accidentally selects the row.
    Widget row({
      required Widget lead,
      required String title,
      required String under,
      required Widget end,
      Widget? trailingStar,
      required VoidCallback onTap,
      VoidCallback? onLongPress,
      bool marked = false,
      bool filled = false,
      bool small = false,
    }) => Padding(
      padding: EdgeInsets.fromLTRB(small ? 18 : 0, 0, 0, softStyle ? 8 : 6),
      child: DecoratedBox(
        decoration: softStyle
            ? SoftTokens.raisedDeco(
                dark,
                radius: 20,
                color: filled ? plate : card,
                borderColor: marked || filled ? accent : null,
                borderWidth: filled ? 1.6 : 1.3,
              )
            : const BoxDecoration(),
        child: Material(
          color: softStyle ? Colors.transparent : (filled ? plate : card),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(softStyle ? 20 : 17),
            side: softStyle
                ? BorderSide.none
                : BorderSide(
                    color: marked || filled ? accent : edge,
                    width: filled ? 1.6 : 1.2,
                  ),
          ),
          // (no clip of its own on every card: the press is rounded by the ink well)
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: trailingStar != null
                      ? BorderRadius.horizontal(
                          left: Radius.circular(softStyle ? 20 : 17),
                        )
                      : BorderRadius.circular(softStyle ? 20 : 17),
                  splashColor: softStyle ? Colors.transparent : null,
                  highlightColor: softStyle ? Colors.transparent : null,
                  hoverColor: softStyle ? Colors.transparent : null,
                  onTap: onTap,
                  onLongPress: onLongPress,
                  onSecondaryTap: onLongPress,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: small ? 50 : 56),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        14,
                        7,
                        trailingStar != null ? 6 : 14,
                        7,
                      ),
                      child: Row(
                        children: [
                          SizedBox(width: 34, child: Center(child: lead)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: mono(
                                    context,
                                    small ? 14 : 15.5,
                                    weight: FontWeight.w800,
                                    spacing: 0,
                                  ),
                                ),
                                if (under.isNotEmpty)
                                  Text(
                                    under,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: mono(
                                      context,
                                      11,
                                      colour: marked ? accent : soft,
                                      spacing: 0,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          end,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ?trailingStar,
            ],
          ),
        ),
      ),
    );

    final list = <Widget>[];
    // Auto is inside the scrollable list so landscape/split-screen never overflows the Column.
    list.add(
      row(
        filled: s.selected == auto,
        lead: Icon(Icons.auto_awesome_rounded, size: 24, color: accent),
        title: 'Авто',
        under: [
          if (s.rules.onlyPinned && starredCount > 0) '★ $starredCount',
          s.autoNow == null
              ? 'выбирает лучший сервер'
              : 'сейчас ${ServerName.of(s.autoNow!).label}',
        ].join(' · '),
        end: ping(s.autoNow == null ? null : delays[s.autoNow], 19),
        onTap: () => pick(auto),
      ),
    );
    for (final g in groups) {
      final key = '${g.name}|${g.flag}';
      final one = g.servers.length == 1;
      final here = g.servers.any((x) => x.tag == s.current);
      final open = !one && _open.contains(key);
      final groupSubs = manySubs
          ? {
              for (final x in g.servers)
                if ((s.providers[x.tag] ?? '').isNotEmpty)
                  shortSub(s.providers[x.tag]!),
            }.where((e) => e.isNotEmpty).take(3).join(', ')
          : '';
      final anyStarred = g.servers.any((x) => pinnedSet.contains(x.tag));
      final allStarred = g.servers.every((x) => pinnedSet.contains(x.tag));
      final hasInsecure = g.servers.any((x) => insecureTags.contains(x.tag));
      list.add(
        row(
          lead: flagMark(g.flag, width: 32),
          title: g.name,
          under: [
            serversWord(g.servers.length),
            if (groupSubs.isNotEmpty) groupSubs,
            if (here) 'сейчас здесь',
          ].join(' · '),
          marked: here,
          end: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasInsecure) ...[
                const Tooltip(
                  message: 'TLS без проверки сертификата (allowInsecure)',
                  child: Icon(
                    Icons.gpp_maybe_rounded,
                    size: 15,
                    color: Color(0xFFE6A23C),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              ping(g.best, 19),
            ],
          ),
          trailingStar: starButton(
            starred: one ? pinnedSet.contains(g.servers.first.tag) : allStarred,
            partial: !one && anyStarred && !allStarred,
            onToggle: one
                ? () => engine.togglePin(g.servers.first.tag)
                : () => engine.togglePinGroup(g.servers.map((x) => x.tag)),
          ),
          onTap: one
              ? () => pick(g.servers.first.tag)
              : () => setState(() => open ? _open.remove(key) : _open.add(key)),
          onLongPress: () {
            if (hapticsNow && !reduceMotionNow) {
              unawaited(HapticFeedback.mediumImpact());
            }
            if (one) {
              engine.togglePin(g.servers.first.tag);
            } else {
              engine.togglePinGroup(g.servers.map((x) => x.tag));
            }
          },
        ),
      );
      if (!open) continue;
      // an opened country: its servers under it, a step to the right
      for (final x in g.servers) {
        list.add(
          row(
            small: true,
            lead: flagMark(g.flag, width: 22),
            title: ServerName.of(x.tag).title,
            under: [
              if (manySubs) shortSub(s.providers[x.tag] ?? ''),
              type[x.tag] ?? '',
              if (x.tag == s.current) 'сейчас',
            ].where((e) => e.isNotEmpty).join(' · '),
            marked: x.tag == s.current,
            end: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (insecureTags.contains(x.tag)) ...[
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
                ping(x.delay, 16),
              ],
            ),
            trailingStar: starButton(
              starred: pinnedSet.contains(x.tag),
              onToggle: () => engine.togglePin(x.tag),
            ),
            onTap: () => pick(x.tag),
            onLongPress: () {
              if (hapticsNow && !reduceMotionNow) {
                unawaited(HapticFeedback.mediumImpact());
              }
              engine.togglePin(x.tag);
            },
          ),
        );
      }
    }

    return Material(
      color: page,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        // (not tall: the home screen stays in sight over it)
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .8,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 9),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Серверы',
                            style: mono(context, 19, weight: FontWeight.w800),
                          ),
                          Text(
                            '${networkName(s.network)} · ${serversWord(pool.length)}${white ? ' · через БС' : ''}',
                            style: mono(
                              context,
                              11.5,
                              colour: soft,
                              spacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // the fastest server now, as the bolt on the card
                    softStyle
                        ? SoftPress(
                            pressedScale: 0.93,
                            onTap: () {
                              unawaited(engine.chooseBest());
                              Navigator.of(context).pop();
                            },
                            child: SoftRecessed(
                              circle: true,
                              width: 50,
                              height: 50,
                              color: SoftTokens.well(dark),
                              padding: const EdgeInsets.all(7),
                              child: SoftRaised(
                                circle: true,
                                width: 36,
                                height: 36,
                                child: Center(
                                  child: Icon(
                                    Icons.bolt_rounded,
                                    size: 21,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : IconButton(
                            onPressed: () {
                              unawaited(engine.chooseBest());
                              Navigator.of(context).pop();
                            },
                            style: IconButton.styleFrom(
                              backgroundColor: card,
                              side: BorderSide(color: edge, width: 1.2),
                              fixedSize: const Size(48, 48),
                            ),
                            color: accent,
                            icon: const Icon(Icons.bolt_rounded, size: 24),
                            tooltip: 'Самый быстрый',
                          ),
                  ],
                ),
              ),
              if (starredCount > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: SegmentedChoice(
                    height: 36,
                    compact: true,
                    labels: ['Все', 'Избранные ($starredCount)'],
                    icons: const [Icons.dns_outlined, Icons.star_rounded],
                    selected: showStarFilter ? 1 : 0,
                    onChanged: (i) => setState(() => _onlyStarred = i == 1),
                  ),
                ),
              // Auto plus up to five cards of countries in sight, none cut by the foot; shadows stay unclipped.
              Flexible(
                child: SizedBox(
                  height:
                      math.min(6, list.length) *
                          (math.max(
                                56.0,
                                14 +
                                    38 *
                                        MediaQuery.textScalerOf(context).scale(1),
                              ) +
                              (softStyle ? 8 : 6)) +
                      8,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    itemCount: list.length,
                    itemBuilder: (context, i) => list[i],
                  ),
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

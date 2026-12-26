import 'package:avet/data/app_names.dart';
import 'dart:async';
import 'dart:io' show InternetAddressType, NetworkInterface, Platform;
import 'dart:math' as math;

import 'package:avet/platform/window_chrome.dart';
import 'package:avet/config/config_builder.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/data/city_names.dart';
import 'package:avet/data/country_names.dart';
import 'package:avet/data/server_name.dart';
import 'package:avet/ui/pixel_flag.dart';
import 'package:avet/ui/shown.dart';
import 'package:avet/ui/home_city.dart';
import 'package:avet/ui/atlas_map.dart';
import 'package:avet/data/sub_name.dart';
import 'package:avet/state/diag.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/add_subscription.dart';
import 'package:avet/ui/best_bolt.dart';
import 'package:avet/ui/dock_sheets.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/pull_ping.dart';
import 'package:avet/ui/rolling_figure.dart';
import 'package:avet/ui/settings_page.dart';
import 'package:avet/ui/sites_block.dart' show serviceNames;
import 'package:avet/ui/toast.dart';
import 'package:avet/ui/wordmark.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:avet/ui/home_page.dart' show gamesSaid;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Atlas: the way from the phone to the server drawn over a dotted map in the accent, with the ping large in its
/// corner and the modes down its side; the servers as a deck of cards (the one in use in front, the next countries
/// peeping behind it: swiped down, the front card goes to the back and the next country is taken); the multi-servers as
/// tickets in a grid below; a floating bar of the tabs (see the shell).
class AtlasHome extends ConsumerWidget {
  const AtlasHome({super.key});

  /// the accent's two shades: a lighter one and a deeper one
  static (Color, Color) shades(bool dark) {
    if (Palette.neutralMono) {
      return dark
          ? (const Color(0xFFFFFFFF), const Color(0xFFFFFFFF))
          : (const Color(0xFF000000), const Color(0xFF000000));
    }
    final hsl = HSLColor.fromColor(Palette.red);
    final top = hsl
        .withLightness((hsl.lightness + (dark ? .02 : .08)).clamp(0, 1))
        .toColor();
    final bottom = hsl
        .withLightness((hsl.lightness - (dark ? .1 : .03)).clamp(0, 1))
        .toColor();
    return (top, bottom);
  }

  /// what a text on the accent may be: a very light accent (lime, yellow) takes the ink instead of white
  static Color onAccent() => Palette.neutralMono ? (Palette.red == Colors.white ? Colors.black : Colors.white) : Palette.red.computeLuminance() > .55
      ? const Color(0xFF111111)
      : Colors.white;

  static TextStyle big(double size, Color colour) => TextStyle(
    fontFamily: 'Unbounded',
    fontWeight: FontWeight.w800,
    fontSize: size,
    height: 1.05,
    letterSpacing: -.5,
    color: colour,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // (only while in sight, as the other tabs: hidden under them, the map and the deck were built anew every second)
    final s = watchShown(ref, context);
    _AtlasWatch.outer = DateTime.now();
    _AtlasWatch.context = context;
    _AtlasWatch.ensure();
    final dark = isDark(context);
    final top = MediaQuery.viewPaddingOf(context).top;
    final (light, _) = shades(dark);
    final subs = s.subs.where((x) => x.enabled).toList();
    final current = s.current;
    final name = current == null ? null : ServerName.of(current);

    // the map of the countries as the page's ground at the top (under the subscription's line), the deck under it, and
    // at the foot one compact card: the multi-servers in a row, the modes as one switch under them
    final ink = Palette.ink(dark);
    final soft = Palette.soft(dark);
    final card = dark ? const Color(0xFF1B1E24) : Colors.white;
    final mapInk = dark ? light : Palette.mark(dark);
    final shadow = [
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? .25 : .045),
        blurRadius: 14,
        offset: const Offset(0, 4),
      ),
    ];

    // --- the subscription and the settings, over the map
    final header = Padding(
      padding: EdgeInsets.fromLTRB(20, top + 2, 8, 0),
      child: Row(
        children: [
          Expanded(
            // (all of them in one line: the line grows smaller to fit, the last one was cut off with "…")
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: subs.isEmpty
                  ? () => unawaited(showAddSubscription(context, ref))
                  : null,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    // every subscription on: its name and the days left; under a week left, in red
                    children: subs.isEmpty
                        ? [const TextSpan(text: 'Нет подписки · добавить')]
                        : [
                          for (final (i, x) in subs.indexed) ...[
                            if (i > 0)
                              TextSpan(
                                text: '   ',
                                style: TextStyle(color: soft),
                              ),
                            if (s.subErrors.contains(x.url))
                              const TextSpan(
                                text: '● ',
                                style: TextStyle(
                                  color: Color(0xFFE6A23C),
                                  fontSize: 10,
                                ),
                              ),
                            TextSpan(text: shortSub(x.name)),
                            if (x.expire != null)
                              () {
                                final days = math.max(
                                  x.expire!.difference(DateTime.now()).inDays,
                                  0,
                                );
                                return TextSpan(
                                  text: ' · $days дн.',
                                  style: TextStyle(
                                    color: days < 7 ? Palette.alert : soft,
                                    fontWeight: FontWeight.w600,
                                  ),
                                );
                              }(),
                          ],
                        ],
                ),
                maxLines: 1,
                style: mono(
                  context,
                  14,
                  weight: FontWeight.w800,
                  colour: subs.isEmpty ? Palette.mark(dark) : ink,
                  spacing: 0,
                ),
              ),
              ),
            ),
          ),
          // the subscriptions loaded again, and the settings: black in the light theme, white in the dark one, no
          // plates, a wide place to tap (48 by 56)
          for (final (hint, icon, tap) in [
            (
              'Обновить подписки',
              Icons.sync_rounded,
              s.updating.isNotEmpty
                  ? null
                  : () => unawaited(
                      ref.read(engineProvider.notifier).refreshAll(),
                    ),
            ),
            (
              'Настройки',
              Icons.settings_rounded,
              () => unawaited(openPage(context, const SettingsPage())),
            ),
          ])
            Semantics(
              button: true,
              label: hint,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: tap,
                child: Container(
                  width: 48,
                  height: 56,
                  alignment: Alignment.center,
                  // (while they load, a ring turns in the sign's place)
                  child: icon == Icons.sync_rounded && s.updating.isNotEmpty
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: dark ? Colors.white : Colors.black,
                          ),
                        )
                      : Icon(
                          icon,
                          size: 25,
                          color: dark ? Colors.white : Colors.black,
                        ),
                ),
              ),
            ),
        ],
      ),
    );

    // --- the map as the ground: it fades into the paper at its foot
    Widget map(double height, {EdgeInsets? frame}) => SizedBox(
      height: height,
      child: ClipRect(
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x55000000),
              Color(0xFF000000),
              Color(0xFF000000),
              Color(0x00000000),
            ],
            stops: [0, .16, .8, 1],
          ).createShader(r),
          child: ValueListenableBuilder(
            valueListenable: Engine.place,
            builder: (context, at, _) => ValueListenableBuilder(
              valueListenable: Engine.bridges,
              builder: (context, _, _) => ValueListenableBuilder(
                // the server the deck shows in front (one swiped to before the core names it): the map follows the card,
                // not the core's first answers, which named the old server now and then and moved the map back and forth
                valueListenable: _Deck.shown,
                builder: (context, shownTag, _) {
                  final mapName = shownTag != null
                      ? ServerName.of(shownTag)
                      : name;
                  // a whitelist server: where its bridge is (asked once)
                  final mapTag = shownTag ?? current;
                  final whitelisted = mapName?.whitelist ?? false;
                  if (whitelisted && mapTag != null) {
                    unawaited(
                      ref.read(engineProvider.notifier).locateBridge(mapTag),
                    );
                  }
                  final bridgeAt = mapTag == null
                      ? null
                      : Engine.bridges.value[mapTag];
                  // (a city chosen abroad takes the map's home to its country)
                  final home = Engine.manualCountry ?? s.homeCountry;
                  return AtlasMap(
                    // (a new accent paints the map anew: it kept the old one)
                    key: ValueKey(mapInk.toARGB32()),
                    home: home,
                    homeAt: at == null ? null : Offset(at.lon, at.lat),
                    homeFlag: home.length == 2
                        ? String.fromCharCodes(
                            home.toUpperCase().codeUnits.map(
                              (c) => 0x1F1E6 + c - 0x41,
                            ),
                          )
                        : null,
                    onHomeTap: () => unawaited(
                      openHomeCity(context, ref.read(engineProvider.notifier)),
                    ),
                    homeLabel: at != null && at.city.isNotEmpty
                        ? (cityNamesRu[at.city] ?? at.city)
                        : countryNamesRu[home.toUpperCase()],
                    server: mapName?.flag == null
                        ? ''
                        : _euSpread(
                            countryOfTag(mapName!.flag!),
                            mapName.title,
                          ),
                    serverFlag: mapName?.flag,
                    serverTitle: mapName?.title,
                    bridge: mapName?.whitelist ?? false,
                    bridgePlace: bridgeAt == null
                        ? null
                        : Offset(bridgeAt.lon, bridgeAt.lat),
                    topReserve: top + 62,
                    bottomReserve: frame?.bottom ?? 46,
                    bridgeCity: bridgeAt == null || bridgeAt.city.isEmpty
                        ? null
                        : (cityNamesRu[bridgeAt.city] ?? bridgeAt.city),
                    live: s.on,
                    colour: mapInk,
                    glow: Palette.mark(dark),
                    // (the points below the subscriptions' line: a name over a point stands clear of it)
                    frame: frame ?? EdgeInsets.fromLTRB(40, top + 44, 40, 56),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    // --- the multi-servers in one row: each service's delay and its name, no flags; a service that goes by a server of
    // another country than the one in front has its delay in the accent (a slow one in red)
    final sites = s.rules.homeSites;
    final multiOn = s.network == 'mobile'
        ? s.rules.siteGroupsLte
        : s.rules.siteGroups;
    final mainCountry = s.current == null
        ? null
        : ServerName.of(s.current!).country;
    Widget site(int i, String k) {
      final ms = s.on && s.sitesMeasured ? s.sites[k] : null;
      final slow = ms != null && ms >= s.slowAt;
      final tag = s.siteServers[k];
      final elsewhere =
          s.on &&
          multiOn &&
          tag != null &&
          mainCountry != null &&
          ServerName.of(tag).country != mainCountry;
      return Expanded(
        // (a little room between the names where the row is narrow)
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  ms == null ? (s.on ? '…' : '—') : '$ms',
                  maxLines: 1,
                  style: big(
                    17.5,
                    slow
                        ? Palette.alert
                        : elsewhere
                        ? Palette.mark(dark)
                        : ink,
                  ),
                ),
              ),
              // (room over the name)
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  serviceNames[k] ?? (k.startsWith('app-') ? AppNames.label(k.substring(4)) : k),
                  maxLines: 1,
                  style: mono(context, 11, colour: soft, spacing: 0),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final answered = s.pings.whereType<int>().toList();
    var jitter = 0.0;
    for (var i = 1; i < answered.length; i++) {
      jitter += (answered[i] - answered[i - 1]).abs();
    }
    if (answered.length > 1) jitter /= answered.length - 1;
    Widget tile(
      String label,
      String value,
      String note, {
      Color? colour,
      VoidCallback? onTap,
    }) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          decoration: squircleDeco(
            color: card,
            radius: 18,
            shadows: shadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono(context, 11.5, colour: soft, spacing: 0),
              ),
              // (room between the lines: they were pressed together)
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Text(
                  value,
                  maxLines: 1,
                  style: big(21, colour ?? ink).copyWith(height: 1.1),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono(context, 10.5, colour: soft, spacing: 0),
              ),
            ],
          ),
        ),
      ),
    );
    final tilesRow = SizedBox(
      height: 84 * MediaQuery.textScalerOf(context).scale(1),
      child: Builder(
        builder: (context) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SecondTick(
              builder: (context) => tile(
                'В сети',
                s.on && s.since != null
                    ? clockText(DateTime.now().difference(s.since!))
                    : '—',
                // (Superlight keeps no flows: the core's own totals there)
                s.on
                    ? bytesText(
                        s.rules.superLight
                            ? s.totalUp + s.totalDown
                            : s.vpnBytes + s.directBytes,
                      )
                    : 'VPN выключен',
              ),
            ),
            const SizedBox(width: 8),
            tile(
              'Стабильность',
              s.on ? '${(100 - s.loss).round().clamp(0, 100)}%' : '—',
              s.on && answered.length > 1
                  ? 'разброс ±${jitter.round()} мс'
                  : 'по пингу',
              // (in the accent; red only when it is not steady at all)
              colour: s.on && s.loss > 30 ? Palette.alert : Palette.mark(dark),
            ),
            const SizedBox(width: 8),
            tile(
              'Активные',
              s.on ? '${s.answering.length}' : '—',
              s.on
                  ? (s.sleeping.isEmpty
                        ? 'из ${s.shown.length} серверов'
                        : 'из ${s.shown.length} · спят ${s.sleeping.length}')
                  : 'серверов',
              // (a tap lists the servers answering, as the other looks' "активных" does)
              onTap: s.on && s.answering.isNotEmpty
                  ? () => unawaited(showAnsweringServers(context))
                  : null,
            ),
          ],
        ),
      ),
    );
    final tiles = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: tilesRow,
    );

    final sharing =
        s.rules.sharing &&
        !s.rules.superLight &&
        defaultTargetPlatform != TargetPlatform.windows;

    // (on a small screen without the multi-servers' row: so the rest fits without a scroll)
    Widget footWith({required bool sitesRow, double margin = 16}) => Container(
      margin: EdgeInsets.symmetric(horizontal: margin),
      // (the modes alone stand in the middle of the block: the room over the multi-servers' row left them low)
      padding: sitesRow || sharing
          ? const EdgeInsets.fromLTRB(6, 16, 6, 4)
          : const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: squircleDeco(
        color: card,
        radius: 22,
        shadows: shadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // (sharing on: in the place of the multi-servers, what to type on the other device)
          if (sitesRow || sharing) ...[
            if (sharing)
              _ShareRow(
                port: s.rules.sharePort,
                password: s.rules.sharePass,
                ink: ink,
                soft: soft,
              )
            else
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openSiteServers(context),
                child: Row(
                  children: [
                    for (final (i, k) in sites.indexed) ...[
                      // (thin lines tell one from the next)
                      if (i > 0)
                        Container(
                          width: 1,
                          height: 30,
                          color: ink.withValues(alpha: .14),
                        ),
                      site(i, k),
                    ],
                  ],
                ),
              ),
            // (the line between the multi-servers and the modes: in the accent when they are on for the network the phone
            // is on, grey as before when they are not)
            Container(
              height: multiOn ? 1.5 : 1,
              margin: const EdgeInsets.fromLTRB(10, 14, 10, 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(1),
                color: multiOn
                    ? Palette.mark(dark).withValues(alpha: dark ? .6 : .5)
                    : ink.withValues(alpha: dark ? .1 : .06),
              ),
            ),
          ],
          const SizedBox(height: 40, child: _AtlasModes()),
        ],
      ),
    );

    return AnimatedOpacity(
      // (off, the page is only faded: the same wrapping always — the grey filter put on and taken off made the page
      // built anew under it, and its deck and map stopped following the state)
      // (not on a computer with no subscription yet: the button that adds one must not look switched off)
      opacity:
          s.phase == Phase.off &&
              !(defaultTargetPlatform == TargetPlatform.windows &&
                  s.subs.isEmpty)
          ? .55
          : 1,
      duration: reduceMotionNow
          ? Duration.zero
          : const Duration(milliseconds: 300),
      // the page's height measured as it is laid out and given to an ordinary build, not a LayoutBuilder: after the app
      // came back from the background Atlas's LayoutBuilder stopped building (the page stood still, every number and the
      // map as they were, while the state went on: see [_AtlasWatch])
      child: _HeightProbe(
        size: MediaQuery.sizeOf(context),
        child: ValueListenableBuilder<({double height, Size window})?>(
          key: ValueKey(_AtlasWatch.epoch),
          valueListenable: _AtlasWatch.measured,
          builder: (context, measured, _) {
            // (the first frame of a cold start is left empty: the page's height is not known yet, and built with a guess
            // the foot ran off the screen for a moment, only the map was seen, and the rest came in with a jerk)
            // (a height measured for another window — turned, folded, unfolded — is not the height of this one: the page
            // was built for it for a frame, and ran off the screen)
            if (measured == null ||
                measured.window != MediaQuery.sizeOf(context)) {
              return const SizedBox.expand();
            }
            final h = measured.height;
            final box = BoxConstraints(
              maxHeight: h.isFinite
                  ? h
                  : MediaQuery.sizeOf(context).height - 150,
            );
            _AtlasWatch.inner = DateTime.now();
            final scale = MediaQuery.textScalerOf(context).scale(1);
            // the deck's least height (larger letters take more room)
            // the deck as tall as its card and the small edge of the next one above (the map takes what is left)
            final deckHeight = 36 + 390 * scale + 14;
            // the map down to where its card ended before: the line, the modes' room and a quarter of the screen
            // (the map gives the deck and the widgets their room)
            final mapHeight =
                top +
                56 +
                (box.maxHeight.isFinite
                    ? (box.maxHeight * .1).clamp(70.0, 160.0)
                    : 160.0);
            final bareFoot = 52.0 * scale + 84 * scale + 10;
            final fullFoot =
                (sites.isEmpty ? 52.0 : 160.0) * scale + 84 * scale + 10;
            bool fits(double footHeight) =>
                box.maxHeight.isFinite &&
                box.maxHeight >= mapHeight + deckHeight + footHeight + 30;
            // the multi-servers only when all fits with them (a page that does not fit even without them scrolls)
            // (no multi-servers in Superlight: their row would stand empty in the room the old panel left)
            final sitesRow =
                sites.isNotEmpty && !s.rules.superLight && fits(fullFoot);
            final small = !fits(bareFoot);
            final foot = footWith(sitesRow: sitesRow);
            final mapBox = SizedBox(
              height: mapHeight,
              child: Stack(
                children: [
                  Positioned.fill(child: map(mapHeight)),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Center(child: _Mark()),
                  ),
                  Positioned(left: 0, right: 0, top: 0, child: header),
                ],
              ),
            );
            final lower = [
              SizedBox(height: deckHeight, child: const _Deck()),
              const SizedBox(height: 10),
              tiles,
              const SizedBox(height: 12),
              foot,
              const SizedBox(height: 14),
            ];
            // a wide screen, as wide as it is tall or more (a car's, a phone on its side, a foldable opened): the deck, the tiles and the foot stand in the left half,
            // shrunk as a whole to the height there is (no scrolling: it was cut at the bottom), the map takes the right
            // half from top to bottom; the subscriptions' line is over the top left and the gear over the map
            final windowWidth = MediaQuery.sizeOf(context).width;
            // on a computer the window is laid out as the opened foldable, whatever its shape: the map the whole ground,
            // the card in the middle, the blocks under it, not stretched over a wide window
            final pc = defaultTargetPlatform == TargetPlatform.windows;
            Widget narrow(Widget child) => pc
                ? Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 940),
                      child: child,
                    ),
                  )
                : child;
            if (box.maxHeight.isFinite &&
                windowWidth >= 700 &&
                (pc || windowWidth >= box.maxHeight)) {
              // nearly square (a foldable opened): halves left the blocks pushed aside and the map cut down the middle.
              // The map is the whole ground, the pair framed in a band under the header with a point at either side;
              // under it the card in the middle with the other servers at its sides, then the blocks across the width.
              if (pc ||
                  windowWidth < MediaQuery.sizeOf(context).height * 1.25) {
                // (a computer's window: hardly any room is held over the card, so that the blocks can be larger)
                final band = pc
                    ? 24.0
                    : (box.maxHeight * .14).clamp(90.0, 150.0);
                final cardHeight = 354 * scale + 14;
                final from = top + 56 + band;
                final room = box.maxHeight - from - 8;
                var row = sites.isNotEmpty && !s.rules.superLight;
                double need(bool row) =>
                    cardHeight +
                    (sharing
                        ? math.max(fullFoot, 160 * scale + 84 * scale + 10)
                        : row
                        ? fullFoot
                        : bareFoot) +
                    24;
                // on a computer the blocks also grow with the window, as far as its height and width let them
                final most = pc
                    ? math.max(1.0, math.min(1.35, windowWidth / 964))
                    : 1.0;
                var fit = math.min(most, room / need(row));
                if (row && fit < .66) {
                  row = false;
                  fit = math.min(most, room / need(false));
                }
                final overhang = s.rules.superLight
                    ? 0.0
                    : math.max(
                        0.0,
                        MediaQuery.sizeOf(context).height - box.maxHeight,
                      );
                return CustomPaint(
                  foregroundPainter: _PaintMark(),
                  child: PullPing(
                    local: true,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          bottom: -overhang,
                          child: map(
                            box.maxHeight + overhang,
                            frame: EdgeInsets.fromLTRB(
                              64,
                              top + 56,
                              64,
                              // (the map's two points keep their own band, which goes down behind the card)
                              box.maxHeight +
                                  overhang -
                                  (pc ? top + 56 + 110 : from),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          top: from,
                          bottom: 0,
                          // (laid out as wide as the screen is once shrunk to the height there is: the blocks take the
                          // whole width)
                          child: FittedBox(
                            fit: pc ? BoxFit.contain : BoxFit.scaleDown,
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: math.max(windowWidth / fit, 411.0),
                              height: room / fit,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  narrow(
                                    SizedBox(
                                      height: cardHeight,
                                      child: const _Deck(sides: true),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  narrow(tiles),
                                  const SizedBox(height: 12),
                                  narrow(footWith(sitesRow: row)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          // (just over the card, clear of the route and the names on the map; on a computer the map is tall
                          // there and its route ran through the mark, so it stands in the header's row)
                          top: pc ? top + 6 : from - 8,
                          child: const Center(child: _Mark()),
                        ),
                        Positioned(left: 0, right: 0, top: 0, child: header),
                        // on a computer there is no card to show without a subscription, and nothing said where to add
                        // one but the wheel in the corner
                        if (pc && s.subs.isEmpty)
                          Positioned.fill(
                            child: Center(
                              child: FilledButton.icon(
                                onPressed: () => unawaited(
                                  openPage(context, subscriptionsPage()),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Palette.mark(dark),
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(260, 60),
                                  textStyle: mono(
                                    context,
                                    17,
                                    weight: FontWeight.w800,
                                    spacing: 0,
                                  ),
                                ),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Добавить подписку'),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }
              final colWidth = windowWidth / 2;
              final room = box.maxHeight - (top + 56) - 8;
              final cardHeight = 354 * scale + 14;
              var row = sites.isNotEmpty && !s.rules.superLight;
              double strip(bool row) => (row || sharing ? 124 : 84) * scale;
              double need(bool row) => cardHeight + strip(row) + 12;
              var fit = math.min(1.0, room / need(row));
              // (too small to read with the multi-servers' row: it goes, the rest is larger)
              if (row && fit < .66) {
                row = false;
                fit = math.min(1.0, room / need(false));
              }
              // (as wide as the column once shrunk, and never too narrow for the countries beside the card)
              final inner = math.max(math.min(colWidth / fit, 960.0), 560.0);
              final wideLower = [
                SizedBox(
                  height: cardHeight,
                  child: const _Deck(sides: true, oneSide: true),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    height: strip(row),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 52, child: tilesRow),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 48,
                          child: footWith(sitesRow: row, margin: 0),
                        ),
                      ],
                    ),
                  ),
                ),
              ];
              // the dock stands across the whole width, as on the other tabs (narrowed on this one it jumped at a swipe):
              // the map goes down behind it on the right, its points and the name kept above
              // (Superlight's own panel keeps the whole width: nothing of the map goes under it)
              final overhang = s.rules.superLight
                  ? 0.0
                  : math.max(
                      0.0,
                      MediaQuery.sizeOf(context).height - box.maxHeight,
                    );
              return CustomPaint(
                foregroundPainter: _PaintMark(),
                child: PullPing(
                  local: true,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        top: top + 56,
                        bottom: 0,
                        width: colWidth,
                        // (the blocks as a whole shrunk to the height there is, and the room left shared in equal gaps)
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            width: inner,
                            height: room / fit,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: wideLower,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: -overhang,
                        width: windowWidth - colWidth,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: map(
                                box.maxHeight + overhang,
                                frame: EdgeInsets.fromLTRB(
                                  40,
                                  top + 44,
                                  40,
                                  56 + overhang,
                                ),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: overhang + 8,
                              child: Center(child: _Mark()),
                            ),
                          ],
                        ),
                      ),
                      Positioned(left: 0, right: 0, top: 0, child: header),
                    ],
                  ),
                ),
              );
            }
            final body = [
              if (small)
                mapBox
              else ...[
                // (no LayoutBuilder here: one whose constraints did not change kept its old map when Auto moved)
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(child: map(double.infinity)),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Center(child: _Mark()),
                      ),
                      Positioned(left: 0, right: 0, top: 0, child: header),
                    ],
                  ),
                ),
                // a pull down to measure again moves what is under the map down a little; the map stays and fills the
                // room (the page went down whole before, and the top was left empty)
                ValueListenableBuilder(
                  valueListenable: PullPing.shift,
                  builder: (context, v, child) => AnimatedContainer(
                    duration: v.$2 || reduceMotionNow
                        ? Duration.zero
                        : const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    transform: Matrix4.translationValues(0, v.$1, 0),
                    child: child,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: lower,
                  ),
                ),
              ],
              if (small) ...lower,
            ];
            // (a pull down over the page measures every server again, as on the other looks; the deck's own swipes
            // stay the deck's)
            if (!small) {
              return CustomPaint(
                foregroundPainter: _PaintMark(),
                child: PullPing(
                  still: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: body,
                  ),
                ),
              );
            }
            return CustomPaint(
              foregroundPainter: _PaintMark(),
              child: PullPing(
                local: true,
                child: ListView(
                  padding: EdgeInsets.zero,
                  physics: const ClampingScrollPhysics(),
                  children: body,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The servers that only say "Europe" (the bypasses of the whitelists, under the flag of the Union) stand in different parts of
/// it on the map by their family: the spruce in Germany, the bypasses in Poland, the anti-jammers in the Netherlands.
String _euSpread(String code, String title) {
  if (code != 'EU') return code;
  final t = title.toLowerCase();
  if (t.contains('ёлк') || t.contains('елк')) return 'DE';
  if (t.contains('антиглуш')) return 'NL';
  if (t.contains('обход')) return 'PL';
  return code;
}

/// The address and the port of the shared proxy, for the other device: the phone's address in its Wi-Fi (or in the
/// network of its own hotspot) and the port. A tap copies them.
class _ShareRow extends StatefulWidget {
  const _ShareRow({
    required this.port,
    required this.password,
    required this.ink,
    required this.soft,
  });

  final int port;
  final String password;
  final Color ink;
  final Color soft;

  @override
  State<_ShareRow> createState() => _ShareRowState();
}

class _ShareRowState extends State<_ShareRow> {
  String? _address;
  Timer? _again;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
    // (the phone moves to another network, or its hotspot is turned on)
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _again = Timer.periodic(
        const Duration(seconds: 10),
        (_) => unawaited(_look()),
      );
    }
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  /// the hotspot's own network first, then Wi-Fi; never the tunnel or the mobile network (nothing reaches those)
  Future<void> _look() async {
    String? found;
    try {
      final all = await NetworkInterface.list(type: InternetAddressType.IPv4);
      int rank(String n) => n.startsWith('swlan') || n.startsWith('ap')
          ? 0
          : n.startsWith('wlan')
          ? 1
          : n.startsWith('eth') || n.startsWith('rndis')
          ? 2
          : 9;
      final good = [
        for (final i in all)
          if (rank(i.name) < 9 && i.addresses.isNotEmpty) i,
      ]..sort((a, b) => rank(a.name).compareTo(rank(b.name)));
      if (good.isNotEmpty) found = good.first.addresses.first.address;
    } catch (_) {}
    if (mounted && found != _address) setState(() => _address = found);
  }

  @override
  Widget build(BuildContext context) {
    final address = _address;
    final value = address == null
        ? 'порт ${widget.port}'
        : '$address : ${widget.port}';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        unawaited(
          Clipboard.setData(
            ClipboardData(
              text: address == null
                  ? '${widget.port}'
                  : '$address:${widget.port}',
            ),
          ),
        );
        toast('Скопировано');
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: mono(
                context,
                17.5,
                weight: FontWeight.w800,
                colour: widget.ink,
                spacing: 0,
              ),
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              address == null
                  ? 'прокси для другого устройства: нужен Wi-Fi или точка доступа'
                  : 'прокси для другого устройства${widget.password.isEmpty ? '' : ' · логин avet'}',
              maxLines: 1,
              style: mono(context, 11, colour: widget.soft, spacing: 0),
            ),
          ),
        ],
      ),
    );
  }
}

/// Atlas's home stood still (the numbers, the map and the deck as a picture, minutes old) while the tabs still slid:
/// this tells which step stopped — the page not built again though the state changed, built but its inside (under
/// the LayoutBuilder) not, or built and not drawn — writes it to the log, and starts the page anew.
class _AtlasWatch {
  static DateTime outer = DateTime.now();
  static DateTime inner = DateTime.now();
  static DateTime painted = DateTime.now();
  static int epoch = 0;
  static BuildContext? context;

  /// the height the page is given (measured by [_HeightProbe])
  static final measured = ValueNotifier<({double height, Size window})?>(null);
  static Timer? _timer;
  static DateTime _fixedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// when the app came back into sight (the time away is not a page standing still)
  static DateTime _backAt = DateTime.now();
  static AppLifecycleListener? _life;

  static void ensure() {
    // (not in the tests: a timer left running fails them)
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _life ??= AppLifecycleListener(onResume: () => _backAt = DateTime.now());
    _timer ??= Timer.periodic(const Duration(seconds: 4), (_) => _check());
  }

  static void _check() {
    if (Palette.style != 3) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (!Engine.homeShown.value) return;
    final now = DateTime.now();
    if (now.difference(_backAt) < const Duration(seconds: 15)) return;
    int ago(DateTime t) => now.difference(t).inSeconds;
    final changed = ago(Engine.changedAt);
    String? what;
    // (the state changed in the last seconds, and the page was not built for longer)
    if (changed < 4 && ago(outer) > 10) {
      what = 'not built ${ago(outer)}s';
    } else if (outer.difference(inner).inSeconds > 8) {
      what =
          'built, inside not ${ago(inner)}s (height ${measured.value?.height})';
    } else if (inner.difference(painted).inSeconds > 8) {
      what = 'built, not drawn ${ago(painted)}s';
    }
    if (what == null) return;
    var where = '';
    final c = context;
    if (c != null && c.mounted) {
      final route = ModalRoute.of(c);
      final box = c.findRenderObject();
      where =
          ', route ${RouteLog.of(route)} current=${route?.isCurrent} active=${route?.isActive} '
          'shown=${route?.animation?.value.toStringAsFixed(2)} under=${route?.secondaryAnimation?.value.toStringAsFixed(2)}, '
          'box attached=${box?.attached} size=${box is RenderBox && box.hasSize ? box.size : '-'}, '
          'ticker=${TickerMode.of(c)}';
    }
    diag(
      'atlas: $what (state ${changed}s ago, pictures held ${Frozen.holding}, scheduler ${SchedulerBinding.instance.schedulerPhase.name}$where)',
    );
    if (now.difference(_fixedAt) < const Duration(seconds: 20)) return;
    _fixedAt = now;
    // every held picture let go, the inside started anew, and a frame asked for
    Frozen.release.value++;
    epoch++;
    WidgetsBinding.instance.scheduleFrame();
  }
}

/// Measures the height its child is given as it is laid out, and hands it to [_AtlasWatch.measured] after the frame.
class _HeightProbe extends SingleChildRenderObjectWidget {
  const _HeightProbe({required this.size, super.child});

  final Size size;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightProbe()..window = size;

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeightProbe renderObject,
  ) => renderObject.window = size;
}

class _RenderHeightProbe extends RenderProxyBox {
  Size window = Size.zero;

  @override
  void performLayout() {
    super.performLayout();
    final h = constraints.maxHeight;
    final size = window;
    if (_AtlasWatch.measured.value != (height: h, window: size)) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _AtlasWatch.measured.value = (height: h, window: size);
      });
      SchedulerBinding.instance.ensureVisualUpdate();
    }
  }
}

/// Notes when Atlas's page was last drawn (a new one with every build: drawn again whenever it is built).
class _PaintMark extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => _AtlasWatch.painted = DateTime.now();

  @override
  bool shouldRepaint(_PaintMark old) => true;
}

/// The deck of servers: the one in use in front, the next countries (the fastest server of each) peeping behind it.
/// Swiped down, the front card slides away and the next country is taken; swiped up, the one before comes back. A tap
/// opens the list of all the servers; "Вручную" tapped gives the choice back to Auto.
class _Deck extends ConsumerStatefulWidget {
  const _Deck({this.sides = false, this.oneSide = false});

  /// a wide screen: the other servers stand in a column at either side of the card (nothing peeps from behind it)
  final bool sides;

  /// the servers in one column at the left (a car's screen: low, and the map has the right half)
  final bool oneSide;

  /// the server the deck shows in front now (the map follows it)
  static final shown = ValueNotifier<String?>(null);

  @override
  ConsumerState<_Deck> createState() => _DeckState();
}

class _DeckState extends ConsumerState<_Deck> with TickerProviderStateMixin {
  /// the way back after a swipe not far enough (a little spring)
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  /// a swipe taken: the front card leaving and the next one settling in its place
  late final _go = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  /// (the deck keeps its state when the pulse wraps it and lets it go)
  final _deckKey = GlobalKey();

  /// a light pulse of the front card: told that "Вручную" was pressed and the choice went back to Auto
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  bool _pulsing = false;

  /// the server Auto was on at the last build, and when that was
  String? _autoFront;
  DateTime _autoSeenAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _pulseFrom = DateTime.fromMillisecondsSinceEpoch(0);
  double _drag = 0;
  double _from = 0;

  /// the swipe taken: down (1) or up (-1), where the finger and the next card were when it was let go
  int _goDir = 1;
  double _goDrag = 0;

  /// when a card was last taken by a swipe: for a few seconds its ping is its last test (the probe's history is the
  /// old server's until the new one answers, and the figure jumped)
  DateTime? _swipedAt;

  /// the server just swiped to, shown in front until the engine says it is in use (or a few seconds pass)
  String? _taken;
  DateTime? _takenAt;

  /// the servers swiped away, the last one last: swiped up, the deck goes back to it
  /// (what was chosen, Auto's group or a server; and the server it showed)
  final _history = <(String, String)>[];

  /// the servers at the sides, in the order they were put there: kept while the front stays
  List<String> _side = const [];

  /// (a computer) the sides have been put in the order of the pings since the connection
  bool _sideSorted = false;
  String? _sideFront;

  /// the order of the cards behind, kept while the front stays (so they do not change places as the pings move)
  List<String> _order = const [];
  String? _orderFront;

  /// the last server in front: its card stays when the VPN is off (with the switch on it)
  String? _lastFront;

  /// the front card's height (the room of the deck less the cards peeping above it)
  double _full = 150;

  @override
  void initState() {
    super.initState();
    _move.addListener(
      () => setState(
        () => _drag = _from * (1 - Curves.easeOutBack.transform(_move.value)),
      ),
    );
    _go.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _move.dispose();
    _go.dispose();
    _pulse.dispose();
    super.dispose();
  }

  /// back to rest with a little spring
  void _settle() {
    _from = _drag;
    _move.forward(from: 0);
  }

  /// runs the swipe taken (down: 1, up: -1), then [then] with all at rest
  void _run(int dir, VoidCallback then) {
    _goDir = dir;
    _goDrag = _drag;
    _go.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      then();
      setState(() {
        _go.value = 0;
        _drag = 0;
      });
    });
  }

  /// takes [choice] (a server, or Auto's group going back to it); [show] is the server shown in front meanwhile
  void _take(String choice, {String? show}) {
    final engine = ref.read(engineProvider.notifier);
    _taken = show ?? choice;
    _takenAt = DateTime.now();
    _swipedAt = DateTime.now();
    unawaited(
      engine.choose(choice).then((_) {
        if (!choice.startsWith('auto')) engine.watchSwiped(choice);
      }),
    );
  }

  /// the card a server stands for: one card a country; the whitelist servers ("Обход 1", "Обход 2") one card each, by
  /// their names (they share one country, and only one of them came while the rest of the deck was filled with the
  /// spare ordinary countries)
  String _cardKey(String tag) {
    final n = ServerName.of(tag);
    return n.whitelist ? n.title : n.country;
  }

  /// every card of the network: its key and the fastest server that answers under it
  Map<String, String> _bestOf(EngineState s) {
    // on mobile data the whitelist servers only (the ordinary ones are its spares, not its deck), when it has some
    var pool = s.shown;
    if (s.network == 'mobile') {
      final whitelist = [
        for (final e in pool)
          if (Networks.isMobileOnly(e.tag)) e,
      ];
      if (whitelist.isNotEmpty) pool = whitelist;
    }
    final sorted = [...pool]
      ..removeWhere(
        (e) => e.delay == null || e.delay! <= 0 || e.delay! >= 65000,
      )
      ..sort((a, b) => a.delay!.compareTo(b.delay!));
    final best = <String, String>{};
    for (final e in sorted) {
      best.putIfAbsent(_cardKey(e.tag), () => e.tag);
    }
    return best;
  }

  /// The deck is a ring of cards in a fixed order (the fastest first when it is made): the swipe down takes the next, the
  /// swipe up the one before. A card that is gone drops out, a new one comes in at the end, and the order does not
  /// change as the pings move. (Before, the swipe up took the slowest of the cards behind: the same three cards went
  /// round and the ones peeping at the top were never reached.)
  List<String> _ringKeys = const [];

  List<String> _ring(EngineState s, String? front, Map<String, String> best) {
    final frontKey = front == null ? null : _cardKey(front);
    // sorted by the ping of the fastest server of each card, as it is now: the cards behind come in the order of their
    // pings (the fastest first), and the swipe up goes back the same way, round to the slowest
    final delay = {for (final e in s.states) e.tag: e.delay ?? 1 << 30};
    final ring = [...best.keys]
      ..sort(
        (a, b) =>
            (delay[best[a]] ?? 1 << 30).compareTo(delay[best[b]] ?? 1 << 30),
      );
    if (frontKey != null && !ring.contains(frontKey)) ring.insert(0, frontKey);
    _ringKeys = ring;
    return ring;
  }

  /// the cards behind the front one, in the order of the ring after it (up to four)
  List<String> _behind(EngineState s, String? front) {
    final best = _bestOf(s);
    final ring = _ring(s, front, best);
    final frontKey = front == null ? null : _cardKey(front);
    // (nor the country left last: it peeps from under the card already)
    final left = _history.isEmpty ? null : _cardKey(_history.last.$2);
    final at = frontKey == null ? -1 : ring.indexOf(frontKey);
    final out = <String>[];
    for (var i = 1; i < ring.length && out.length < 4; i++) {
      final k = ring[(at + i) % ring.length];
      if (k == frontKey || k == left) continue;
      final tag = best[k];
      if (tag != null && tag != front) out.add(tag);
    }
    return out;
  }

  /// the card before the front one in the ring (the swipe up with nothing swiped away to go back to)
  String? _before(EngineState s, String? front) {
    // (the ring as it was made when the front last changed: not sorted again at every poll under the finger)
    final best = _bestOf(s);
    final ring = _ringKeys;
    final frontKey = front == null ? null : _cardKey(front);
    if (frontKey == null || ring.length < 3 || !ring.contains(frontKey)) {
      return null;
    }
    final at = ring.indexOf(frontKey);
    for (var i = 1; i < ring.length; i++) {
      final tag = best[ring[(at - i + ring.length) % ring.length]];
      if (tag != null && tag != front) return tag;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = watchShown(ref, context);
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final (light, deep) = AtlasHome.shades(dark);
    final on = AtlasHome.onAccent();
    final paper = Palette.paper(dark);
    // (the card swiped to stays in front a few seconds whatever the core says meanwhile: its first answers after the
    // choice still named the old server now and then, and the old card flashed back in front)
    if (_taken != null) {
      final since = DateTime.now().difference(_takenAt!);
      if ((s.current == _taken && since > const Duration(seconds: 4)) ||
          since > const Duration(seconds: 8)) {
        _taken = null;
      }
    }
    final front = _taken ?? s.current;
    if (front != null) {
      _lastFront = front;
      ref.read(engineProvider.notifier).rememberFront(front);
    }
    if (_Deck.shown.value != front) {
      final f = front;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _Deck.shown.value = f,
      );
    }
    final ping = s.on ? s.ping : null;
    final shown = {for (final e in s.shown) e.tag};
    if (!s.on) {
      _order = const [];
      _orderFront = null;
    } else if (front != _orderFront ||
        _order.isEmpty ||
        _order.any((t) => !shown.contains(t))) {
      _order = _behind(s, front);
      _orderFront = front;
    }
    final behind = _order;
    final delays = {for (final e in s.states) e.tag: e.delay};
    final pc = defaultTargetPlatform == TargetPlatform.windows;
    if (!s.on) _sideSorted = false;
    if (widget.sides && (s.on || pc)) {
      final frontKey = front == null ? null : _cardKey(front);
      final best = _bestOf(s);
      // a computer has every country at the sides from the start, answered or not, connected or not: they came one or
      // two at a time as the pings did
      if (pc) {
        final all = s.states.isNotEmpty
            ? [for (final e in s.shown) e.tag]
            : [
                for (final x in s.servers)
                  if (!Networks.isMobileOnly('${x['tag']}')) '${x['tag']}',
              ];
        for (final t in all) {
          best.putIfAbsent(_cardKey(t), () => t);
        }
      }
      final others = [
        for (final e in best.entries)
          if (e.key != frontKey) e.value,
      ];
      // (put in the order of the pings once, when most have answered: not moved about while they come)
      final answered = others.where((t) => (delays[t] ?? 65000) < 65000).length;
      final settle =
          pc &&
          !_sideSorted &&
          others.isNotEmpty &&
          answered * 4 >= others.length * 3;
      if (settle) _sideSorted = true;
      if (settle ||
          front != _sideFront ||
          _side.length < math.min(10, others.length) ||
          _side.any((t) => s.on ? !shown.contains(t) : !others.contains(t))) {
        int ms(String t) => delays[t] ?? 1 << 30;
        others.sort((a, b) => ms(a).compareTo(ms(b)));
        _side = others.length > 10 ? others.sublist(0, 10) : others;
        _sideFront = front;
      }
    }
    final auto = (s.selected?.startsWith('auto') ?? false) && _taken == null;
    // one pulse when Auto moves to another server while the page is in sight (a change that came while it was hidden or
    // the app away is not told: the page was not built meanwhile)
    final seen = DateTime.now();
    if (auto &&
        s.on &&
        !_pulsing &&
        !reduceMotionNow &&
        _autoFront != null &&
        s.current != null &&
        s.current != _autoFront &&
        seen.difference(_autoSeenAt) < const Duration(seconds: 8)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_pulsing) unawaited(_pulse.forward(from: 0));
      });
    }
    _autoFront = auto && s.on ? s.current : null;
    _autoSeenAt = seen;
    // the pulse goes on until the choice is Auto's again (it ends with the wave it is in), but not for more than eight seconds
    if (_pulsing &&
        (auto || DateTime.now().difference(_pulseFrom).inSeconds >= 8)) {
      _pulsing = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_pulsing) unawaited(_pulse.forward());
      });
    }

    Widget fact(
      String label,
      String value, {
      VoidCallback? onTap,
      Widget? shown,
      String? note,
    }) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: mono(
              context,
              11.5,
              colour: on.withValues(alpha: .8),
              spacing: 0,
            ),
          ),
          const SizedBox(height: 2),
          shown ??
              Text(
                value,
                style: mono(
                  context,
                  19,
                  weight: FontWeight.w800,
                  colour: on,
                  spacing: 0,
                ),
              ),
          if (note != null)
            Text(
              note,
              style: mono(
                context,
                11.5,
                colour: on.withValues(alpha: .75),
                spacing: 0,
              ),
            ),
        ],
      ),
    );

    // a card of the deck: the one in use [live] (its ping, address, flows and history), or the one coming in from
    // behind (its own ping only, the rest waits for the choice)
    Widget cardFor(String? tag, {required bool live}) {
      final n = tag == null ? null : ServerName.of(tag);
      final fresh =
          _swipedAt != null &&
          DateTime.now().difference(_swipedAt!) < const Duration(seconds: 6);
      final pingV = live && !fresh ? ping : (delays[tag] ?? ping);
      final wl = tag != null && Networks.isMobileOnly(tag);
      // the tab under the capsule names the network: on a phone only
      final tab = !onComputer && (s.on || wl);
      final typeV = s.servers
          .where((x) => x['tag'] == tag)
          .map((x) => '${x['type']}'.toUpperCase())
          .firstOrNull;
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: squircleDeco(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [light, deep],
          ),
          radius: 26,
          shadows: Palette.neutralMono
              ? null
              : [
                  BoxShadow(
                    color: deep.withValues(alpha: .4),
                    blurRadius: 30,
                    offset: const Offset(0, 14),
                  ),
                ],
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    // (the name beside the capsule, its middle on the capsule's; the IP line under it at the height of
                    // the tab that hangs from the capsule)
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        // (the subscription's line stands above the name, which keeps its place at the capsule's middle: the
                        // column is lifted by the line's height less a little)
                        child: Transform.translate(
                          offset: const Offset(0, -7),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // (above the name: the subscription it comes from — when several are on — and the protocol, side by side)
                              SizedBox(
                                height: 14,
                                child: Builder(
                                  builder: (context) {
                                    final parts = [
                                      if (live &&
                                          s.on &&
                                          s.subs
                                                  .where((x) => x.enabled)
                                                  .length >
                                              1 &&
                                          (s.providers[tag] ?? '').isNotEmpty)
                                        shortSub(s.providers[tag]!),
                                      if (live && s.on) ?typeV,
                                    ];
                                    return parts.isEmpty
                                        ? const SizedBox.shrink()
                                        : Text(
                                            parts.join(' · '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: mono(
                                              context,
                                              11,
                                              weight: FontWeight.w800,
                                              colour: on.withValues(alpha: .95),
                                              spacing: 1,
                                            ),
                                          );
                                  },
                                ),
                              ),
                              // (the name a little higher than the capsule's middle, with the subscription it comes from under it
                              // when there are several on; with one the same room stays empty. A name too long for one line at
                              // a decent size is set in two lines, smaller, not squeezed into one)
                              LayoutBuilder(
                                builder: (context, room) {
                                  final text =
                                      n?.title ??
                                      (s.servers.isEmpty
                                          ? 'Нет подписки'
                                          : s.phase == Phase.connecting
                                          ? 'Подключаюсь…'
                                          : s.on
                                          ? 'Выберите сервер'
                                          : 'VPN выключен');
                                  TextStyle style(double size) => mono(
                                    context,
                                    size,
                                    weight: FontWeight.w800,
                                    colour: on,
                                    spacing: 0,
                                  );
                                  final one = TextPainter(
                                    text: TextSpan(
                                      text: text,
                                      style: style(36),
                                    ),
                                    maxLines: 1,
                                    textDirection: TextDirection.ltr,
                                  )..layout();
                                  // (one line when it would keep at least 80% of the size, else two lines)
                                  final two =
                                      room.maxWidth.isFinite &&
                                      one.width * .8 > room.maxWidth &&
                                      text.contains(' ');
                                  return SizedBox(
                                    height: two ? 48 : 42,
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: two
                                          ? Text(
                                              text,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: style(
                                                22,
                                              ).copyWith(height: 1.04),
                                            )
                                          : FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                text,
                                                maxLines: 1,
                                                style: style(36),
                                              ),
                                            ),
                                    ),
                                  );
                                },
                              ),
                              Text(
                                !live
                                    ? shortSub(s.providers[tag] ?? '')
                                    : s.phase == Phase.connecting
                                    ? 'Подключаюсь…'
                                    : s.on
                                    ? [
                                        // the address the traffic leaves from (the time and the bytes are in the widgets below)
                                        s.exitIp.isEmpty
                                            ? (s.rules.ipCheck &&
                                                      !s.rules.superLight
                                                  ? 'IP · определяю…'
                                                  : 'IP · проверка выключена')
                                            : 'IP ${s.exitIp.split(' · ').last}',
                                      ].join(' · ')
                                    : 'Выключено',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mono(
                                  context,
                                  12,
                                  colour: on.withValues(alpha: .82),
                                  spacing: 0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // (a gap: a long name is made smaller, it does not run up to the capsule)
                      const SizedBox(width: 14),
                      // the best server and the VPN, in one glass capsule (large enough for a thumb)
                      // the capsule; under its middle hangs the way out: the network, or the whitelist's bypass
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // the capsule and the tab under it as one shape: one fill, one rim round both (the tab's
                          // corners stood out under the capsule's round bottom, apart from it)
                          if (tab)
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _CapsuleWithTab(colour: on, flat: Palette.neutralMono),
                              ),
                            ),
                          // (a computer has one network: no tab to name it, and the room goes to a larger switch)
                          _Enlarged(
                            by: onComputer ? 1.35 : 1,
                            size: _CapsuleState.size,
                            child: _Capsule(
                              bare: tab,
                              colour: on,
                              deep: deep,
                              on: s.on || s.phase == Phase.connecting,
                              connecting: s.phase == Phase.connecting,
                              onBest: s.on
                                  ? () => unawaited(engine.chooseBest())
                                  : null,
                              onBestLongPress: s.on
                                  ? () => unawaited(
                                      engine.probeSleepingAndFailed(),
                                    )
                                  : null,
                              onPower: () => unawaited(engine.toggle()),
                            ),
                          ),
                          if (tab)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: -21,
                              child: Center(
                                child: Container(
                                  // (one width whatever it says: Wi-Fi, LTE, обход БС)
                                  width: 84,
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    2,
                                    4,
                                    4,
                                  ),
                                  child: Text(
                                    wl ? 'обход БС' : networkName(s.network),
                                    style: mono(
                                      context,
                                      11,
                                      weight: FontWeight.w800,
                                      colour: on,
                                      spacing: 0,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  // the speed and the choice at the left, the ping large at the right (its figure in the middle of the
                  // speed's height: "мс" hangs under it and is not counted); the two in the middle of the room between
                  // the tab under the capsule (it hangs 21 below the head) and the ping's pixels, whatever the speed
                  // shows (a "замерить" or its two figures)
                  Expanded(
                    child: Padding(
                      // (the tab under the capsule hangs a little below the head now that the IP line is beside it)
                      padding: const EdgeInsets.only(top: 4),
                      child: LayoutBuilder(
                        builder: (context, room) => Align(
                          // (at the left, not in the middle: when the room is a little short, as under a name in two lines, the
                          // block is made smaller toward the left edge and keeps its line with the name)
                          alignment: Alignment.centerLeft,
                          // (with the servers at the sides the card is short: shrunk as a whole, the ping's figure left
                          // its right edge; there each half fits itself)
                          child: _Fit(
                            on: !widget.sides,
                            child: SizedBox(
                              width: room.maxWidth,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  ConstrainedBox(
                                    // (its own width, at most a little under half: the ping keeps the rest)
                                    constraints: BoxConstraints(
                                      maxWidth:
                                          defaultTargetPlatform ==
                                              TargetPlatform.windows
                                          ? 300
                                          : 120,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.bottomLeft,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          // the speed: through the VPN and past it, each its own small label over its figure
                                          ValueListenableBuilder(
                                            valueListenable: Engine.speed,
                                            builder: (context, v, _) {
                                              String mbit(double? x) =>
                                                  x == null
                                                  ? '—'
                                                  : '${x.toStringAsFixed(x < 10 ? 1 : 0)} Мбит/с';
                                              final small = mono(
                                                context,
                                                11.5,
                                                colour: on.withValues(
                                                  alpha: .75,
                                                ),
                                                spacing: 0,
                                              );
                                              final figure = mono(
                                                context,
                                                defaultTargetPlatform ==
                                                        TargetPlatform.windows
                                                    ? 20
                                                    : 17,
                                                weight: FontWeight.w800,
                                                colour: on,
                                                spacing: 0,
                                              );
                                              return GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: s.on && !v.running
                                                    ? () => unawaited(
                                                        engine.measureSpeed(
                                                          manual: true,
                                                        ),
                                                      )
                                                    : null,
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      'Скорость',
                                                      style: mono(
                                                        context,
                                                        12.5,
                                                        weight: FontWeight.w700,
                                                        colour: on.withValues(
                                                          alpha: .9,
                                                        ),
                                                        spacing: 0,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    // (while it runs, the same places, the figures as running pixels)
                                                    if (!v.running &&
                                                        v.down == null &&
                                                        v.direct == null)
                                                      Text(
                                                        'замерить',
                                                        style: figure,
                                                      )
                                                    else if (defaultTargetPlatform ==
                                                        TargetPlatform.windows)
                                                      // (a computer's card is wide: the two speeds beside each other, and the
                                                      // block is not made smaller to fit the card's height)
                                                      Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          for (final (name, x)
                                                              in [
                                                                (
                                                                  'через VPN',
                                                                  v.down,
                                                                ),
                                                                (
                                                                  'напрямую',
                                                                  v.direct,
                                                                ),
                                                              ])
                                                            Padding(
                                                              padding:
                                                                  const EdgeInsets.only(
                                                                    right: 22,
                                                                  ),
                                                              child: Column(
                                                                crossAxisAlignment:
                                                                    CrossAxisAlignment
                                                                        .start,
                                                                mainAxisSize:
                                                                    MainAxisSize
                                                                        .min,
                                                                children: [
                                                                  Text(
                                                                    name,
                                                                    style:
                                                                        small,
                                                                  ),
                                                                  if (v.running)
                                                                    SizedBox(
                                                                      width: 90,
                                                                      height:
                                                                          24,
                                                                      child: _Measuring(
                                                                        colour:
                                                                            on,
                                                                      ),
                                                                    )
                                                                  else
                                                                    Text(
                                                                      mbit(x),
                                                                      style:
                                                                          figure,
                                                                    ),
                                                                ],
                                                              ),
                                                            ),
                                                        ],
                                                      )
                                                    else ...[
                                                      Text(
                                                        'через VPN',
                                                        style: small,
                                                      ),
                                                      if (v.running)
                                                        SizedBox(
                                                          height: 22,
                                                          child: _Measuring(
                                                            colour: on,
                                                          ),
                                                        )
                                                      else
                                                        Text(
                                                          mbit(v.down),
                                                          style: figure,
                                                        ),
                                                      const SizedBox(height: 3),
                                                      Text(
                                                        'напрямую',
                                                        style: small,
                                                      ),
                                                      if (v.running)
                                                        SizedBox(
                                                          height: 22,
                                                          child: _Measuring(
                                                            colour: on,
                                                          ),
                                                        )
                                                      else
                                                        Text(
                                                          mbit(v.direct),
                                                          style: figure,
                                                        ),
                                                    ],
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                          // how the server is chosen: Auto, or by hand (a tap gives it back to Auto)
                                          if (s.on) ...[
                                            const SizedBox(height: 8),
                                            fact(
                                              'Сервер',
                                              auto
                                                  ? 'Авто'
                                                  // (taken by the app for a while in Auto's place)
                                                  : Engine.tempPick.value !=
                                                            null &&
                                                        Engine.tempPick.value ==
                                                            s.selected
                                                  ? 'Авто · замена ↺'
                                                  // (chosen by the bolt: the fastest, not by hand)
                                                  : Engine.bolted.value !=
                                                            null &&
                                                        Engine.bolted.value ==
                                                            s.selected
                                                  ? 'Быстрый ↺'
                                                  : 'Вручную ↺',
                                              onTap: auto
                                                  ? null
                                                  : () {
                                                      _history.clear();
                                                      if (!reduceMotionNow) {
                                                        unawaited(
                                                          HapticFeedback.selectionClick(),
                                                        );
                                                        _pulsing = true;
                                                        _pulseFrom =
                                                            DateTime.now();
                                                        _pulse.repeat();
                                                      }
                                                      unawaited(
                                                        engine.choose(
                                                          ConfigBuilder.autoFor(
                                                            s.network,
                                                          ),
                                                        ),
                                                      );
                                                      toast(
                                                        'Снова автовыбор сервера',
                                                      );
                                                    },
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        if (s.on && s.offline)
                                          NoNetwork(size: 20, colour: on)
                                        else
                                          // (the rolling digits kept to their own height: they rolled over the tab above)
                                          ClipRect(
                                            clipper: _TopClip(),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerRight,
                                              // ("мс" under the figure, at its right: the figure has the whole width)
                                              child: Stack(
                                                clipBehavior: Clip.none,
                                                alignment:
                                                    Alignment.centerRight,
                                                children: [
                                                  RollingFigure(
                                                    pingV == null
                                                        ? '—'
                                                        : '$pingV',
                                                    size: 92,
                                                    // (red when the line is slow: a clear red, the rose of before read as coral)
                                                    colour:
                                                        live &&
                                                            s.on &&
                                                            (pingV == null &&
                                                                    s
                                                                        .pings
                                                                        .isNotEmpty ||
                                                                (pingV ?? 0) >=
                                                                    s.slowAt)
                                                        ? const Color(
                                                            0xFFFF3B30,
                                                          )
                                                        : on,
                                                  ),
                                                  Positioned(
                                                    right: 0,
                                                    bottom: -18,
                                                    child: Text(
                                                      'мс',
                                                      style: AtlasHome.big(
                                                        17,
                                                        on.withValues(
                                                          alpha: .8,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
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
                  ),
                  // the ping's history as pixels, low in the card, just over the flows (a height of its own: given what
                  // was left, the speed's two figures squeezed it flat)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 8, 10),
                    child: SizedBox(
                      height: 26,
                      child: Center(
                        child: _PingPixels(
                          pings: live && s.on ? s.pings : const [],
                          colour: on,
                          slowAt: s.slowAt,
                        ),
                      ),
                    ),
                  ),
                  // the flows now and the connections, in a glass strip
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    margin: const EdgeInsets.only(right: 8),
                    decoration: squircleDeco(
                      color: on.withValues(alpha: .12),
                      radius: 16,
                      side: BorderSide(color: on.withValues(alpha: .16)),
                    ),
                    child: Row(
                      children: [
                        for (final (i, (icon, label, value)) in [
                          (
                            Icons.south_rounded,
                            'Загрузка',
                            live && s.on
                                ? bytesText(s.down, perSecond: true)
                                : '—',
                          ),
                          (
                            Icons.north_rounded,
                            'Отдача',
                            live && s.on
                                ? bytesText(s.up, perSecond: true)
                                : '—',
                          ),
                          (
                            Icons.swap_vert_rounded,
                            'Соединения',
                            live && s.on
                                ? '${s.vpnConnections} / ${s.open}'
                                : '—',
                          ),
                        ].indexed) ...[
                          if (i > 0)
                            Container(
                              width: 1,
                              height: 28,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              color: on.withValues(alpha: .18),
                            ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      icon,
                                      size: 13,
                                      color: on.withValues(alpha: .75),
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: mono(
                                          context,
                                          11,
                                          colour: on.withValues(alpha: .75),
                                          spacing: 0,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.center,
                                  child: Text(
                                    value,
                                    maxLines: 1,
                                    style: mono(
                                      context,
                                      15,
                                      weight: FontWeight.w800,
                                      colour: on,
                                      spacing: 0,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // --- the motion, as the ping's digits roll: the deck is a window, the cards a strip in it. Down: the front card goes
    // down out of the window and the next country's card comes in from above right behind it; up: the other way, the
    // one left last comes back from below. The finger moves the strip; let go far enough, it rolls on to the new card
    // (slowing to rest), else back with a little spring. At rest the next country peeps above, the one left below.
    final going = _go.isAnimating;
    final next = behind.isEmpty ? null : behind.first;
    // up: the one left last; with none, the deck is a ring and the last of the countries behind comes (so the swipe up
    // always has a card to bring, as the swipe down)
    final left = _history.isNotEmpty ? _history.last.$2 : _before(s, front);
    final deck = Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.sides ? 0 : 22),
      child: LayoutBuilder(
        builder: (context, box) {
          // the wallet: the next country peeps from behind the front card at the top (its head and name); the one left
          // last as a strip from under its foot ("↑ Швеция · вернуть"). Down: the front card slides down out, the next
          // comes forward from behind, and the strip of the one just left slides up from under. Up: the one left rises
          // from below over the front card, which tucks away behind at the top.
          // the front card as tall as what it holds (no empty room between its lines); the rest of the deck goes to
          // the edges peeping above and below it
          // (only the next countries peep, above: two thin edges, each [edge] tall; below the card a little room)
          const tabH = 14.0;
          final edge = widget.sides ? 0.0 : 18.0;
          final peep = edge * 2;
          _full = math.max(150, box.maxHeight - peep - tabH);
          final stripH = tabH + 24;
          // (the way the front card goes, the same both ways: out of the window whole, up or down)
          final span = _full + peep + 8;
          final y = going
              ? _goDrag +
                    (_goDir * span - _goDrag) *
                        Curves.easeOutCubic.transform(_go.value)
              : _drag;
          // how far the swipe is (0..1) and which way: down, the next country comes; up, the one left last
          final p = (y.abs() / span).clamp(0.0, 1.0);
          final down = y >= 0;
          final second = behind.length > 1 ? behind[1] : null;
          final third = behind.length > 2 ? behind[2] : null;

          // a whole card; [label] its name and ping on its head (when it peeps from behind at the top)
          Widget card(
            String tag, {
            required double top,
            required double inset,
            required bool live,
            double label = 0,
            double depth = 1,
            double foot = 0,
            double fade = 1,
            String name = 'card',
          }) => Positioned(
            key: ValueKey('$name $tag'),
            left: inset,
            right: inset,
            top: top,
            height: _full,
            child: Opacity(
              opacity: fade,
              child: IgnorePointer(
                // (the front card takes its own taps: the capsule, the speed, the choice)
                ignoring: !live,
                child: Stack(
                  children: [
                    Positioned.fill(child: cardFor(tag, live: live)),
                    // the head of the one left last, coming up from under the front card: as the strip
                    if (foot > 0)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: stripH,
                        child: Opacity(
                          opacity: foot,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
                            alignment: Alignment.topLeft,
                            decoration: squircleDeco(
                              color: Color.lerp(light, paper, .3),
                              radius: 20,
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.north_rounded, size: 15, color: on),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _edgeName(tag),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: mono(
                                      context,
                                      13.5,
                                      weight: FontWeight.w700,
                                      colour: on,
                                      spacing: 0,
                                    ),
                                  ),
                                ),
                                Text(
                                  delays[tag] == null
                                      ? ''
                                      : '${delays[tag]} мс',
                                  style: mono(
                                    context,
                                    13,
                                    colour: on.withValues(alpha: .8),
                                    spacing: 0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (label > 0)
                      Positioned.fill(
                        child: Container(
                          alignment: Alignment.topLeft,
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                          decoration: BoxDecoration(
                            color: Color.lerp(
                              light,
                              paper,
                              (.16 + .2 * (depth - 1)).clamp(0.0, .6),
                            )!.withValues(alpha: label),
                            borderRadius: BorderRadius.circular(22),
                            // (a light edge at the top: the cards behind are told apart)
                            border: Border(
                              top: BorderSide(
                                color: on.withValues(alpha: .28 * label),
                                width: 1.2,
                              ),
                            ),
                          ),
                          child: Opacity(
                            opacity: label,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _edgeName(tag),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: mono(
                                      context,
                                      12,
                                      weight: FontWeight.w700,
                                      colour: on,
                                      spacing: 0,
                                    ),
                                  ),
                                ),
                                Text(
                                  delays[tag] == null
                                      ? ''
                                      : '${delays[tag]} мс',
                                  style: mono(
                                    context,
                                    12,
                                    weight: FontWeight.w800,
                                    colour: on,
                                    spacing: 0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );

          // one motion both ways: the front card leaves the way of the finger, the new one comes forward from the first
          // place behind into the front, and the deck behind moves one place (forward going down, back going up)
          // [k] a card's place: 0 the front, 1 the first edge behind, 2 the second, 3 out of sight above
          Widget at(String tag, double k) => card(
            tag,
            top: peep - edge * k,
            inset: 20 * k,
            depth: math.max(1, k),
            live: false,
            label: k.clamp(0.0, 1.0),
          );

          final shown =
              front ??
              _lastFront ??
              ref.read(engineProvider.notifier).rememberedFront;
          // down: the front card goes out at the foot and the deck moves one place forward; up: the very same played
          // back, the card comes in from the foot over the front one, which goes back into the first place behind
          final layers = <Widget>[
            // before the first connection no server is the one in use: the card is there all the same, it holds the
            // switch (there was no card and so no way to turn the VPN on)
            if (shown == null && s.servers.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                top: peep,
                height: _full,
                child: cardFor(null, live: true),
              ),
            if (down) ...[
              if (third != null && p > 0) at(third, 3 - p),
              if (second != null) at(second, 2 - p),
              if (next != null) at(next, 1 - p),
              if (shown != null)
                card(shown, top: peep + span * p, inset: 0, live: true),
            ] else ...[
              if (second != null) at(second, 2 + p),
              if (next != null) at(next, 1 + p),
              if (shown != null)
                card(
                  shown,
                  top: peep - edge * p,
                  inset: 20 * p,
                  depth: math.max(1, p),
                  live: p == 0,
                  label: p,
                ),
              if (left != null && p > 0)
                card(left, top: peep + span * (1 - p), inset: 0, live: false),
            ],
          ];
          // the next country, and back to the one before: by a swipe, or by the mouse's wheel
          void forward(String next) {
            final was = front;
            final chosen = s.selected ?? front;
            unawaited(HapticFeedback.mediumImpact());
            _run(1, () {
              if (was != null && chosen != null) {
                _history.add((chosen, was));
              }
              if (_history.length > 10) _history.removeAt(0);
              _take(next);
            });
          }

          void backward(String left) {
            final prev = _history.isEmpty ? null : _history.last;
            final ring = left;
            unawaited(HapticFeedback.mediumImpact());
            _run(-1, () {
              if (prev != null) {
                _history.removeLast();
                _take(prev.$1, show: prev.$2);
              } else {
                _take(ring);
              }
            });
          }

          final pressed = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(
              s.servers.isEmpty && s.subs.isEmpty
                  ? showAddSubscription(context, ref)
                  : showNetworkServers(context),
            ),
            onVerticalDragStart: (_) => _move.stop(),
            onVerticalDragUpdate: s.on && !going
                ? (d) => setState(() {
                    // (a way with nothing at its end is stiff)
                    final room = d.delta.dy > 0 ? next != null : left != null;
                    _drag = (_drag + d.delta.dy * (room ? 1 : .25)).clamp(
                      -span,
                      span,
                    );
                  })
                : null,
            onVerticalDragEnd: s.on && !going
                ? (d) {
                    final v = d.primaryVelocity ?? 0;
                    if ((_drag > span * .25 || (v > 700 && _drag > 20)) &&
                        next != null) {
                      forward(next);
                    } else if ((_drag < -span * .25 ||
                            (v < -700 && _drag < -20)) &&
                        left != null) {
                      backward(left);
                    } else {
                      _settle();
                    }
                  }
                : null,
            child: ClipRect(
              // the window: the cards leave and come through its top and foot (the sides stay open for the shadow)
              clipper: _Window(),
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, deck) {
                  // (a breath and a flash of light over the card: up and down once)
                  final k = math.sin(_pulse.value * math.pi);
                  if (k <= 0) return deck!;
                  return Transform.scale(
                    scale: 1 + .022 * k,
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        Colors.white.withValues(alpha: .16 * k),
                        BlendMode.srcATop,
                      ),
                      child: deck,
                    ),
                  );
                },
                child: Stack(
                  key: _deckKey,
                  clipBehavior: Clip.none,
                  children: layers,
                ),
              ),
            ),
          );
          if (defaultTargetPlatform != TargetPlatform.windows) return pressed;
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Listener(
              onPointerSignal: (event) {
                if (event is! PointerScrollEvent || !s.on || going) return;
                // (taken for the card: the page under it does not move too)
                GestureBinding.instance.pointerSignalResolver.register(event, (
                  _,
                ) {
                  if (_go.isAnimating) return;
                  if (event.scrollDelta.dy > 0 && next != null) {
                    forward(next);
                  } else if (event.scrollDelta.dy < 0 && left != null) {
                    backward(left);
                  }
                });
              },
              child: pressed,
            ),
          );
        },
      ),
    );
    if (!widget.sides) return deck;
    // a server at a side: a tap takes it, as a swipe does
    Widget side(String? tag) {
      if (tag == null) return const SizedBox.shrink();
      final n = ServerName.of(tag);
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: !s.on
                ? null
                : () {
                    final was = front;
                    final chosen = s.selected ?? front;
                    unawaited(HapticFeedback.mediumImpact());
                    setState(() {
                      if (was != null && chosen != null) {
                        _history.add((chosen, was));
                      }
                      if (_history.length > 10) _history.removeAt(0);
                      _take(tag);
                    });
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: squircleDeco(
                color: dark ? const Color(0xFF1B1E24) : Colors.white,
                radius: 16,
                shadows: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? .25 : .06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    flagMark(
                      n.flag,
                      width: defaultTargetPlatform == TargetPlatform.windows
                          ? 30
                          : 24,
                    ),
                    const SizedBox(width: 10),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _sideName(tag),
                          maxLines: 1,
                          style: mono(
                            context,
                            defaultTargetPlatform == TargetPlatform.windows
                                ? 17
                                : 13,
                            weight: FontWeight.w800,
                            spacing: 0,
                          ),
                        ),
                        Text(
                          delays[tag] == null ? '—' : '${delays[tag]} мс',
                          style: mono(
                            context,
                            defaultTargetPlatform == TargetPlatform.windows
                                ? 14
                                : 11.5,
                            colour: Palette.soft(dark),
                            spacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget column(int from, [int count = 5]) => SizedBox(
      width: defaultTargetPlatform == TargetPlatform.windows ? 176 : 156,
      // (level with the card: the room under it is left under them too)
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = from; i < from + count; i++) ...[
              if (i > from) const SizedBox(height: 8),
              Expanded(child: side(i < _side.length ? _side[i] : null)),
            ],
          ],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          column(0, widget.oneSide ? 6 : 5),
          const SizedBox(width: 10),
          Expanded(child: deck),
          if (!widget.oneSide) ...[const SizedBox(width: 10), column(5)],
        ],
      ),
    );
  }
}

/// The deck's window: cut at its top and foot (the cards roll through them), open at the sides.
class _Window extends CustomClipper<Rect> {
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-40, 0, size.width + 40, size.height);

  @override
  bool shouldReclip(_Window old) => false;
}

/// The modes at the top of Atlas, as the segments of one switch: sharing, Superlight, global; the one on in the accent.
class _AtlasModes extends ConsumerWidget {
  const _AtlasModes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final on = AtlasHome.onAccent();
    final (light, deep) = AtlasHome.shades(isDark(context));
    Future<void> again() async {
      // a changed mode is in the config: the core is made again when it runs
      if (ref.read(engineProvider).on) await engine.restart();
    }

    Widget mode(IconData icon, String label, bool active, VoidCallback onTap) =>
        Expanded(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: AnimatedContainer(
                duration: reduceMotionNow
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: squircleDeco(
                  gradient: active
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [light, deep],
                        )
                      : null,
                  radius: 14,
                  shadows: active
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .18),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 17, color: active ? on : Palette.red),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        maxLines: 1,
                        style: mono(
                          context,
                          13,
                          weight: FontWeight.w700,
                          colour: active ? on : Palette.ink(isDark(context)),
                          spacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

    // between two modes: a thin line with a little room at its sides
    Widget gap() => Container(
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
      color: Palette.ink(isDark(context)).withValues(alpha: .16),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (defaultTargetPlatform == TargetPlatform.windows)
          mode(Icons.sports_esports_rounded, 'Игры', r.games, () {
            toast(gamesSaid(r));
            engine.setRules(r.copyWith(games: !r.games));
            unawaited(again());
          })
        else
          mode(Icons.wifi_tethering_rounded, 'Раздача', r.sharing, () {
            if (r.sharing) {
              toast('Раздача выключена');
            } else {
              // the port stays on the screen long enough to be typed into the other device
              toast(
                'Раздача включена',
                seconds: 10,
                big: '${r.sharePort}',
                bigLabel: 'ПОРТ ПРОКСИ',
              );
            }
            engine.setRules(r.copyWith(sharing: !r.sharing));
            unawaited(again());
          }),
        gap(),
        mode(
          r.superLight ? Icons.eco_rounded : Icons.eco_outlined,
          'Суперлайт',
          r.superLight,
          () async {
            void change() =>
                engine.setRules(r.copyWith(superLight: !r.superLight));
            final motion = swapMotion;
            // the tunnel is made again the way the mode wants it (while the screen is away)
            if (motion != null) {
              await motion(change, work: again);
            } else {
              change();
              unawaited(again());
            }
          },
        ),
        gap(),
        mode(Icons.public_rounded, 'Глобально', r.global, () {
          toast(
            r.global
                ? 'Глобальный режим выключен'
                : 'Глобальный режим включён: всё через VPN',
          );
          engine.setRules(r.copyWith(global: !r.global));
          unawaited(again());
        }),
      ],
    );
  }
}

/// The ping's last forty answers as two rows of pixels, the newest at the end: white when fast, paler when slower than
/// the usual, red when slow, an empty frame for a lost one; the newest one lights up as it comes.
class _PingPixels extends StatelessWidget {
  const _PingPixels({
    required this.pings,
    required this.colour,
    required this.slowAt,
  });

  final List<int?> pings;
  final Color colour;
  final int slowAt;

  static const _count = 40;

  @override
  Widget build(BuildContext context) {
    final last = pings.length > _count
        ? pings.sublist(pings.length - _count)
        : pings;
    final answered = last.whereType<int>().toList();
    final usual = answered.isEmpty
        ? 0
        : answered.reduce((a, b) => a + b) / answered.length;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 4.0;
        final side = math.min(
          (box.maxWidth - gap * 19) / 20,
          (box.maxHeight - gap) / 2,
        );
        if (!side.isFinite || side < 3) return const SizedBox.shrink();
        Widget cell(int i) {
          // the cells are filled from the end: the newest the last of the second row
          final at = i - (_count - last.length);
          final v = at < 0 ? -1 : (last[at] ?? 0);
          final newest = at == last.length - 1 && last.isNotEmpty;
          final fill = v < 0
              ? colour.withValues(alpha: .1)
              : v == 0
              ? Colors.transparent
              : v >= slowAt
              ? const Color(0xFFFF3B30)
              : v > usual * 1.2
              ? colour.withValues(alpha: .6)
              : colour;
          final box = Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(side * .22),
              border: v == 0
                  ? Border.all(color: colour.withValues(alpha: .45), width: 1.5)
                  : null,
              boxShadow: newest && v > 0
                  ? [
                      BoxShadow(
                        color: colour.withValues(alpha: .7),
                        blurRadius: 10,
                      ),
                    ]
                  : null,
            ),
          );
          if (!newest || reduceMotionNow) return box;
          // (the newest one pops in: keyed by how many came, so each new answer runs it again)
          return TweenAnimationBuilder<double>(
            key: ValueKey(pings.length),
            tween: Tween(begin: .3, end: 1),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutBack,
            builder: (context, k, child) =>
                Transform.scale(scale: k, child: child),
            child: box,
          );
        }

        // (the newest mark popping in repaints the marks, not the card with its gradient and shadow)
        return RepaintBoundary(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var r = 0; r < 2; r++) ...[
                if (r > 0) const SizedBox(height: gap),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [for (var c = 0; c < 20; c++) cell(r * 20 + c)],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// While the speed is measured: a row of pixels lit in a running wave, as the ping's pixels light up.
class _Measuring extends StatefulWidget {
  const _Measuring({required this.colour});

  final Color colour;

  @override
  State<_Measuring> createState() => _MeasuringState();
}

class _MeasuringState extends State<_Measuring>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  // (a layer of its own: while it runs, only the five pixels are painted again, not the card round them)
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      height: 22,
      child: AnimatedBuilder(
        animation: _run,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 5; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Builder(
                builder: (context) {
                  // each pixel lights as the wave passes it, then fades
                  final phase = (_run.value * 1.4 - i / 5) % 1.0;
                  final lit = phase < .35 ? 1 - phase / .35 : 0.0;
                  return Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: widget.colour.withValues(alpha: .2 + .8 * lit),
                      borderRadius: BorderRadius.circular(3),
                      boxShadow: lit > .6
                          ? [
                              BoxShadow(
                                color: widget.colour.withValues(
                                  alpha: .6 * lit,
                                ),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// The best server and the VPN's switch in one glass capsule: a bolt at the left, a line, a round power button at the
/// right (white when the VPN is on, with the accent's mark; a ring runs round it while it connects).
class _Capsule extends StatefulWidget {
  const _Capsule({
    required this.colour,
    required this.deep,
    required this.on,
    required this.connecting,
    required this.onBest,
    this.onBestLongPress,
    required this.onPower,
    this.bare = false,
  });

  /// no plate of its own: the plate is drawn with the tab hanging from it, as one shape (see [_CapsuleWithTab])
  final bool bare;

  final Color colour;
  final Color deep;
  final bool on;
  final bool connecting;
  final VoidCallback? onBest;
  final VoidCallback? onBestLongPress;
  final VoidCallback onPower;

  @override
  State<_Capsule> createState() => _CapsuleState();
}

class _CapsuleState extends State<_Capsule>
    with SingleTickerProviderStateMixin {
  // (made at the start: made at its first use, a switch that never turned got it made while being thrown away)
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.connecting) _spin.repeat();
  }

  @override
  void didUpdateWidget(_Capsule old) {
    super.didUpdateWidget(old);
    if (widget.connecting && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!widget.connecting && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  static const _width = 111.0;
  static const size = Size(_width, 54);

  /// the switch over the grey of a screen that is off is drawn above it, tied to this place
  final _link = LayerLink();
  final _portal = OverlayPortalController();

  void _tap() {
    unawaited(HapticFeedback.lightImpact());
    widget.onPower();
  }

  /// The power button: a circle at the right of the bolt; while the VPN is off it takes the whole capsule, in the
  /// accent.
  Widget _face(bool big) {
    final c = widget.colour;
    return AnimatedContainer(
      duration: reduceMotionNow
          ? Duration.zero
          : const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(27),
        color: big
            ? Palette.red
            : widget.on
            ? c
            : c.withValues(alpha: .12),
        border: big
            ? Border.all(color: c.withValues(alpha: .85), width: 2)
            : widget.on
            ? null
            : Border.all(color: c.withValues(alpha: .5), width: 1.5),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.connecting)
            RotationTransition(
              turns: _spin,
              child: SizedBox(
                width: 40,
                height: 40,
                child: CircularProgressIndicator(
                  value: .3,
                  strokeWidth: 3,
                  strokeCap: StrokeCap.round,
                  color: widget.deep,
                ),
              ),
            ),
          Icon(
            Icons.power_settings_new_rounded,
            size: big ? 30 : 24,
            color: big
                ? Palette.onAccent
                : widget.on
                ? widget.deep
                : c,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colour;
    final off = !widget.on;
    // (only on the page in sight: it is drawn above everything of the page)
    final above =
        off &&
        TickerMode.of(context) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (above != _portal.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || above == _portal.isShowing) return;
        above ? _portal.show() : _portal.hide();
      });
    }
    final body = SizedBox(
      width: _width,
      height: 54,
      child: Stack(
        children: [
          if (!widget.bare)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(27),
                  border: Border.all(color: c.withValues(alpha: .28)),
                ),
              ),
            ),
          // the bolt: the fastest server now
          Positioned(
            left: 5,
            top: 4,
            width: 48,
            height: 46,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onBest,
              onLongPress: widget.onBestLongPress,
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 24,
                  child: BestBolt(
                    colour: c.withValues(alpha: widget.onBest == null ? .5 : 1),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 53,
            top: 14,
            width: 1,
            height: 26,
            child: ColoredBox(color: c.withValues(alpha: .35)),
          ),
          AnimatedPositioned(
            duration: reduceMotionNow
                ? Duration.zero
                : const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            left: off ? 0 : 60,
            top: off ? 0 : 4,
            width: off ? _width : 46,
            height: off ? 54 : 46,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _tap,
              child: _face(off),
            ),
          ),
        ],
      ),
    );
    return OverlayPortal(
      overlayLocation: OverlayChildLocation.rootOverlay,
      controller: _portal,
      overlayChildBuilder: (context) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          child: SizedBox(
            width: _width,
            height: 54,
            child: _Breathing(
              child: Material(
                type: MaterialType.transparency,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _tap,
                  child: _face(true),
                ),
              ),
            ),
          ),
        ),
      ),
      child: CompositedTransformTarget(link: _link, child: body),
    );
  }
}

/// A slow, slight pulse with a glow: the switch asking to be pressed while the VPN is off. It comes in as the screen
/// turns grey.
class _Breathing extends StatefulWidget {
  const _Breathing({required this.child});

  final Widget child;

  @override
  State<_Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<_Breathing> with TickerProviderStateMixin {
  late final _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final _come = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void initState() {
    super.initState();
    if (reduceMotionNow) {
      _come.value = 1;
    } else {
      _come.forward();
      _beat.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    _come.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _come,
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: _beat,
        child: widget.child,
        builder: (context, child) {
          final v = Curves.easeInOut.transform(_beat.value);
          return Transform.scale(
            scale: 1 + .05 * v,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(27),
                boxShadow: [
                  BoxShadow(
                    color: Palette.red.withValues(alpha: .2 + .4 * v),
                    blurRadius: 8 + 14 * v,
                    spreadRadius: 4 * v,
                  ),
                ],
              ),
              child: child,
            ),
          );
        },
      ),
    ),
  );
}

/// Cuts only at the top (the rolling digits stay under what is above them); open below for "мс" and at the sides.
class _TopClip extends CustomClipper<Rect> {
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-40, 0, size.width + 40, size.height + 60);

  @override
  bool shouldReclip(_TopClip old) => false;
}

/// The name on a card's head peeping behind the front one: the country, or a whitelist server's own name ("Обход 2": they
/// share one country).
/// the name of a server beside the card: on a computer the long countries are cut short, so that all are one size
String _sideName(String tag) {
  final name = _edgeName(tag);
  return defaultTargetPlatform == TargetPlatform.windows && name.length > 11
      ? '${name.substring(0, 8).trimRight()}.'
      : name;
}

String _edgeName(String tag) {
  final n = ServerName.of(tag);
  return n.whitelist ? n.title : n.country;
}

/// [child], [size] large, drawn and touched [by] times larger.
class _Enlarged extends StatelessWidget {
  const _Enlarged({required this.by, required this.size, required this.child});

  final double by;
  final Size size;
  final Widget child;

  @override
  Widget build(BuildContext context) => by == 1
      ? child
      : SizedBox.fromSize(
          size: size * by,
          child: FittedBox(child: child),
        );
}

/// The capsule's plate with the tab hanging from the middle of its bottom, drawn as one shape: the capsule's round plate
/// and the tab (as wide as it, [tabWidth], down to [tabDepth] under the plate, its lower corners round) joined, filled and
/// rimmed once.
class _CapsuleWithTab extends CustomPainter {
  const _CapsuleWithTab({required this.colour, required this.flat});

  final bool flat;

  final Color colour;
  static const tabWidth = 84.0;
  static const tabDepth = 21.0;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2;
    final plate = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(r)),
      );
    final left = (size.width - tabWidth) / 2;
    final tab = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(left, r, tabWidth, r + tabDepth),
          bottomLeft: const Radius.circular(10),
          bottomRight: const Radius.circular(10),
        ),
      );
    final shape = Path.combine(PathOperation.union, plate, tab);
    final rim = Paint()
      ..color = colour.withValues(alpha: flat ? .16 : .28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawPath(shape, Paint()..color = colour.withValues(alpha: flat ? .055 : .15));
    canvas.drawPath(shape, rim);
    // the capsule's own bottom edge over the tab too: the line under the buttons stays, the tab hangs below it
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(left, r, tabWidth, r + 1));
    canvas.drawPath(plate, rim);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CapsuleWithTab old) => old.colour != colour || old.flat != flat;
}

/// The app's mark on the map: a tap opens About (a place to tap wider than the mark itself).
class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'О программе',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openAbout(context),
      child: const Padding(
        padding: EdgeInsets.fromLTRB(28, 12, 28, 12),
        child: Opacity(opacity: .85, child: AppWordmark(height: 20)),
      ),
    ),
  );
}

/// [child] shrunk as a whole to the room there is (toward the left), when [on].
class _Fit extends StatelessWidget {
  const _Fit({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) => on
      ? FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: child,
        )
      : child;
}

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming, TimingsCallback;

import 'package:avet/config/config_builder.dart';
import 'package:avet/countries.dart';
import 'package:avet/data/server_name.dart';
import 'package:avet/state/diag.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/asks.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/link_field.dart';
import 'package:avet/ui/settings.dart';
import 'package:avet/ui/settings/updates.dart';
import 'package:avet/ui/wordmark.dart';
import 'package:avet/update/update.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The columns the card and the list share: the sign (shield, flag, star) in the middle of the first, the words next to
/// it, the figures against the right edge of the last.
const _side = 18.0, _sign = 40.0, _gap = 12.0, _figure = 72.0;

/// The room between the button and the blocks under it, one and the same (less on a low screen).
const _between = 22.0;

/// What of the engine this screen shows. It reports many things every few seconds (the connections, the traffic, the
/// histories), and the screen made anew at each of them made the list stumble as it turned.
Object _seen(EngineState s) => (
  s.ready,
  s.phase,
  s.selected,
  s.autoNow,
  s.heldPing,
  s.network,
  s.offline,
  Engine.tempPick.value,
  s.error,
  s.servers.isEmpty,
  s.states.isEmpty,
  s.subs.isEmpty,
  s.updating.isEmpty,
  Object.hashAll([for (final e in s.shown) Object.hash(e.tag, e.delay)]),
  // (on mobile data the ordinary ones are listed too, under those of the network)
  s.network == 'mobile'
      ? Object.hashAll([for (final e in s.states) Object.hash(e.tag, e.delay)])
      : 0,
);

/// The main screen: the button, what it says, the countries; the link when there is no subscription.
class Home extends ConsumerStatefulWidget {
  const Home({super.key, this.look = newBuild});

  /// the newer build, when a look for one is due and there is one
  final Future<UpdateInfo?> Function() look;

  @override
  ConsumerState<Home> createState() => _HomeState();
}

class _HomeState extends ConsumerState<Home> with WidgetsBindingObserver {
  final _link = TextEditingController();

  /// the looks and questions of the start wait a little: the tunnel comes up, the screen is seen first
  Timer? _batteryLater;
  Timer? _lookLater;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lookSoon();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(engineProvider).on) _batterySoon();
    });
  }

  void _lookSoon() {
    _lookLater?.cancel();
    _lookLater = Timer(const Duration(seconds: 10), () => unawaited(_newer()));
  }

  void _batterySoon() {
    _batteryLater?.cancel();
    _batteryLater = Timer(
      const Duration(seconds: 3),
      () => unawaited(_battery()),
    );
  }

  /// The first time the VPN is on: asks, once, to let the app work with no battery limits (a phone that ends it in the
  /// background takes the VPN with it).
  Future<void> _battery() async {
    final engine = ref.read(engineProvider.notifier);
    if (_asking || engine.batteryAsked) return;
    final free = await engine.batteryFree();
    if (!mounted || !_here) return;
    if (free) {
      engine.markBatteryAsked();
      return;
    }
    _asking = true;
    final yes = await askAboutBattery(context);
    _asking = false;
    if (!mounted) return;
    engine.markBatteryAsked();
    if (yes) unawaited(engine.askBattery());
  }

  /// A newer build is told of once a look finds it; the looks are two days apart.
  Future<void> _newer() async {
    final info = await widget.look();
    if (info == null || !mounted || _asking || !_here) return;
    _asking = true;
    final yes = await askAboutUpdate(context, info);
    _asking = false;
    if (yes && mounted) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const UpdatesPage()));
    }
  }

  /// whether this screen is the one in sight (nothing is asked over the settings)
  bool get _here => ModalRoute.of(context)?.isCurrent ?? true;

  @override
  void dispose() {
    _batteryLater?.cancel();
    _lookLater?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _link.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    final engine = ref.read(engineProvider.notifier);
    diag('lifecycle: ${state.name}');
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      engine.setForeground(false);
    }
    if (state == AppLifecycleState.resumed) {
      engine.setForeground(true);
      unawaited(engine.checkConnect());
      unawaited(engine.opened());
      _lookSoon();
    }
  }

  void _add() {
    final url = _link.text.trim();
    if (url.isEmpty) return;
    FocusScope.of(context).unfocus();
    unawaited(ref.read(engineProvider.notifier).updateSubscription(url));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(engineProvider.select((e) => e.phase), (before, now) {
      if (now == Phase.on && before != Phase.on) _batterySoon();
    });
    ref.watch(engineProvider.select(_seen));
    final s = ref.read(engineProvider);
    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
          child: !s.ready
              ? const SizedBox()
              // (a wide screen, an unfolded phone: a column of a phone's width in its middle)
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: LayoutBuilder(builder: _page),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  /// The page measured by the screen it is on: the button, the gaps and the lines of the list grow and shrink with its
  /// height, and the list takes what is left. A screen too low for that (a small phone on its side) scrolls as a whole.
  Widget _page(BuildContext context, BoxConstraints box) {
    final s = ref.read(engineProvider);
    final k = (box.maxHeight / 860).clamp(.7, 1.0);
    final row = (62 * k).clamp(48.0, 62.0);
    // the button gives way on a low screen, so that Auto and five countries stay in sight under it: what is left after
    // the header, the gaps, the card, the two buttons and six lines (never smaller than a good thumb's target)
    final others = 48 + 30 * k + 3 * _between * k + 76 + 56 + 6 * (row + 1);
    final power = math.min(204 * k, math.max(120.0, box.maxHeight - others));
    final upper = <Widget>[
      _top(s),
      if (s.servers.isEmpty)
        ..._welcome()
      else ...[
        SizedBox(height: 30 * k),
        _Power(s.phase, power),
        SizedBox(height: _between * k),
        _Now(s),
        SizedBox(height: _between * k),
        _Actions(s),
      ],
      if (s.error != null) ...[
        const SizedBox(height: 12),
        Text(
          s.error!,
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
      SizedBox(height: _between * k),
    ];
    final list = s.on && s.states.isNotEmpty ? _Countries(s, row) : null;
    if (s.servers.isEmpty || box.maxHeight < 600) {
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...upper,
            if (list != null)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: row * 4.5),
                child: list,
              ),
          ],
        ),
      );
    }
    // a wide screen (an unfolded phone, a tablet): the button and the countries stand in the middle under the name; on a
    // phone they hang from the top, so that the button does not move when the countries come
    if (MediaQuery.sizeOf(context).width >= 600) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          upper.first,
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // (the gap above the button is the middle's own here, and the last one only between it and the list)
                ...upper.sublist(2, list == null ? upper.length - 1 : null),
                if (list != null) Flexible(child: list),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...upper,
        Expanded(
          child: Align(alignment: Alignment.topCenter, child: list),
        ),
      ],
    );
  }

  Widget _top(EngineState s) => Row(
    children: [
      const Expanded(
        child: Align(alignment: Alignment.centerLeft, child: Wordmark()),
      ),
      IconButton(
        tooltip: 'Настройки',
        onPressed: () => unawaited(_settings()),
        iconSize: 30,
        // (the wheel itself against the edge of the blocks, not the room kept around it for the finger)
        padding: EdgeInsets.zero,
        alignment: Alignment.centerRight,
        icon: const Icon(Icons.settings_rounded),
      ),
    ],
  );

  /// To the settings and back: what the tunnel is made from, changed there, takes effect at once.
  Future<void> _settings() async {
    final engine = ref.read(engineProvider.notifier);
    final before = tunnelMark(ref.read(engineProvider));
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const Settings()));
    if (!mounted) return;
    final s = ref.read(engineProvider);
    if (s.on && tunnelMark(s) != before) await engine.restart();
  }

  List<Widget> _welcome() => [
    const SizedBox(height: 24),
    Text(
      'Вставьте ссылку подписки',
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleMedium,
    ),
    const SizedBox(height: 14),
    LinkField(_link),
    const SizedBox(height: 12),
    FilledButton(onPressed: _add, child: const Text('Добавить')),
  ];
}

/// The card under the button: the server in use with its flag and its ping, or what is going on.
class _Now extends StatelessWidget {
  const _Now(this.s);

  final EngineState s;

  @override
  Widget build(BuildContext context) {
    final current = s.on && !s.offline ? s.current : null;
    final name = current == null ? null : ServerName.of(current);
    final network = s.network == 'mobile' ? 'LTE' : 'Wi-Fi';
    final dark = Theme.of(context).brightness == Brightness.dark;
    final title = switch (s.phase) {
      Phase.connecting => 'Подключаюсь…',
      Phase.off => 'Выключено',
      Phase.on => s.offline ? 'Нет сети' : name?.label ?? 'Включено',
    };
    final under = switch (s.phase) {
      Phase.connecting => 'Это несколько секунд',
      Phase.off => 'Нажмите кнопку, чтобы включить',
      Phase.on =>
        s.offline
            ? 'Подключится, когда сеть вернётся'
            : name == null
            ? network
            : 'Включено · $network',
    };
    final ping = current == null ? null : s.heldPing;
    // green while it is good, as the network's own limit says
    final colour = ping != null && ping < s.slowAt
        ? (dark ? const Color(0xFF58D68D) : const Color(0xFF127A43))
        : (dark ? const Color(0xFFFFB454) : const Color(0xFF9A5B00));
    return GlassCard(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _side, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: _sign,
                child: name?.flag == null
                    ? Icon(
                        s.on ? Icons.shield_rounded : Icons.shield_outlined,
                        size: 32,
                        color: s.on ? accent : soft(context),
                      )
                    : Text(
                        name!.flag!,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.visible,
                        style: const TextStyle(fontSize: 30),
                      ),
              ),
              const SizedBox(width: _gap),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      under,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: soft(context), fontSize: 14),
                    ),
                  ],
                ),
              ),
              if (ping != null) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: _figure,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '$ping',
                          style: TextStyle(
                            color: colour,
                            fontSize: 28,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'мс',
                          style: TextStyle(color: soft(context), fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The ping of the countries asked for again, and the subscription loaded again.
class _Actions extends ConsumerStatefulWidget {
  const _Actions(this.s);

  final EngineState s;

  @override
  ConsumerState<_Actions> createState() => _ActionsState();
}

class _ActionsState extends ConsumerState<_Actions> {
  bool _pinging = false;

  Future<void> _ping() async {
    setState(() => _pinging = true);
    await ref
        .read(engineProvider.notifier)
        .pingNow(spares: spareCountriesOf(widget.s).isNotEmpty);
    if (mounted) setState(() => _pinging = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    // half of one block, of the same glass as the card above: the sign and the word in the middle of it
    Widget half(String label, IconData icon, bool busy, VoidCallback? onTap) {
      final colour = onTap == null && !busy
          ? soft(context).withValues(alpha: .45)
          : Theme.of(context).colorScheme.onSurface;
      return Expanded(
        child: InkWell(
          onTap: busy ? null : onTap,
          child: SizedBox(
            height: 54,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox.square(
                  dimension: 22,
                  child: busy
                      ? const Padding(
                          padding: EdgeInsets.all(2),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(icon, size: 22, color: colour),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colour, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return GlassCard(
      children: [
        Row(
          children: [
            // (there is nothing to measure through while the VPN is off)
            half(
              'Пинг',
              Icons.speed_rounded,
              _pinging,
              s.on ? () => unawaited(_ping()) : null,
            ),
            if (s.subs.isNotEmpty) ...[
              Container(
                width: 1,
                height: 28,
                color: soft(context).withValues(alpha: .24),
              ),
              half(
                'Обновить',
                Icons.refresh_rounded,
                s.updating.isNotEmpty,
                () => unawaited(ref.read(engineProvider.notifier).refreshAll()),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// The round button. Nothing moves in it but the ring while it connects.
class _Power extends ConsumerWidget {
  const _Power(this.phase, this.size);

  final Phase phase;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = phase == Phase.on;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // a soft ring around it: of the accent while on, barely there while off
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: on ? .26 : .10),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(size * .07),
              child: Semantics(
                button: true,
                label: on ? 'Выключить' : 'Включить',
                child: Material(
                  color: on
                      ? accent
                      : Colors.white.withValues(alpha: dark ? .08 : .7),
                  shape: CircleBorder(
                    side: BorderSide(
                      color: on ? accent : accent.withValues(alpha: .55),
                      width: 3,
                    ),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: ref.read(engineProvider.notifier).toggle,
                    child: Icon(
                      Icons.power_settings_new_rounded,
                      size: size * .44,
                      color: on ? Colors.white : accent,
                    ),
                  ),
                ),
              ),
            ),
            if (phase == Phase.connecting)
              const IgnorePointer(
                child: CircularProgressIndicator(strokeWidth: 4),
              ),
          ],
        ),
      ),
    );
  }
}

/// Auto and the countries; a tap takes it. Auto stays, the countries turn under it, the chosen one first: five are in
/// sight (fewer on a low screen), whole lines only, at rest too.
class _Countries extends ConsumerStatefulWidget {
  const _Countries(this.s, this.height);

  final EngineState s;

  /// of one line
  final double height;

  @override
  ConsumerState<_Countries> createState() => _CountriesState();
}

class _CountriesState extends ConsumerState<_Countries> {
  final _scroll = ScrollController();

  /// the frames of one turn of the list, for the log: how many, how many late, the slowest
  final _frames = <FrameTiming>[];
  TimingsCallback? _watch;
  Timer? _report;

  @override
  void dispose() {
    _report?.cancel();
    _unwatch();
    _scroll.dispose();
    super.dispose();
  }

  void _unwatch() {
    if (_watch != null) {
      SchedulerBinding.instance.removeTimingsCallback(_watch!);
    }
    _watch = null;
  }

  bool _onScroll(ScrollNotification n, double step) {
    if (n is ScrollStartNotification) {
      _report?.cancel();
      if (_watch == null) {
        _frames.clear();
        _watch = _frames.addAll;
        SchedulerBinding.instance.addTimingsCallback(_watch!);
      }
    } else if (n is ScrollEndNotification) {
      // it flies as any list does, and only then moves the little way to a whole line
      final at = n.metrics.pixels;
      final whole = ((at / step).round() * step).clamp(
        0.0,
        n.metrics.maxScrollExtent,
      );
      if ((whole - at).abs() > .5) {
        scheduleMicrotask(() {
          if (mounted && _scroll.hasClients) {
            unawaited(
              _scroll.animateTo(
                whole,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
              ),
            );
          }
        });
      }
      // (the timings come some time after their frames)
      _report?.cancel();
      _report = Timer(const Duration(milliseconds: 1500), _say);
    }
    return false;
  }

  void _say() {
    _unwatch();
    if (_frames.length < 5) return;
    int ms(Duration d) => d.inMicroseconds ~/ 1000;
    var late = 0;
    var build = 0;
    var raster = 0;
    final gaps = <int>[];
    for (final (i, f) in _frames.indexed) {
      build = math.max(build, ms(f.buildDuration));
      raster = math.max(raster, ms(f.rasterDuration));
      if (ms(f.buildDuration) > 8 || ms(f.rasterDuration) > 8) late++;
      if (i > 0) {
        gaps.add(
          f.timestampInMicroseconds(FramePhase.vsyncStart) -
              _frames[i - 1].timestampInMicroseconds(FramePhase.vsyncStart),
        );
      }
    }
    gaps.sort();
    final rate = gaps.isEmpty || gaps[gaps.length ~/ 2] <= 0
        ? 0
        : (1000000 / gaps[gaps.length ~/ 2]).round();
    diag(
      'scroll: ${_frames.length} frames at $rate a second, $late over 8 ms, '
      'slowest build $build ms, draw $raster ms',
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final engine = ref.read(engineProvider.notifier);
    final selected = s.selected ?? 'auto';
    // (a server the app took for a while in the place of a silent one is still Auto's choice, not one made by hand)
    final auto =
        selected.startsWith('auto') || selected == Engine.tempPick.value;
    final picked = auto ? null : countryKey(selected);
    const rim = 1.6;
    // one height for every line, larger with large letters
    final tall = math.max(
      widget.height,
      MediaQuery.textScalerOf(context).scale(18) * 1.5 + 16,
    );
    Widget row(
      String name, {
      String? flag,
      required bool chosen,
      required String figure,
      required VoidCallback onTap,
    }) => InkWell(
      onTap: onTap,
      // the chosen line in a frame of the accent with a soft light round it; its signs and figures keep the columns of
      // the others (the frame's margin and rim taken off its padding)
      child: Container(
        key: chosen ? const ValueKey('chosen') : null,
        // (the margin is outside the height: taken off it, so that every line takes the same room)
        height: chosen ? tall - 10 : tall,
        margin: chosen ? const EdgeInsets.fromLTRB(6, 5, 6, 5) : null,
        padding: chosen
            ? const EdgeInsets.symmetric(horizontal: _side - 6 - rim)
            : const EdgeInsets.symmetric(horizontal: _side, vertical: 6),
        decoration: !chosen
            ? null
            : BoxDecoration(
                color: accent.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: accent, width: rim),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: .35),
                    blurRadius: 12,
                    blurStyle: BlurStyle.outer,
                  ),
                ],
              ),
        child: Row(
          children: [
            SizedBox(
              width: _sign,
              child: flag == null
                  ? const Icon(Icons.auto_awesome_rounded, size: 26)
                  : Text(
                      flag,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.visible,
                      style: const TextStyle(fontSize: 23),
                    ),
            ),
            const SizedBox(width: _gap),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: chosen ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
            // (never so wide as to push the line out: large letters shrink to fit)
            SizedBox(
              width: _figure,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  figure,
                  style: TextStyle(color: soft(context), fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final own = countriesOf(s);
    final spare = spareCountriesOf(s);
    final spares = {for (final c in spare) c.key};
    final rest = [
      for (final c in spare)
        if (c.key != picked) c,
    ];
    // the chosen one first, then those of the network, then (null: their heading) the ordinary ones
    final shown = <Country?>[
      for (final c in [...own, ...spare])
        if (c.key == picked) c,
      for (final c in own)
        if (c.key != picked) c,
      if (rest.isNotEmpty) null,
      ...rest,
    ];
    final line = soft(context).withValues(alpha: .16);
    // a line and the stroke above it
    final step = tall + 1;
    return GlassCard(
      children: [
        row(
          'Авто',
          chosen: auto,
          figure: '',
          onTap: () =>
              unawaited(engine.choose(ConfigBuilder.autoFor(s.network))),
        ),
        Flexible(
          child: LayoutBuilder(
            builder: (context, box) {
              final fit = (box.maxHeight / step).floor().clamp(1, 5);
              return SizedBox(
                height: math.min(fit, shown.length) * step,
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) => _onScroll(n, step),
                  child: Scrollbar(
                    controller: _scroll,
                    thumbVisibility: true,
                    child: ListView.builder(
                      controller: _scroll,
                      padding: EdgeInsets.zero,
                      itemExtent: step,
                      // all the lines are made at once (some sixty at most): none has to be while the list turns, where
                      // the first drawing of a flag took several frames
                      cacheExtent: step * shown.length,
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final c = shown[i];
                        if (c == null) {
                          // (as tall as a line, so that the list settles on whole lines)
                          return Container(
                            alignment: Alignment.bottomLeft,
                            padding: const EdgeInsets.fromLTRB(
                              _side,
                              0,
                              _side,
                              8,
                            ),
                            child: Text(
                              'Обычные',
                              maxLines: 1,
                              style: TextStyle(
                                color: soft(context),
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        }
                        return Column(
                          children: [
                            // (the stroke above the first one is the card's own, under Auto)
                            Container(
                              height: 1,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              color: i == 0 ? null : line,
                            ),
                            row(
                              c.name,
                              flag: c.flag ?? '🏳️',
                              chosen: c.key == picked,
                              // (an ordinary one with no figure may only not have been
                              // asked: Auto of mobile data does not test them)
                              figure: c.delay != null
                                  ? '${c.delay} мс'
                                  : spares.contains(c.key)
                                  ? '—'
                                  : 'нет ответа',
                              onTap: () => unawaited(engine.choose(c.tag)),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

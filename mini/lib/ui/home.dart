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
  s.rules.miniLook,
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
        if (s.error!.contains('Постоянная VPN')) ...[
          const SizedBox(height: 6),
          Center(
            child: TextButton.icon(
              onPressed: () =>
                  unawaited(ref.read(engineProvider.notifier).openVpnSettings()),
              icon: const Icon(Icons.settings_rounded, size: 18),
              label: const Text('Открыть настройки VPN'),
            ),
          ),
        ],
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

  Widget _top(EngineState s) {
    final kind = MiniLook.now.kind;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget gear;
    Widget gearBtn(double iconSize) => IconButton(
      tooltip: 'Настройки',
      onPressed: () => unawaited(_settings()),
      iconSize: iconSize,
      padding: EdgeInsets.zero,
      icon: const Icon(Icons.settings_rounded),
    );
    if (kind == 'sand') {
      gear = Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark ? const Color(0xFF242322) : const Color(0xFFEAE7E2),
          border: Border.all(
            color: Colors.white.withValues(alpha: dark ? .07 : .78),
            width: 1,
          ),
          boxShadow: dark
              ? [
                  BoxShadow(
                    color: const Color(0xFF030303).withValues(alpha: .52),
                    offset: const Offset(0, 2),
                    blurRadius: 12,
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: .76),
                    offset: const Offset(0, -2),
                    blurRadius: 7,
                  ),
                  BoxShadow(
                    color: const Color(0xFF706B63).withValues(alpha: .30),
                    offset: const Offset(0, 3.5),
                    blurRadius: 10,
                  ),
                ],
        ),
        child: ClipOval(
          child: Material(type: MaterialType.transparency, child: gearBtn(22)),
        ),
      );
    } else if (kind == 'm3') {
      gear = Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark ? const Color(0xFF1F1F1F) : Colors.white,
          boxShadow: dark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .05),
                    offset: const Offset(0, 2),
                    blurRadius: 8,
                  ),
                ],
        ),
        child: ClipOval(
          child: Material(type: MaterialType.transparency, child: gearBtn(22)),
        ),
      );
    } else if (kind == 'mosaic') {
      gear = Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF16161A) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: (dark ? Colors.white : Colors.black).withValues(
              alpha: dark ? .14 : .11,
            ),
            width: 1.2,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Material(type: MaterialType.transparency, child: gearBtn(22)),
        ),
      );
    } else if (kind == 'studio') {
      gear = Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF222226) : const Color(0xFFFAF9F6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: (dark ? Colors.white : Colors.black).withValues(alpha: .22),
            width: 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Material(type: MaterialType.transparency, child: gearBtn(22)),
        ),
      );
    } else if (kind == 'atlas') {
      gear = Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark ? const Color(0xFF161A22) : Colors.white,
          border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: .10)
                : const Color(0xFF1A2438).withValues(alpha: .08),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .28 : .06),
              offset: const Offset(0, 3),
              blurRadius: 10,
            ),
          ],
        ),
        child: ClipOval(
          child: Material(type: MaterialType.transparency, child: gearBtn(22)),
        ),
      );
    } else {
      gear = IconButton(
        tooltip: 'Настройки',
        onPressed: () => unawaited(_settings()),
        iconSize: 30,
        // (the wheel itself against the edge of the blocks, not the room kept around it for the finger)
        padding: EdgeInsets.zero,
        alignment: Alignment.centerRight,
        icon: const Icon(Icons.settings_rounded),
      );
    }
    return Row(
      children: [
        const Expanded(
          child: Align(alignment: Alignment.centerLeft, child: Wordmark()),
        ),
        gear,
      ],
    );
  }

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
    final kind = MiniLook.now.kind;
    final badgeBg = switch (kind) {
      'sand' => dark ? const Color(0xFF151413) : const Color(0xFFD7D3CD),
      'm3' => dark ? const Color(0xFF2A2A2A) : const Color(0xFFE7E7E7),
      'atlas' => accent.withValues(alpha: dark ? .16 : .10),
      'mosaic' => accent.withValues(alpha: dark ? .14 : .09),
      'studio' => (dark ? Colors.white : Colors.black).withValues(alpha: .07),
      _ => null,
    };
    final shieldColor = s.on ? accentInk(context) : soft(context);
    final signWidget = name?.flag == null
        ? Icon(
            s.on ? Icons.shield_rounded : Icons.shield_outlined,
            size: badgeBg != null ? 22 : 32,
            color: shieldColor,
          )
        : Text(
            name!.flag!,
            softWrap: false,
            textAlign: TextAlign.center,
            overflow: TextOverflow.visible,
            style: TextStyle(fontSize: badgeBg != null ? 24 : 30, height: 1.0),
          );
    return GlassCard(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _side, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: _sign,
                height: badgeBg != null ? _sign : null,
                child: badgeBg != null
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          shape: kind == 'mosaic'
                              ? BoxShape.rectangle
                              : BoxShape.circle,
                          borderRadius: kind == 'mosaic'
                              ? BorderRadius.circular(12)
                              : null,
                          color: badgeBg,
                        ),
                        child: Center(child: signWidget),
                      )
                    : signWidget,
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
    final connecting = phase == Phase.connecting;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final kind = MiniLook.now.kind;
    final toggle = ref.read(engineProvider.notifier).toggle;

    Widget wrapSemantics(Widget child) => Center(
      child: SizedBox.square(
        dimension: size,
        child: Semantics(
          button: true,
          label: on ? 'Выключить' : 'Включить',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: toggle,
            child: child,
          ),
        ),
      ),
    );

    String statusLabel() => connecting
        ? 'Подкл…'
        : on
        ? 'Защищено'
        : 'Включить';

    Widget dialCoreText(Color iconColor, Color textColor, double core) =>
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.power_settings_new_rounded,
              size: core * .36,
              color: iconColor,
            ),
            const SizedBox(height: 3),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: core * .12),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  statusLabel(),
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: (core * .105).clamp(9.5, 11.5),
                    fontWeight: FontWeight.w700,
                    color: textColor,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ],
        );

    if (kind == 'sand') {
      final slab = dark ? const Color(0xFF242322) : const Color(0xFFEAE7E2);
      final well = dark ? const Color(0xFF151413) : const Color(0xFFC8C4BE);
      final muted = dark ? const Color(0xFFA29F9A) : const Color(0xFF5E5B56);
      final rim = Colors.white.withValues(alpha: dark ? .07 : .78);
      final wellPad = size * 0.065;
      final wellSize = size - wellPad * 2 - 2;
      final ringStroke = (wellSize * 0.048).clamp(4.0, 7.0);
      final trackDiam = wellSize - ringStroke - 4;
      final coreSize = size * 0.56;
      final activeInk = accentInk(context);
      return wrapSemantics(
        Container(
          padding: EdgeInsets.all(wellPad),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: slab,
            border: Border.all(color: rim, width: 1),
            boxShadow: dark
                ? [
                    BoxShadow(
                      color: const Color(0xFF030303).withValues(alpha: .62),
                      offset: const Offset(0, 4),
                      blurRadius: 24,
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.white.withValues(alpha: .80),
                      offset: const Offset(0, -4),
                      blurRadius: 14,
                    ),
                    BoxShadow(
                      color: const Color(0xFF706B63).withValues(alpha: .36),
                      offset: const Offset(0, 7),
                      blurRadius: 22,
                    ),
                  ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: wellSize,
                height: wellSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: well,
                ),
              ),
              CustomPaint(
                size: Size.square(wellSize),
                painter: _MiniDialRing(
                  accent: accent,
                  track: (dark ? Colors.white : Colors.black).withValues(
                    alpha: .07,
                  ),
                  progress: on ? 1.0 : 0.0,
                  strokeWidth: ringStroke,
                ),
              ),
              if (connecting)
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: trackDiam,
                    child: CircularProgressIndicator(
                      strokeWidth: ringStroke,
                      color: accent,
                    ),
                  ),
                ),
              Container(
                width: coreSize,
                height: coreSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: slab,
                  border: Border.all(color: rim, width: 0.9),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? .45 : .18),
                      offset: const Offset(0, 4),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: toggle,
                    child: Center(
                      child: dialCoreText(
                        on ? activeInk : muted,
                        on ? activeInk : muted,
                        coreSize,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (kind == 'm3') {
      final well = dark ? const Color(0xFF2A2A2A) : const Color(0xFFE7E7E7);
      final slab = dark ? const Color(0xFF1F1F1F) : Colors.white;
      final onBg = dark ? const Color(0xFFE2E2E2) : const Color(0xFF303030);
      final onInk = dark ? const Color(0xFF181818) : Colors.white;
      final ringCol = dark ? const Color(0xFFF2F2F2) : const Color(0xFF1B1B1B);
      final muted = dark ? const Color(0xFFA29F9A) : const Color(0xFF5E5B56);
      final pad = size * 0.055;
      final wellSize = size - pad * 2;
      final ringStroke = (wellSize * 0.044).clamp(4.0, 6.5);
      final trackDiam = wellSize - ringStroke - 4;
      final coreSize = size * 0.58;
      return wrapSemantics(
        Container(
          padding: EdgeInsets.all(pad),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: well,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(wellSize),
                painter: _MiniDialRing(
                  accent: ringCol,
                  track: (dark ? Colors.white : Colors.black).withValues(
                    alpha: .08,
                  ),
                  progress: on ? 1.0 : 0.0,
                  strokeWidth: ringStroke,
                ),
              ),
              if (connecting)
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: trackDiam,
                    child: CircularProgressIndicator(
                      strokeWidth: ringStroke,
                      color: ringCol,
                    ),
                  ),
                ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: coreSize,
                height: coreSize,
                decoration: BoxDecoration(
                  color: on ? onBg : slab,
                  shape: BoxShape.circle,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: toggle,
                    child: Center(
                      child: dialCoreText(
                        on ? onInk : muted,
                        on ? onInk : muted,
                        coreSize,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (kind == 'mosaic') {
      final outer = dark ? const Color(0xFF16161A) : Colors.white;
      final innerFrame = dark
          ? const Color(0xFF0E0E11)
          : const Color(0xFFE8EAF0);
      final ink = dark ? Colors.white : const Color(0xFF14151A);
      final muted = dark ? const Color(0xFF9EA4B0) : const Color(0xFF565D6A);
      final outerR = size * 0.27;
      final innerPad = size * 0.08;
      final coreSize = size * (connecting ? 0.56 : 0.62);
      final coreR = coreSize * 0.28;
      return wrapSemantics(
        Container(
          padding: EdgeInsets.all(innerPad),
          decoration: BoxDecoration(
            color: outer,
            borderRadius: BorderRadius.circular(outerR),
            border: Border.all(
              color: ink.withValues(alpha: dark ? .14 : .11),
              width: 1.2,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: innerFrame,
              borderRadius: BorderRadius.circular(outerR - innerPad * .6),
              border: Border.all(
                color: ink.withValues(alpha: .07),
                width: 1,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (connecting)
                  IgnorePointer(
                    child: SizedBox.square(
                      dimension: size - innerPad * 2 - 6,
                      child: CircularProgressIndicator(
                        strokeWidth: 3.2,
                        color: accent,
                      ),
                    ),
                  ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: coreSize,
                  height: coreSize,
                  decoration: BoxDecoration(
                    color: on ? accent : outer,
                    borderRadius: BorderRadius.circular(coreR),
                    border: Border.all(
                      color: on
                          ? accent
                          : ink.withValues(alpha: dark ? .16 : .14),
                      width: 1.2,
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(coreR),
                      onTap: toggle,
                      child: Center(
                        child: dialCoreText(
                          on ? Colors.white : muted,
                          on ? Colors.white : muted,
                          coreSize,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (kind == 'studio') {
      final plate = dark ? const Color(0xFF222226) : const Color(0xFFFAF9F6);
      final ink = dark ? Colors.white : const Color(0xFF141416);
      final coreSize = size * 0.60;
      final outerR = size / 2 - 2;
      final arcR = outerR * 0.80;
      return wrapSemantics(
        Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size.square(size),
              painter: _StudioDialPainter(
                ink: ink,
                accent: accent,
                on: on,
              ),
            ),
            if (connecting)
              IgnorePointer(
                child: SizedBox.square(
                  dimension: arcR * 2,
                  child: CircularProgressIndicator(
                    strokeWidth: 3.0,
                    color: accent,
                  ),
                ),
              ),
            Container(
              width: coreSize,
              height: coreSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? accent : plate,
                border: Border.all(
                  color: on ? accent : ink.withValues(alpha: .28),
                  width: 1.2,
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: toggle,
                  child: Center(
                    child: dialCoreText(
                      on ? Colors.white : ink,
                      on ? Colors.white : ink.withValues(alpha: .78),
                      coreSize,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (kind == 'atlas') {
      final plate = dark ? const Color(0xFF161A22) : Colors.white;
      final coreFill = on
          ? accent
          : (dark ? const Color(0xFF1D222D) : const Color(0xFFF3F5FA));
      final muted = dark ? const Color(0xFFA8B1C2) : const Color(0xFF536076);
      final coreSize = size * 0.60;
      final ringBox = size * 0.88 - 2;
      final ringStroke = (size * 0.025).clamp(3.0, 5.0);
      final trackDiam = ringBox - ringStroke - 4;
      return wrapSemantics(
        Container(
          padding: EdgeInsets.all(size * 0.06),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: plate,
            border: Border.all(
              color: dark
                  ? Colors.white.withValues(alpha: .10)
                  : const Color(0xFF1A2438).withValues(alpha: .08),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: (on ? accent : Colors.black).withValues(
                  alpha: on ? (dark ? .26 : .18) : (dark ? .35 : .08),
                ),
                offset: const Offset(0, 6),
                blurRadius: 22,
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(ringBox),
                painter: _MiniDialRing(
                  accent: accent,
                  track: accent.withValues(alpha: dark ? .18 : .14),
                  progress: on ? 1.0 : (connecting ? 0.0 : 0.25),
                  strokeWidth: ringStroke,
                ),
              ),
              if (connecting)
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: trackDiam,
                    child: CircularProgressIndicator(
                      strokeWidth: ringStroke,
                      color: accent,
                    ),
                  ),
                ),
              Container(
                width: coreSize,
                height: coreSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: coreFill,
                  border: Border.all(
                    color: on
                        ? accent
                        : accent.withValues(alpha: dark ? .24 : .18),
                    width: 1,
                  ),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: toggle,
                    child: Center(
                      child: dialCoreText(
                        on ? Colors.white : muted,
                        on ? Colors.white : muted,
                        coreSize,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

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
                    onTap: toggle,
                    child: Icon(
                      Icons.power_settings_new_rounded,
                      size: size * .44,
                      color: on ? Colors.white : accent,
                    ),
                  ),
                ),
              ),
            ),
            if (connecting)
              const IgnorePointer(
                child: CircularProgressIndicator(strokeWidth: 4),
              ),
          ],
        ),
      ),
    );
  }
}

class _MiniDialRing extends CustomPainter {
  const _MiniDialRing({
    required this.accent,
    required this.track,
    required this.progress,
    required this.strokeWidth,
  });

  final Color accent;
  final Color track;
  final double progress;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2 - 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = track,
    );
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        math.pi * 2 * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = strokeWidth
          ..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(_MiniDialRing old) =>
      old.accent != accent ||
      old.track != track ||
      old.progress != progress ||
      old.strokeWidth != strokeWidth;
}

class _StudioDialPainter extends CustomPainter {
  const _StudioDialPainter({
    required this.ink,
    required this.accent,
    required this.on,
  });

  final Color ink;
  final Color accent;
  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2 - 2;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = ink.withValues(alpha: .22),
    );
    final tickPaint = Paint()
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: .24);
    for (var i = 0; i < 24; i++) {
      final a = i * (math.pi * 2 / 24) - math.pi / 2;
      final inner = i % 6 == 0 ? r * 0.88 : r * 0.93;
      canvas.drawLine(
        Offset(c.dx + math.cos(a) * inner, c.dy + math.sin(a) * inner),
        Offset(c.dx + math.cos(a) * (r - 1.5), c.dy + math.sin(a) * (r - 1.5)),
        tickPaint,
      );
    }
    if (on) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.80),
        -math.pi * 0.75,
        math.pi * 1.5,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round
          ..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(_StudioDialPainter old) =>
      old.ink != ink || old.accent != accent || old.on != on;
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
    final kind = MiniLook.now.kind;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pillRadius = switch (kind) {
      'm3' => 20.0,
      'sand' => 18.0,
      'atlas' => 16.0,
      'mosaic' => 10.0,
      'studio' => 8.0,
      _ => 18.0,
    };
    final BoxDecoration chosenDeco = switch (kind) {
      'm3' => BoxDecoration(
        color: dark ? const Color(0xFF303030) : const Color(0xFFE9E9E9),
        borderRadius: BorderRadius.circular(pillRadius),
        border: Border.all(
          color: (dark ? const Color(0xFFE2E2E2) : const Color(0xFF2B2B2B))
              .withValues(alpha: .42),
          width: 1.2,
        ),
      ),
      'sand' => BoxDecoration(
        color: accent.withValues(alpha: dark ? .16 : .12),
        borderRadius: BorderRadius.circular(pillRadius),
        border: Border.all(color: accent, width: 1.2),
      ),
      'studio' => BoxDecoration(
        color: accent.withValues(alpha: dark ? .14 : .08),
        borderRadius: BorderRadius.circular(pillRadius),
        border: Border.all(color: accent, width: 1.2),
      ),
      'mosaic' => BoxDecoration(
        color: accent.withValues(alpha: dark ? .15 : .09),
        borderRadius: BorderRadius.circular(pillRadius),
        border: Border.all(color: accent, width: 1.2),
      ),
      'atlas' => BoxDecoration(
        color: accent.withValues(alpha: dark ? .16 : .08),
        borderRadius: BorderRadius.circular(pillRadius),
        border: Border.all(
          color: accent.withValues(alpha: dark ? .65 : .50),
          width: 1.2,
        ),
      ),
      _ => BoxDecoration(
        color: accent.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(pillRadius),
        border: Border.all(color: accent, width: rim),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: .35),
            blurRadius: 12,
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
    };
    Widget row(
      String name, {
      String? flag,
      required bool chosen,
      required String figure,
      required VoidCallback onTap,
    }) => Container(
      key: chosen ? const ValueKey('chosen') : null,
      // (the margin is outside the height: taken off it, so that every line takes the same room)
      height: chosen ? tall - 10 : tall,
      margin: chosen ? const EdgeInsets.fromLTRB(6, 5, 6, 5) : null,
      decoration: chosen ? chosenDeco : null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: chosen ? BorderRadius.circular(pillRadius) : null,
          onTap: onTap,
          child: Padding(
            padding: chosen
                ? const EdgeInsets.symmetric(horizontal: _side - 6 - rim)
                : const EdgeInsets.symmetric(horizontal: _side, vertical: 6),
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

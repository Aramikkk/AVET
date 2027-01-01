import 'dart:async';
import 'dart:io';
import 'dart:math' show Random;

import 'package:avet/update/update.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/config/rules.dart' show Rules;
import 'package:avet/data/dns_servers.dart';
import 'package:avet/data/server_name.dart';
import 'package:avet/data/app_names.dart';
import 'package:avet/data/sub_name.dart';
import 'package:avet/platform/window_chrome.dart';
import 'package:avet/routing/routing.dart';
import 'package:avet/ui/abroad.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/subscription/fetch.dart';
import 'package:avet/subscription/links.dart';
import 'package:avet/ui/donate_sheet.dart';
import 'package:avet/ui/battery_sheet.dart';
import 'package:avet/ui/figures.dart';
import 'package:avet/ui/pixel_flag.dart';
import 'package:avet/ui/sites_block.dart';
import 'package:avet/ui/add_subscription.dart';
import 'package:avet/ui/app_picker.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/home_page.dart' show serversWord;
import 'package:avet/ui/toast.dart';
import 'package:avet/ui/update_block.dart';
import 'package:avet/ui/backdrops.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/widgets.dart';
import 'package:avet/ui/wordmark.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'subscriptions_part.dart';
part 'dns_part.dart';
part 'games_part.dart';
part 'backup_part.dart';

void _haptic() {
  if (hapticsNow && !reduceMotionNow) {
    unawaited(HapticFeedback.selectionClick());
  }
}

/// Smoothly expands/collapses dependent settings blocks with zero active tickers at rest.
class _Reveal extends StatefulWidget {
  const _Reveal({required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: widget.show ? 1.0 : 0.0,
    );
    _anim = CurvedAnimation(
      parent: _ctrl,
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      reverseCurve: Curves.easeOutCubic,
    );
  }

  @override
  void didUpdateWidget(covariant _Reveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.show != widget.show) {
      if (reduceMotionNow) {
        _ctrl.stop();
        _ctrl.value = widget.show ? 1.0 : 0.0;
      } else if (widget.show) {
        _ctrl.forward();
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _ctrl,
    builder: (context, child) {
      final v = _anim.value;
      if (v <= 0.001) return const SizedBox.shrink();
      return ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: v,
          child: Opacity(
            opacity: v,
            child: IgnorePointer(
              ignoring: !widget.show,
              child: child,
            ),
          ),
        ),
      );
    },
    child: widget.child,
  );
}

/// The head of a page opened over the tabs: the way back and the name.
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final softStyle = Palette.style == 4;
    return SizedBox(
      height: 60,
      child: Row(
        children: [
          if (softStyle)
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Semantics(
                button: true,
                label: 'Назад',
                child: SoftRaised(
                  circle: true,
                  width: 42,
                  height: 42,
                  onTap: () {
                    Navigator.of(context).maybePop();
                  },
                  child: Center(
                    child: Icon(Icons.arrow_back_rounded, size: 21, color: ink),
                  ),
                ),
              ),
            )
          else
            IconButton(
              iconSize: 28,
              icon: Icon(Icons.arrow_back_rounded, color: ink),
              onPressed: () {
                _haptic();
                Navigator.of(context).maybePop();
              },
            ),
          SizedBox(width: softStyle ? 14 : 18),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: softStyle ? 'Manrope' : 'Unbounded',
                fontWeight: softStyle ? FontWeight.w700 : FontWeight.w600,
                fontSize: softStyle ? 20 : 19,
                letterSpacing: softStyle ? -0.4 : 0,
                color: ink,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A page of settings: the head and what it holds, over the same dotted sheet.
class _Sub extends StatelessWidget {
  const _Sub({required this.title, required this.children, this.trailing});

  final String title;
  final List<Widget> children;

  /// buttons in the head, at the right
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(title, trailing: trailing),
        Expanded(
          child: EdgeFade(
            child: ListView(
              // (the page goes to the very bottom of the screen: room for the system's bar too)
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                36 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              children: [
                for (final (i, w) in _grouped(context, children).indexed)
                  Rise(index: i, child: w),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// One row of the settings' menu: a light plate with the sign, the name and what is inside, an arrow.
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final softStyle = Palette.style == 4;
    final rowInner = Row(
      children: [
        if (softStyle)
          SoftRecessed(
            width: 46,
            height: 46,
            radius: 14,
            color: SoftTokens.well(dark),
            child: Center(
              child: Icon(
                icon,
                size: 23,
                color: SoftTokens.m3
                    ? SoftTokens.accentTint(dark, Palette.mark(dark))
                    : Palette.mark(dark),
              ),
            ),
          )
        else
          Container(
            width: 47,
            height: 47,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.black.withValues(alpha: dark ? 0 : .07),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? .3 : .08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, size: 25, color: const Color(0xFF2F333B)),
          ),
        const SizedBox(width: 15),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono(context, 14, weight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: mono(
                  context,
                  12.5,
                  colour: Palette.soft(dark),
                  spacing: .6,
                ).copyWith(height: 1.4),
              ),
            ],
          ),
        ),
        Icon(
          Icons.chevron_right_rounded,
          size: 26,
          color: Palette.soft(dark),
        ),
      ],
    );
    void fire() {
      onTap();
    }
    if (softStyle) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SoftRaised(
          height: 76,
          radius: 26,
          padding: const EdgeInsets.fromLTRB(13, 0, 14, 0),
          onTap: fire,
          child: rowInner,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftPress(
        pressedScale: 0.98,
        onTap: fire,
        child: Container(
          // (a twentieth smaller than before)
          height: 74,
          padding: const EdgeInsets.fromLTRB(11, 0, 13, 0),
          decoration: BoxDecoration(
            color: Palette.plate(dark),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: ink.withValues(alpha: .35)),
          ),
          child: rowInner,
        ),
      ),
    );
  }
}

/// The small explanatory text of a settings page (a description, a hint): in a proportional face (long Russian
/// paragraphs read better in it than in the mono one), lighter in colour by night and darker by day than the soft grey.
TextStyle desc(BuildContext context, double size) => TextStyle(
  fontFamily: Palette.style == 4
      ? 'Manrope'
      : Palette.textFonts[Palette.textFont].$1,
  fontWeight: Palette.style == 4 ? FontWeight.w500 : FontWeight.w600,
  fontSize: size + 2.0,
  height: 1.45,
  color: Palette.style == 4
      ? Palette.soft(isDark(context))
      : (isDark(context) ? const Color(0xFFC4C4BF) : const Color(0xFF4B4B46)),
);

void _open(BuildContext context, Widget page) =>
    unawaited(openPage(context, page));

/// A wide, filled button for the main action of a page (add, choose): the ink as its colour and the paper's as its text.
class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return SoftPress(
      pressedScale: 0.97,
      onTap: onTap == null
          ? null
          : () {
              onTap!();
            },
      child: Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Palette.style == 4 ? Palette.mark(dark) : Palette.ink(dark),
            borderRadius: BorderRadius.circular(
              Palette.style == 4 ? 24 : (Palette.bento ? 22 : 16),
            ),
            boxShadow: Palette.style == 4
                ? SoftTokens.raisedShadows(dark)
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: Palette.style == 4
                    ? Palette.onAccent
                    : Palette.paper(dark),
                size: 22,
              ),
              const SizedBox(width: 10),
              Text(
                label,
                style: mono(
                  context,
                  14.5,
                  weight: FontWeight.w800,
                  colour: Palette.style == 4
                      ? Palette.onAccent
                      : Palette.paper(dark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The About page, from anywhere (a tap on the name on the home screen).
void openAbout(BuildContext context) => _open(context, const _About());

/// The page of the multi servers (the switches for each network and the apps that get a server of their own), from the home
/// screen's block of them.
void openSiteServers(BuildContext context) =>
    _open(context, const _SiteServers());

/// The page of the subscriptions, for a way to it from outside the settings.
Widget subscriptionsPage() => const _Subscription();

/// Settings: a menu of the groups, each opening its own page.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var n = 0;
    Widget row(IconData icon, String title, String sub, Widget page) => Rise(
      index: n++,
      child: _MenuRow(
        icon: icon,
        title: title,
        subtitle: sub,
        onTap: () => _open(context, page),
      ),
    );
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader('Настройки'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(26, 0, 26, 16),
              children: [
                if (!onComputer) const _BatteryStatusCard(bannerOnly: true),
                row(
                  Icons.view_list_rounded,
                  'Подписки',
                  'Ссылки, обновление и порядок',
                  const _Subscription(),
                ),
                row(
                  Icons.tune_rounded,
                  'Управление подписками',
                  defaultTargetPlatform == TargetPlatform.windows
                      ? 'Какие страны использовать'
                      : 'Страны для Wi-Fi и LTE',
                  const _Countries(),
                ),
                row(
                  Icons.dns_outlined,
                  'Серверы',
                  'Регионы и цепочка серверов',
                  const _ServersSettings(),
                ),
                row(
                  Icons.auto_mode_rounded,
                  'Автовыбор',
                  'Как выбирается лучший сервер',
                  const _AutoChoice(),
                ),
                row(
                  Icons.route_rounded,
                  'Маршрутизация',
                  'Правила, сайты, приложения и ИИ',
                  const _Routing(),
                ),
                row(
                  Icons.power_settings_new_rounded,
                  'Запуск и подключение',
                  'Автозапуск, паузы, MTU',
                  const _Launch(),
                ),
                row(
                  Icons.travel_explore_rounded,
                  'DNS',
                  'Сервер имён и выбор лучшего',
                  const _DnsPage(),
                ),
                row(
                  Icons.network_ping_rounded,
                  'Пинг',
                  'Способ и пороги проверки задержки',
                  const _PingSettings(),
                ),
                row(
                  Icons.layers_rounded,
                  'Общие',
                  'Экономия, реклама, копия, язык',
                  const _General(),
                ),
                row(
                  Icons.palette_rounded,
                  'Темы',
                  'Стиль, цвета и шрифт',
                  const _Themes(),
                ),
                row(
                  Icons.description_rounded,
                  'Логи',
                  'Журнал ядра и смены сервера',
                  const _Logs(),
                ),
                row(
                  Icons.info_rounded,
                  'О программе',
                  'Версия, что нового, поддержка',
                  const _About(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A setting with a switch: the name, what it does under it, the switch with its tick. Switches that follow one another
/// are drawn together in one framed block, divided by thin lines (see [_Sub]).
class _SwitchTile extends StatelessWidget {
  const _SwitchTile(
    this.title,
    this.value,
    this.onChanged, {
    this.hint,
    this.icon,
  });

  final IconData? icon;

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) => SoftPress(
    pressedScale: 0.99,
    onTap: () {
      onChanged(!value);
    },
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 26, color: Palette.ink(isDark(context))),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: mono(context, 14.5, weight: FontWeight.w700)),
                if (hint != null) ...[
                  const SizedBox(height: 4),
                  Text(hint!, style: desc(context, 11.5)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            value: value,
            onChanged: (v) {
              _haptic();
              onChanged(v);
            },
          ),
        ],
      ),
    ),
  );
}

Widget _switch(
  BuildContext context,
  String title,
  bool value,
  ValueChanged<bool> onChanged, {
  String? hint,
  IconData? icon,
}) => _SwitchTile(title, value, onChanged, hint: hint, icon: icon);

/// The children of a settings page, the runs of switches put into one block.
List<Widget> _grouped(BuildContext context, List<Widget> children) {
  final dark = isDark(context);
  final out = <Widget>[];
  var run = <Widget>[];
  void flush() {
    if (run.isEmpty) return;
    final rows = <Widget>[];
    for (final (i, w) in run.indexed) {
      if (i > 0) {
        rows.add(
          Divider(
            height: 1,
            thickness: 1,
            color: Palette.ink(dark).withValues(alpha: .14),
          ),
        );
      }
      rows.add(w);
    }
    out.add(
      Padding(
        padding: EdgeInsets.only(bottom: Palette.style == 4 ? 10 : 8),
        child: Palette.style == 4
            ? SoftRaised(
                radius: 24,
                child: Column(children: rows),
              )
            : Container(
                decoration: BoxDecoration(
                  color: Palette.plate(dark),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Palette.ink(dark).withValues(alpha: .28),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(children: rows),
              ),
      ),
    );
    run = [];
  }

  for (final w in children) {
    if (w is _SwitchTile) {
      run.add(w);
    } else {
      flush();
      out.add(w);
    }
  }
  flush();
  return out;
}

Widget _hint(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
  child: Text(text, style: desc(context, 11)),
);

/// Settings -> General: a menu of its own groups.
class _General extends ConsumerWidget {
  const _General();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _MenuPage(
    title: 'Общие',
    rows: [
      (
        Icons.apps_rounded,
        'Приложение',
        'Определение IP после подключения',
        const _AppGroup(),
      ),
      if (!onComputer)
        (
          Icons.vibration_rounded,
          'Отклик',
          'Вибрация и уведомление',
          const _Feedback(),
        ),
      (
        Icons.battery_charging_full_rounded,
        'Экономия',
        'Суперлайт, лимит памяти, ночной режим',
        const _Economy(),
      ),
      (
        Icons.login_rounded,
        'Входящие',
        defaultTargetPlatform == TargetPlatform.windows
            ? 'Туннель, IPv6, мультиплексирование'
            : 'Туннель, раздача, IPv6, мультиплексирование',
        const _Inbound(),
      ),
      (
        Icons.block_rounded,
        'Реклама',
        'Блокировка рекламы, фишинга и майнеров',
        const _Ads(),
      ),
      (
        Icons.backup_rounded,
        'Резервная копия',
        'Экспорт и импорт настроек',
        const _Backup(),
      ),
    ],
    after: [
      if (!onComputer) const _BatteryStatusCard(bannerOnly: false),
      _MenuRow(
        icon: Icons.translate_rounded,
        title: 'Язык',
        subtitle: 'Русский',
        onTap: () => unawaited(showLanguageSheet(context)),
      ),
    ],
  );
}

/// Live Android battery-optimization status card. Re-checks on app resume so it clears immediately after returning
/// from system settings. In [bannerOnly] mode, renders nothing when unrestricted (or loading).
class _BatteryStatusCard extends ConsumerStatefulWidget {
  const _BatteryStatusCard({required this.bannerOnly});

  final bool bannerOnly;

  @override
  ConsumerState<_BatteryStatusCard> createState() => _BatteryStatusCardState();
}

class _BatteryStatusCardState extends ConsumerState<_BatteryStatusCard>
    with WidgetsBindingObserver {
  bool? _free;
  int _checkGen = 0;
  Timer? _recheckTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_check());
  }

  @override
  void dispose() {
    _recheckTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_check(retryIfRestricted: true));
    }
  }

  Future<void> _check({bool retryIfRestricted = false}) async {
    final gen = ++_checkGen;
    try {
      final v = await ref.read(engineProvider.notifier).batteryFree();
      if (!mounted || gen != _checkGen) return;
      if (v != _free) setState(() => _free = v);
      if (retryIfRestricted && !v) {
        _recheckTimer?.cancel();
        _recheckTimer = Timer(const Duration(milliseconds: 450), () {
          if (mounted) unawaited(_check());
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (widget.bannerOnly) {
      if (_free != false) return const SizedBox.shrink();
      final dark = isDark(context);
      const amber = Color(0xFFE6A23C);
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SoftPress(
          pressedScale: 0.98,
          onTap: () async {
            await showBatterySheet(context, ref);
            _recheckTimer?.cancel();
            _recheckTimer = Timer(const Duration(milliseconds: 450), () {
              if (mounted) unawaited(_check());
            });
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            decoration: Palette.style == 4
                ? SoftTokens.raisedDeco(
                    dark,
                    radius: 24,
                    borderColor: amber.withValues(alpha: dark ? .45 : .55),
                    borderWidth: 1.2,
                  )
                : BoxDecoration(
                    color: amber.withValues(alpha: dark ? .14 : .12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: amber.withValues(alpha: dark ? .5 : .6),
                      width: 1.2,
                    ),
                  ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: amber.withValues(alpha: dark ? .20 : .16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.battery_alert_rounded,
                    color: amber,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Оптимизация батареи включена',
                        style: mono(context, 13.5, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Android может ограничивать VPN в фоне — нажмите, чтобы отключить',
                        style: desc(context, 11.2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: Palette.soft(dark),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final subtitle = switch (_free) {
      true => 'Без ограничений · VPN и статистика без пауз',
      false => 'Ограничена · нажмите, чтобы разрешить',
      null => 'Проверка статуса…',
    };
    return _MenuRow(
      icon: _free == false
          ? Icons.battery_alert_rounded
          : Icons.battery_charging_full_rounded,
      title: 'Работа в фоне',
      subtitle: subtitle,
      onTap: () async {
        if (_free == true) {
          toast('Ограничения батареи уже сняты');
          return;
        }
        await showBatterySheet(context, ref);
        _recheckTimer?.cancel();
        _recheckTimer = Timer(const Duration(milliseconds: 450), () {
          if (mounted) unawaited(_check());
        });
      },
    );
  }
}

/// A page that is a menu of further pages (the settings' second level).
class _MenuPage extends StatelessWidget {
  const _MenuPage({
    required this.title,
    required this.rows,
    this.after = const [],
  });

  final String title;
  final List<(IconData, String, String, Widget)> rows;

  /// rows that do something else than open a page (they follow the others)
  final List<Widget> after;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(title),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(26, 0, 26, 16),
            children: [
              for (final (i, r) in rows.indexed)
                Rise(
                  index: i,
                  child: _MenuRow(
                    icon: r.$1,
                    title: r.$2,
                    subtitle: r.$3,
                    onTap: () => _open(context, r.$4),
                  ),
                ),
              for (final (i, w) in after.indexed)
                Rise(index: rows.length + i, child: w),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AppGroup extends ConsumerWidget {
  const _AppGroup();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    return _Sub(
      title: 'Приложение',
      children: [
        _switch(
          context,
          'Проверять IP после подключения',
          r.ipCheck,
          (v) => ref
              .read(engineProvider.notifier)
              .setRules(r.copyWith(ipCheck: v)),
          hint:
              'Показывает страну и адрес выхода на главном экране (запрос к внешнему сервису).',
        ),
        _hint(
          context,
          'Аналитики нет, данные об использовании не отправляются.',
        ),
      ],
    );
  }
}

class _Feedback extends ConsumerWidget {
  const _Feedback();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    return _Sub(
      title: 'Отклик',
      children: [
        _switch(
          context,
          'Вибрация',
          r.haptics,
          (v) => engine.setRules(r.copyWith(haptics: v)),
          hint: 'Вибрация при переключении вкладок и свайпах.',
        ),
        _switch(
          context,
          'Данные в уведомлении',
          r.notifyInfo,
          (v) => engine.setRules(r.copyWith(notifyInfo: v)),
          hint: 'Сервер, пинг и потери в уведомлении.',
        ),
      ],
    );
  }
}

class _Economy extends ConsumerWidget {
  const _Economy();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    return _Sub(
      title: 'Экономия',
      children: [
        _switch(
          context,
          'Суперлайт',
          r.superLight,
          (v) => engine.setRules(r.copyWith(superLight: v)),
          hint:
              'Минимум нагрузки: только главный экран и настройки, проверки реже, без статистики и мульти серверов.',
        ),
        _switch(
          context,
          'Ночной режим',
          r.nightMode,
          (v) => ref
              .read(engineProvider.notifier)
              .setRules(r.copyWith(nightMode: v)),
          hint: 'С 23:00 до 7:00 всегда тёмная тема.',
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: Palette.style == 4
              ? SoftTokens.raisedDeco(isDark(context), radius: 24)
              : BoxDecoration(
                  color: Palette.plate(isDark(context)),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Palette.ink(isDark(context)).withValues(alpha: .28),
                  ),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Лимит памяти ядра',
                style: mono(context, 14.5, weight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Мягкий предел для сборщика памяти ядра без обрыва связи. Меньше лимит — экономнее память на ${onComputer ? 'компьютере' : 'телефоне'}. Действует при следующем включении VPN.',
                style: desc(context, 11.5),
              ),
              const SizedBox(height: 12),
              SegmentedChoice(
                height: 40,
                compact: true,
                labels: const ['Нет', '300 МБ', '450 МБ', '500 МБ'],
                icons: const [
                  Icons.circle,
                  Icons.circle,
                  Icons.circle,
                  Icons.circle,
                ],
                selected: const [
                  0,
                  300,
                  450,
                  500,
                ].indexOf(r.memoryMb).clamp(0, 3),
                onChanged: (i) => engine.setRules(
                  r.copyWith(memoryMb: const [0, 300, 450, 500][i]),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Inbound extends ConsumerWidget {
  const _Inbound();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final soft = Palette.soft(isDark(context));
    return _Sub(
      title: 'Входящие',
      children: [
        Text(
          'ТУННЕЛЬ',
          style: mono(
            context,
            11,
            colour: soft,
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        SegmentedChoice(
          height: 40,
          compact: true,
          labels: const ['mixed', 'system', 'gvisor'],
          icons: const [Icons.circle, Icons.circle, Icons.circle],
          selected: const [
            'mixed',
            'system',
            'gvisor',
          ].indexOf(r.stack).clamp(0, 2),
          onChanged: (i) => engine.setRules(
            r.copyWith(stack: const ['mixed', 'system', 'gvisor'][i]),
          ),
        ),
        _switch(
          context,
          'Строгие маршруты',
          r.strict,
          (v) => engine.setRules(r.copyWith(strict: v)),
          hint:
              'Весь трафик ${onComputer ? 'компьютера' : 'телефона'} идёт в туннель, без обходных путей.',
        ),
        _switch(
          context,
          'Фрагментация TLS',
          r.fragment,
          (v) => engine.setRules(r.copyWith(fragment: v)),
          hint:
              'Приветствие TLS отправляется частями: помогает обойти фильтры, которые читают его целиком.',
        ),
        if (defaultTargetPlatform != TargetPlatform.windows) ...[
          const SizedBox(height: 18),
          Text(
            'РАЗДАЧА',
            style: mono(
              context,
              11,
              colour: soft,
              spacing: 2.4,
              weight: FontWeight.w800,
            ),
          ),
          _switch(
            context,
            'Раздача',
            r.sharing,
            (v) => engine.setRules(r.copyWith(sharing: v)),
            hint:
                'Прокси на порту ${r.sharePort} для других устройств в локальной сети.',
          ),
          const SizedBox(height: 8),
          Text(
            'Порт раздачи',
            style: mono(context, 14, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          _TextSetting(
            initial: '${r.sharePort}',
            hint: '12334',
            keyboard: TextInputType.number,
            onDone: (v) {
              final p = int.tryParse(v.trim());
              if (p != null && p >= 1024 && p <= 65535) {
                engine.setRules(r.copyWith(sharePort: p));
              }
            },
          ),
          _hint(context, 'Порт от 1024 до 65535. Со следующего подключения.'),
          const SizedBox(height: 8),
          Text(
            'Пароль раздачи',
            style: mono(context, 14, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          _TextSetting(
            initial: r.sharePass,
            hint: 'Без пароля: прокси открыт для всех в сети',
            onDone: (v) => engine.setRules(r.copyWith(sharePass: v)),
          ),
          _hint(
            context,
            'Логин: avet. Введите его, пароль, адрес телефона и порт в настройках прокси другого устройства.',
          ),
        ],
        const SizedBox(height: 18),
        Text(
          'IPV6',
          style: mono(
            context,
            11,
            colour: soft,
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        SegmentedChoice(
          height: 40,
          compact: true,
          labels: const ['Выкл', 'Вкл', 'IPv6 первым', 'Только IPv6'],
          icons: const [Icons.circle, Icons.circle, Icons.circle, Icons.circle],
          selected: r.ipv6.clamp(0, 3),
          onChanged: (i) => engine.setRules(r.copyWith(ipv6: i)),
        ),
        _hint(
          context,
          'Выкл по умолчанию: многие серверы и сети с ним хуже. Вкл: имена в IPv4 и IPv6, IPv4 приоритетнее. Со следующего подключения.',
        ),
        const SizedBox(height: 18),
        Text(
          'МУЛЬТИПЛЕКСИРОВАНИЕ',
          style: mono(
            context,
            11,
            colour: soft,
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
        _switch(
          context,
          'Мультиплексирование',
          r.mux,
          (v) => engine.setRules(r.copyWith(mux: v)),
          hint:
              'Несколько потоков в одном соединении: страницы открываются быстрее. Не работает с Vision. Со следующего подключения.',
        ),
        _Reveal(
          show: r.mux,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              SegmentedChoice(
                height: 40,
                compact: true,
                labels: const ['h2mux', 'smux', 'yamux'],
                icons: const [Icons.circle, Icons.circle, Icons.circle],
                selected: r.muxProtocol.clamp(0, 2),
                onChanged: (i) => engine.setRules(r.copyWith(muxProtocol: i)),
              ),
              const SizedBox(height: 10),
              Text(
                'Потоков в соединении',
                style: mono(context, 13, weight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              SegmentedChoice(
                height: 40,
                compact: true,
                labels: const ['2', '4', '8', '16'],
                icons: const [
                  Icons.circle,
                  Icons.circle,
                  Icons.circle,
                  Icons.circle,
                ],
                selected: const [2, 4, 8, 16].indexOf(r.muxStreams).clamp(0, 3),
                onChanged: (i) => engine.setRules(
                  r.copyWith(muxStreams: const [2, 4, 8, 16][i]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Paper(
                  radius: 22,
                  padding: EdgeInsets.zero,
                  child: _switch(
                    context,
                    'Выравнивание (padding)',
                    r.muxPadding,
                    (v) => engine.setRules(r.copyWith(muxPadding: v)),
                    hint:
                        'Пакеты выравниваются по размеру: по длине их труднее опознать.',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A line of text for a setting: kept when the keyboard's button is pressed or the field is left.
class _TextSetting extends StatefulWidget {
  const _TextSetting({
    required this.initial,
    required this.hint,
    required this.onDone,
    this.keyboard,
  });

  final String initial;
  final String hint;
  final ValueChanged<String> onDone;
  final TextInputType? keyboard;

  @override
  State<_TextSetting> createState() => _TextSettingState();
}

class _TextSettingState extends State<_TextSetting> {
  late final TextEditingController _c = TextEditingController(
    text: widget.initial,
  );
  late final FocusNode _focus = FocusNode()
    ..addListener(() {
      if (!_focus.hasFocus) widget.onDone(_c.text.trim());
    });

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Paper(
    radius: 14,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: TextField(
      controller: _c,
      focusNode: _focus,
      keyboardType: widget.keyboard,
      onSubmitted: (v) => widget.onDone(v.trim()),
      style: mono(context, 13),
      decoration: InputDecoration(
        border: InputBorder.none,
        hintText: widget.hint,
        hintStyle: mono(context, 12, colour: Palette.soft(isDark(context))),
      ),
    ),
  );
}

/// Settings -> Start and connection: a menu of its groups.
class _Launch extends ConsumerWidget {
  const _Launch();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _MenuPage(
    title: 'Запуск и подключение',
    rows: [
      (
        Icons.bolt_rounded,
        'Автозапуск',
        onComputer
            ? 'При открытии приложения и входе в Windows'
            : 'При открытии приложения и запуске телефона',
        const _Autostart(),
      ),
      if (!onComputer)
        (
          Icons.pause_circle_outline_rounded,
          'Домашний Wi‑Fi',
          'Автопауза VPN в доверенных сетях',
          const _Pauses(),
        ),
      (Icons.lan_rounded, 'Сеть', 'MTU, исключения, «Глобально»', const _Net()),
      if (!onComputer)
        (
          Icons.verified_user_outlined,
          'Постоянная VPN (Kill Switch)',
          'Системная блокировка трафика без VPN',
          const _KillSwitch(),
        ),
      if (!onComputer)
        (
          Icons.auto_fix_high_rounded,
          'Автоматизация',
          'Samsung Routines, Tasker, MacroDroid',
          const _Automation(),
        ),
    ],
  );
}

class _Automation extends ConsumerStatefulWidget {
  const _Automation();

  @override
  ConsumerState<_Automation> createState() => _AutomationState();
}

class _AutomationState extends ConsumerState<_Automation>
    with WidgetsBindingObserver {
  static const _actions = [
    ('Включить VPN', 'CONNECT', Icons.power_settings_new_rounded),
    ('Выключить VPN', 'DISCONNECT', Icons.power_off_rounded),
    ('Переключить VPN', 'TOGGLE', Icons.sync_rounded),
  ];

  bool? _batteryFree;
  int _checkGen = 0;
  Timer? _recheckTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_checkBattery());
  }

  @override
  void dispose() {
    _recheckTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkBattery(retryIfRestricted: true));
    }
  }

  Future<void> _checkBattery({bool retryIfRestricted = false}) async {
    final gen = ++_checkGen;
    try {
      final v = await ref.read(engineProvider.notifier).batteryFree();
      if (!mounted || gen != _checkGen) return;
      if (v != _batteryFree) setState(() => _batteryFree = v);
      if (retryIfRestricted && !v) {
        _recheckTimer?.cancel();
        _recheckTimer = Timer(const Duration(milliseconds: 450), () {
          if (mounted) unawaited(_checkBattery());
        });
      }
    } catch (_) {}
  }

  static String _newKey() {
    final rng = Random.secure();
    return List.generate(
      8,
      (_) => rng.nextInt(16).toRadixString(16),
    ).join();
  }

  Widget _copyCard(
    BuildContext context, {
    required IconData icon,
    required Color accent,
    required Color soft,
    required String label,
    required String value,
    Widget? trailing,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SoftPress(
      pressedScale: 0.98,
      onTap: () {
        unawaited(Clipboard.setData(ClipboardData(text: value)));
        toast('Скопировано');
      },
      child: Paper(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: mono(context, 13, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: desc(context, 11.2),
                  ),
                ],
              ),
            ),
            ?trailing,
            const SizedBox(width: 8),
            Icon(Icons.copy_rounded, size: 17, color: soft),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final accent = (Palette.style == 4 && SoftTokens.m3)
        ? SoftTokens.accentTint(dark, Palette.mark(dark))
        : Palette.mark(dark);
    const pkg = 'app.avet';
    final key = r.automationKey;

    return _Sub(
      title: 'Автоматизация',
      children: [
        _switch(
          context,
          'Внешнее управление (Broadcast)',
          r.automation,
          (v) {
            final nextKey = v && r.automationKey.isEmpty
                ? _newKey()
                : r.automationKey;
            engine.setRules(r.copyWith(automation: v, automationKey: nextKey));
          },
          hint:
              'Разрешает Samsung Modes & Routines, Tasker и MacroDroid включать и выключать VPN по сценарию.',
        ),
        _Reveal(
          show: r.automation,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_batteryFree == false) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftPress(
                      pressedScale: 0.98,
                      onTap: () async {
                        await showBatterySheet(context, ref);
                        _recheckTimer?.cancel();
                        _recheckTimer = Timer(
                          const Duration(milliseconds: 450),
                          () {
                            if (mounted) unawaited(_checkBattery());
                          },
                        );
                      },
                      child: Paper(
                        radius: 20,
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.battery_alert_rounded,
                              size: 20,
                              color: Color(0xFFE6A23C),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Android 12+ требует «Без ограничений батареи», чтобы запускать VPN из фоновых сценариев.',
                                style: desc(context, 11.2),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: soft,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                _copyCard(
                  context,
                  icon: Icons.apps_rounded,
                  accent: accent,
                  soft: soft,
                  label: 'Пакет (Package)',
                  value: pkg,
                ),
                if (key.isNotEmpty)
                  _copyCard(
                    context,
                    icon: Icons.key_rounded,
                    accent: accent,
                    soft: soft,
                    label: 'Ключ (Extra)',
                    value: 'key:$key',
                    trailing: IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Обновить ключ',
                      icon: Icon(Icons.refresh_rounded, size: 18, color: soft),
                      onPressed: () {
                        engine.setRules(r.copyWith(automationKey: _newKey()));
                        toast('Ключ обновлён');
                      },
                    ),
                  ),
                for (final (label, suffix, icon) in _actions)
                  _copyCard(
                    context,
                    icon: icon,
                    accent: accent,
                    soft: soft,
                    label: label,
                    value: '$pkg.action.$suffix',
                  ),
                const SizedBox(height: 4),
                _hint(
                  context,
                  'В Tasker / MacroDroid выберите «Send Intent», Target: Broadcast Receiver, обязательно укажите Package: $pkg, нужный Action${key.isNotEmpty ? ' и Extra: key:$key' : ''}. Без Package Android 8+ отбрасывает запрос.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _KillSwitch extends ConsumerWidget {
  const _KillSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Sub(
    title: 'Постоянная VPN',
    children: [
      _hint(
        context,
        'Чтобы Android не пропускал трафик мимо туннеля при перезагрузке или сбое ядра, '
        'откройте системные настройки VPN, нажмите на значок шестерёнки рядом с AVET и включите '
        '«Постоянная VPN» и «Блокировать подключения без VPN».',
      ),
      const SizedBox(height: 16),
      _BigButton(
        label: 'Открыть настройки VPN',
        icon: Icons.open_in_new_rounded,
        onTap: () async {
          final ok = await ref.read(engineProvider.notifier).openVpnSettings();
          if (!ok) toast('Не удалось открыть настройки VPN');
        },
      ),
    ],
  );
}

class _Autostart extends ConsumerWidget {
  const _Autostart();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    return _Sub(
      title: 'Автозапуск',
      children: [
        _switch(
          context,
          'Подключаться при открытии',
          r.autoStart,
          (v) => engine.setRules(r.copyWith(autoStart: v)),
          hint: 'VPN включается автоматически при открытии приложения.',
        ),
        if (onComputer)
          _switch(
            context,
            'Запускать вместе с Windows',
            r.pcAutostart,
            (v) => engine.setRules(r.copyWith(pcAutostart: v)),
            hint:
                'AVET открывается значком у часов при входе в Windows и подключается.',
          ),
        if (!onComputer)
          _switch(
            context,
            'Подключаться при запуске телефона',
            r.boot,
            (v) => engine.setRules(r.copyWith(boot: v)),
            hint:
                'После перезагрузки VPN включается сам (нужно разрешение VPN). Берутся серверы последнего подключения.',
          ),
      ],
    );
  }
}

class _Pauses extends ConsumerWidget {
  const _Pauses();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final soft = Palette.soft(isDark(context));
    return _Sub(
      title: 'Домашний Wi‑Fi',
      children: [
        Text(
          'ДОВЕРЕННЫЕ СЕТИ',
          style: mono(
            context,
            11,
            colour: soft,
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        _switch(
          context,
          'Автопауза в домашнем Wi‑Fi',
          r.homePause,
          (v) => engine.setRules(r.copyWith(homePause: v)),
          hint:
              'В сохранённых сетях Wi‑Fi VPN сам ставится на паузу (трафик идёт через роутер), а при выходе из них включается обратно — работает и в фоне.',
        ),
        Text(
          r.homes.isEmpty
              ? 'Домашние сети пока не добавлены'
              : 'Сохранено сетей: ${r.homes.length}',
          style: desc(context, 12),
        ),
        const SizedBox(height: 10),
        for (final (i, h) in r.homes.indexed)
          Paper(
            radius: 14,
            padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Домашняя сеть ${i + 1} · $h',
                    style: mono(context, 13, weight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.delete_outline_rounded, color: soft),
                  onPressed: () => engine.setRules(
                    r.copyWith(
                      homes: [
                        for (final x in r.homes)
                          if (x != h) x,
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        _BigButton(
          label: 'Добавить текущий Wi‑Fi',
          icon: Icons.add_rounded,
          onTap: () async {
            final ok = await engine.addHome();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    ok
                        ? 'Сеть добавлена в домашние'
                        : 'Подключитесь к Wi‑Fi (или эта сеть уже добавлена)',
                  ),
                  duration: const Duration(seconds: 3),
                ),
              );
            }
          },
        ),
      ],
    );
  }
}

class _Net extends ConsumerStatefulWidget {
  const _Net();

  @override
  ConsumerState<_Net> createState() => _NetState();
}

class _NetState extends ConsumerState<_Net> {
  late final TextEditingController _exclude;

  @override
  void initState() {
    super.initState();
    _exclude = TextEditingController(
      text: ref.read(engineProvider).rules.excludeCidrs.join(', '),
    );
  }

  @override
  void dispose() {
    _exclude.dispose();
    super.dispose();
  }

  void _saveExclude(RuleSettings r, Engine engine) {
    final parts = _exclude.text
        .split(RegExp(r'[\s,;]+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final valid = Engine.validCidrs(parts);
    if (parts.isNotEmpty && valid.length != parts.length) {
      toast('Проверьте формат CIDR, например 10.0.0.0/8');
      return;
    }
    engine.setRules(r.copyWith(excludeCidrs: valid));
    _exclude.text = valid.join(', ');
    FocusScope.of(context).unfocus();
    toast(valid.isEmpty ? 'Исключения очищены' : 'Сохранено подсетей: ${valid.length}');
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    return _Sub(
      title: 'Сеть',
      children: [
        Text('MTU', style: mono(context, 14, weight: FontWeight.w700)),
        const SizedBox(height: 10),
        SegmentedChoice(
          height: 40,
          compact: true,
          labels: const ['авто', '1400', '1500', '9000'],
          icons: const [Icons.circle, Icons.circle, Icons.circle, Icons.circle],
          selected: const [0, 1400, 1500, 9000].indexOf(r.mtu).clamp(0, 3),
          onChanged: (i) =>
              engine.setRules(r.copyWith(mtu: const [0, 1400, 1500, 9000][i])),
        ),
        _hint(
          context,
          'Если часть сайтов не открывается, уменьшите значение. Со следующего подключения.',
        ),
        const SizedBox(height: 18),
        _switch(
          context,
          'Глобально',
          r.global,
          (v) => engine.setRules(r.copyWith(global: v)),
          hint: 'Весь трафик идёт через VPN, списки обхода отключены.',
        ),
        const SizedBox(height: 18),
        Text(
          'Исключить подсети из туннеля (CIDR)',
          style: mono(context, 14, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _exclude,
          autocorrect: false,
          style: mono(context, 13),
          decoration: const InputDecoration(
            hintText: 'Например: 10.0.0.0/8, 192.168.50.0/24',
          ),
          onSubmitted: (_) => _saveExclude(r, engine),
        ),
        const SizedBox(height: 10),
        _BigButton(
          label: 'Сохранить исключения',
          icon: Icons.check_rounded,
          onTap: () => _saveExclude(r, engine),
        ),
        _hint(
          context,
          'Указанные подсети не направляются в TUN (`route_exclude_address`). Со следующего подключения.',
        ),
        const SizedBox(height: 12),
        _hint(
          context,
          'Порт управления ядром 9090, доступен только на этом ${onComputer ? 'компьютере' : 'телефоне'}.',
        ),
      ],
    );
  }
}

class _Routing extends ConsumerWidget {
  const _Routing();

  static const _names = {
    'blockQuic': (
      'QUIC (HTTP/3)',
      'Приложения переключаются на TCP: через VPN так быстрее',
      'блокировать',
    ),
    'chinaChatDirect': (
      'WeChat и QQ напрямую',
      'WeChat, QQ и WeCom работают лучше без VPN',
      'напрямую',
    ),
    'socialProxy': (
      'Соцсети',
      'Instagram, Facebook, X и другие, закрытые в России',
      'VPN',
    ),
    'adultProxy': ('Сайты для взрослых', 'Закрытые в России', 'VPN'),
    'blockedProxy': (
      'Заблокированные',
      'Сайты и сервисы из списка блокировок',
      'VPN',
    ),
    'yandexDirect': ('Яндекс', 'Сервисы Яндекса идут напрямую', 'напрямую'),
    'marketsDirect': (
      'Маркетплейсы',
      'Ozon, Wildberries и другие российские магазины',
      'напрямую',
    ),
    'banksDirect': ('Банки', 'Российские банки: напрямую, без VPN', 'напрямую'),
    'ruAppsDirect': (
      'Российские приложения',
      'Идут напрямую, минуя VPN',
      'напрямую',
    ),
    'videoProxy': ('Видео', 'YouTube, Twitch и другие через VPN', 'VPN'),
    'storesProxy': (
      'Магазины приложений',
      'Google Play и другие через VPN',
      'VPN',
    ),
    'googleProxy': ('Google', 'Сервисы Google через VPN', 'VPN'),
    'chinaProxy': ('Китайские сервисы', 'Через VPN', 'VPN'),
    'foreignProxy': ('Зарубежные приложения', 'Через VPN', 'VPN'),
    'aiProxy': (
      'Нейросети',
      'ChatGPT, Claude, Gemini и другие через VPN',
      'VPN',
    ),
    'ruDomainsDirect': (
      'Российские домены',
      '.ru, .su, .рф и российские сервисы: напрямую',
      'напрямую',
    ),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final ink = Palette.ink(dark);
    Widget caption(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Text(
        text,
        style: mono(
          context,
          11,
          colour: soft,
          spacing: 2.4,
          weight: FontWeight.w800,
        ),
      ),
    );
    return _Sub(
      title: 'Маршрутизация',
      children: [
        if (defaultTargetPlatform == TargetPlatform.windows) ...[
          caption('ИГРЫ'),
          const _Games(),
        ],
        caption('ГДЕ ВЫ НАХОДИТЕСЬ'),
        const LandRow(),
        if (r.land.isNotEmpty) ...[
          const SizedBox(height: 10),
          _switch(
            context,
            'Маршруты для этой страны',
            r.landOn,
            (v) => unawaited(engine.setLandOn(v)),
            hint: r.landOn
                ? 'Выключите, если не нужно: маршруты станут обычными.'
                : 'Выключено: маршруты обычные, как в России.',
          ),
        ],
        if (r.away || r.shut) ...[
          AbroadNote(land: r.land),
          caption('ЧЕРЕЗ РОССИЮ'),
          for (final (key, title, hint) in const [
            ('apps', 'Российские приложения', 'Яндекс, ВК, Госуслуги и другие'),
            ('banks', 'Банки', 'Российские банки и СБП'),
            ('markets', 'Маркетплейсы', 'Ozon, Wildberries, Авито'),
            (
              'domains',
              'Сайты .ru, .su, .рф',
              'И российские сервисы вне этих зон',
            ),
          ])
            _switch(
              context,
              title,
              !r.landOff.contains(key),
              (v) => engine.setRules(
                r.copyWith(
                  landOff: v
                      ? [
                          for (final k in r.landOff)
                            if (k != key) k,
                        ]
                      : [...r.landOff, key],
                ),
              ),
              hint: hint,
            ),
          _hint(context, 'Применяется при следующем подключении.'),
        ] else ...[
          caption('ОСТАЛЬНОЙ ТРАФИК'),
          Paper(
            radius: 16,
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Icon(Icons.call_split_rounded, color: ink),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Всё остальное',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(context, 12.5, weight: FontWeight.w700),
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: SegmentedChoice(
                    height: 38,
                    compact: true,
                    labels: const ['VPN', 'Напрямую'],
                    icons: const [
                      Icons.shield_outlined,
                      Icons.arrow_outward_rounded,
                    ],
                    selected: r.restDirect ? 1 : 0,
                    onChanged: (i) =>
                        engine.setRules(r.copyWith(restDirect: i == 1)),
                  ),
                ),
              ],
            ),
          ),
        ],
        caption('ПРИЛОЖЕНИЯ'),
        Paper(
          radius: 16,
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Маршрутизация по приложениям',
                          style: mono(context, 14, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(switch (r.appMode) {
                          1 =>
                            'Выбранные приложения идут напрямую, всё остальное через VPN.',
                          2 =>
                            'Через VPN идут только выбранные приложения, всё остальное напрямую.',
                          _ =>
                            'Выберите приложения, которые идут мимо VPN или только через него.',
                        }, style: desc(context, 11.5)),
                      ],
                    ),
                  ),
                  Switch(
                    value: r.appMode != 0,
                    onChanged: (v) =>
                        engine.setRules(r.copyWith(appMode: v ? 1 : 0)),
                  ),
                ],
              ),
              if (r.appMode != 0)
                InkWell(
                  onTap: () => _open(context, const AppPicker()),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 12, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.apps.isEmpty
                                ? 'Выбрать приложения'
                                : 'Выбрано: ${r.apps.length} приложений',
                            style: mono(context, 13, weight: FontWeight.w700),
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: soft),
                      ],
                    ),
                  ),
                ),
              if (r.appMode != 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Использовать VPN только в выбранных приложениях',
                              style: mono(context, 13, weight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Весь остальной трафик идёт напрямую.',
                              style: desc(context, 11.5),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: r.appMode == 2,
                        onChanged: (v) =>
                            engine.setRules(r.copyWith(appMode: v ? 2 : 1)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (!r.away && !r.shut) ...[
          caption('ПРАВИЛА'),
          Text(
            'Правила применяются сверху вниз: решает первое подходящее.',
            style: desc(context, 11.5),
          ),
          const SizedBox(height: 10),
          _switch(
            context,
            'Маршрутизация по спискам',
            r.routingList,
            (v) => engine.setRules(r.copyWith(routingList: v)),
            hint:
                'Российские сайты и сервисы идут напрямую, заблокированные — через VPN.',
          ),
          _switch(
            context,
            'Только заблокированное через VPN',
            r.blockedOnly,
            (v) => engine.setRules(r.copyWith(blockedOnly: v)),
            hint: defaultTargetPlatform == TargetPlatform.windows
                ? 'Остальное идёт напрямую.'
                : 'Работает в Wi-Fi. В мобильной сети весь трафик идёт через VPN.',
          ),
          if (r.routingList)
            _Collapsible(
              title: 'Правила по спискам',
              subtitle:
                  '${routeGroups.length - r.groupsOff.where((k) => routeGroups.any((g) => g.key == k)).length} из ${routeGroups.length} включено',
              children: [
                for (final g in routeGroups)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(Icons.drag_handle_rounded, color: soft),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _names[g.key]?.$3 ?? '',
                                style: mono(
                                  context,
                                  11,
                                  colour: _names[g.key]?.$3 == 'блокировать'
                                      ? const Color(0xFFE8A09C)
                                      : soft,
                                ),
                              ),
                              Text(
                                _names[g.key]?.$1 ?? g.key,
                                style: mono(
                                  context,
                                  14,
                                  weight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _names[g.key]?.$2 ?? '',
                                style: desc(context, 10.5),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: !r.groupsOff.contains(g.key),
                          onChanged: (v) => engine.setRules(
                            r.copyWith(
                              groupsOff: v
                                  ? [
                                      for (final k in r.groupsOff)
                                        if (k != g.key) k,
                                    ]
                                  : [...r.groupsOff, g.key],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          _hint(context, 'Применяется при следующем подключении.'),
        ],
        caption(r.away ? 'САЙТЫ' : 'САЙТЫ И ПРИЛОЖЕНИЯ'),
        if (!r.away) ...[
          _MenuRow(
            icon: Icons.call_split_rounded,
            title: 'Свой сервер для приложений',
            subtitle: 'Лучший сервер для каждого приложения',
            onTap: () => _open(context, const _SiteServers()),
          ),
          _MenuRow(
            icon: Icons.smart_toy_outlined,
            title: 'ИИ: один сервер',
            subtitle: 'ChatGPT, Claude, Gemini и другие',
            onTap: () => _open(context, const _AiServer()),
          ),
        ],
        _MenuRow(
          icon: Icons.language_rounded,
          title: 'Направление сайтов',
          subtitle: 'Свои сайты: через VPN или напрямую',
          onTap: () => _open(context, const _UserSites()),
        ),
      ],
    );
  }
}

class _SiteServers extends ConsumerStatefulWidget {
  const _SiteServers();

  @override
  ConsumerState<_SiteServers> createState() => _SiteServersState();
}

class _SiteServersState extends ConsumerState<_SiteServers> {
  @override
  void initState() {
    super.initState();
    AppNames.loadInstalledLabels().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final soft = Palette.soft(isDark(context));
    final available = [
      for (final e in serviceNames.entries)
        if (!r.removedServices.contains(e.key)) e.key,
      for (final pkg in r.customApps) 'app-$pkg',
    ];
    final ordered = [
      ...r.siteOrder.where(available.contains).toSet(),
      ...available.where((key) => !r.siteOrder.contains(key)),
    ];
    return _Sub(
      title: 'Свой сервер для приложений',
      children: [
        _switch(
          context,
          defaultTargetPlatform == TargetPlatform.windows
              ? 'Свой сервер для каждого приложения'
              : 'Wi-Fi: свой сервер для каждого приложения',
          r.siteGroups,
          (v) => engine.setRules(r.copyWith(siteGroups: v)),
          hint:
              'Instagram, Telegram, YouTube и другие получают свой лучший сервер, а не общий.',
        ),
        if (!(defaultTargetPlatform == TargetPlatform.windows))
          _switch(
            context,
            'LTE: свой сервер для каждого приложения',
            r.siteGroupsLte,
            (v) => engine.setRules(r.copyWith(siteGroupsLte: v)),
            hint:
                'То же для мобильной сети. Переключается и кнопкой на главном экране.',
          ),
        _Reveal(
          show: r.siteGroups || r.siteGroupsLte,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Text(
                'Менять сервер, если другой быстрее на',
                style: mono(context, 14, weight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              SegmentedChoice(
                height: 40,
                compact: true,
                labels: const ['40 мс', '80 мс', '150 мс'],
                icons: const [Icons.circle, Icons.circle, Icons.circle],
                selected: const [40, 80, 150].indexOf(r.siteTol).clamp(0, 2),
                onChanged: (i) =>
                    engine.setRules(r.copyWith(siteTol: const [40, 80, 150][i])),
              ),
              _hint(
                context,
                'Чем больше значение, тем реже смена сервера и меньше обрывов.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'НА ГЛАВНОЙ (до шести)',
          style: mono(
            context,
            11,
            colour: soft,
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: ordered.length,
          onReorder: (oldIndex, newIndex) {
            final next = [...ordered];
            if (newIndex > oldIndex) newIndex--;
            next.insert(newIndex, next.removeAt(oldIndex));
            engine.setRules(
              r.copyWith(
                siteOrder: next,
                homeSites: next.where(r.homeSites.contains).toList(),
              ),
            );
          },
          itemBuilder: (context, index) {
            final key = ordered[index];
            return ListTile(
              key: ValueKey(key),
              contentPadding: EdgeInsets.zero,
              leading: Checkbox(
                activeColor: Palette.red,
                value: r.homeSites.contains(key),
                onChanged: (v) {
                  final selected = {...r.homeSites};
                  if (v == true) {
                    if (selected.length >= 6) return;
                    selected.add(key);
                  } else {
                    selected.remove(key);
                  }
                  engine.setRules(
                    r.copyWith(
                      homeSites: ordered.where(selected.contains).toList(),
                    ),
                  );
                },
              ),
              title: Text(
                serviceNames[key] ?? AppNames.label(key.substring(4)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono(context, 14, weight: FontWeight.w700),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Удалить',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => engine.setRules(
                      r.copyWith(
                        homeSites: r.homeSites
                            .where((item) => item != key)
                            .toList(),
                        siteOrder: ordered
                            .where((item) => item != key)
                            .toList(),
                        customApps: key.startsWith('app-')
                            ? r.customApps
                                  .where((pkg) => pkg != key.substring(4))
                                  .toList()
                            : r.customApps,
                        removedServices: key.startsWith('app-')
                            ? r.removedServices
                            : [...r.removedServices, key],
                      ),
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Icon(Icons.drag_handle_rounded, color: soft),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        _BigButton(
          label: 'Добавить приложение',
          icon: Icons.add_rounded,
          onTap: () => _open(context, const AppPicker(custom: true)),
        ),
        _hint(
          context,
          'Каждое добавленное приложение получает свой лучший сервер. Работает, пока включён режим выше. Со следующего подключения.',
        ),
      ],
    );
  }
}

/// "Направление сайтов": sites the user sends through the VPN or direct by hand (the domain and its subdomains).
class _UserSites extends ConsumerStatefulWidget {
  const _UserSites();

  @override
  ConsumerState<_UserSites> createState() => _UserSitesState();
}

class _UserSitesState extends ConsumerState<_UserSites> {
  final _domain = TextEditingController();
  bool _vpn = true;
  String? _error;

  @override
  void dispose() {
    _domain.dispose();
    super.dispose();
  }

  static final _valid = RegExp(
    r'^(?=.{3,253}$)([a-z0-9а-яё]([a-z0-9а-яё-]{0,61}[a-z0-9а-яё])?\.)+[a-z0-9а-яё-]{2,}$',
  );

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    void add() {
      var raw = _domain.text.trim().toLowerCase();
      raw = raw.replaceFirst(RegExp(r'^[a-z]+://'), '');
      // Support IPv4, IPv6 and CIDR subnets (e.g. 1.1.1.1, 192.168.31.1, 10.20.0.0/16, 2001:db8::/32)
      // alongside domain names.
      final cidr = Rules.cidrOf(raw);
      final String d;
      if (cidr != null) {
        d = raw.contains('/')
            ? cidr
            : (InternetAddress.tryParse(raw)?.address ?? cidr);
      } else {
        var host = raw.split('/').first;
        host = host
            .replaceFirst(RegExp(r'^\*?\.?'), '')
            .replaceFirst(RegExp(r'^www\.'), '');
        if (!_valid.hasMatch(host)) {
          setState(
            () => _error =
                'Введите домен, IP или подсеть (например example.com или 1.1.1.1)',
          );
          return;
        }
        d = host;
      }
      final now = [
        for (final u in r.userSites)
          if (u['d'] != d) u,
        {'d': d, 'vpn': _vpn},
      ];
      engine.setRules(r.copyWith(userSites: now));
      _domain.clear();
      setState(() => _error = null);
      FocusScope.of(context).unfocus();
    }

    Widget plate(List<Widget> kids) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: Palette.style == 4
            ? SoftTokens.raisedDeco(dark, radius: 24)
            : BoxDecoration(
                color: Palette.plate(dark),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Palette.ink(dark).withValues(alpha: .28)),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: kids,
        ),
      ),
    );
    return _Sub(
      title: 'Направление сайтов',
      children: [
        plate([
          Text(
            'Добавить сайт',
            style: mono(context, 14.5, weight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Правило действует на домен и все его поддомены: example.com включает mail.example.com.',
            style: desc(context, 11.5),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _domain,
            keyboardType: TextInputType.url,
            autocorrect: false,
            style: mono(context, 13),
            onSubmitted: (_) => add(),
            decoration: InputDecoration(
              hintText: 'example.com',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 12),
          SegmentedChoice(
            height: 40,
            labels: const ['Через VPN', 'Напрямую'],
            icons: const [Icons.vpn_key_rounded, Icons.north_east_rounded],
            selected: _vpn ? 0 : 1,
            onChanged: (i) => setState(() => _vpn = i == 0),
          ),
          const SizedBox(height: 4),
          const SizedBox(height: 12),
          _BigButton(
            label: 'Добавить сайт',
            icon: Icons.add_rounded,
            onTap: add,
          ),
        ]),
        if (r.userSites.isNotEmpty)
          plate([
            for (final (i, u) in r.userSites.indexed) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  color: Palette.ink(dark).withValues(alpha: .14),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${u['d']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mono(context, 14, weight: FontWeight.w700),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => engine.setRules(
                        r.copyWith(
                          userSites: [
                            for (final x in r.userSites)
                              if (x['d'] == u['d'])
                                {'d': x['d'], 'vpn': x['vpn'] == false}
                              else
                                x,
                          ],
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: u['vpn'] != false
                              ? Palette.red.withValues(alpha: .14)
                              : Colors.transparent,
                          border: Border.all(
                            color: u['vpn'] != false
                                ? Palette.red
                                : Palette.ink(dark).withValues(alpha: .4),
                          ),
                        ),
                        child: Text(
                          u['vpn'] != false ? 'через VPN' : 'напрямую',
                          style: mono(context, 11.5, weight: FontWeight.w800),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => engine.setRules(
                        r.copyWith(
                          userSites: [
                            for (final x in r.userSites)
                              if (x['d'] != u['d']) x,
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ]),
        _hint(
          context,
          'Эти сайты обрабатываются раньше остальных правил. Нажмите «через VPN» или «напрямую», чтобы переключить. Со следующего подключения.',
        ),
      ],
    );
  }
}

/// The countries a network's servers are in, each with the best ping of its servers (the whitelist servers for mobile data).
List<({String code, ServerName name, int? delay, String subs})> _countriesOf(
  EngineState s,
  bool lte,
) {
  final best = <String, int?>{};
  final names = <String, ServerName>{};
  // the subscriptions each country has servers in, as letters (S: Sigma, C: ChillGuy)
  final letters = <String, List<String>>{};
  for (final x in s.servers) {
    final tag = '${x['tag']}';
    if (Networks.isMobileOnly(tag) != lte) continue;
    final code = Engine.countryOf(tag);
    if (code == null) continue;
    names.putIfAbsent(code, () => ServerName.of(tag));
    final sub = shortSub(s.providers[tag] ?? '');
    if (sub.isNotEmpty) {
      final l = sub[0];
      final list = letters.putIfAbsent(code, () => []);
      if (!list.contains(l)) list.add(l);
    }
    final d = s.states
        .where((e) => e.tag == tag)
        .map((e) => e.delay)
        .firstOrNull;
    if (!best.containsKey(code) ||
        (d != null && (best[code] == null || d < best[code]!))) {
      best[code] = d;
    }
  }
  final list =
      [
        for (final e in best.entries)
          (
            code: e.key,
            name: names[e.key]!,
            delay: e.value,
            // only when there are several subscriptions: a letter each
            subs:
                s.subs.where((x) => x.enabled).length > 1 &&
                    (letters[e.key]?.isNotEmpty ?? false)
                ? ' (${letters[e.key]!.join(', ')})'
                : '',
          ),
      ]..sort((a, b) {
        if (a.delay != null && b.delay != null) {
          return a.delay!.compareTo(b.delay!);
        }
        if (a.delay != null) return -1;
        if (b.delay != null) return 1;
        return a.name.title.compareTo(b.name.title);
      });
  return list;
}

/// A country for one place of a network's list (the main one, a backup): a sheet of the countries with their pings.
Future<void> _pickCountry(
  BuildContext context,
  WidgetRef ref, {
  required bool lte,
  required int slot,
}) {
  final engine = ref.read(engineProvider.notifier);
  final s = ref.read(engineProvider);
  final list = _countriesOf(s, lte);
  final r = s.rules;
  final prefs = [...(lte ? r.aiLte : r.aiWifi)];
  void set(List<String> now) =>
      engine.setRules(lte ? r.copyWith(aiLte: now) : r.copyWith(aiWifi: now));
  return _rowsSheet(
    context,
    slot == 0 ? 'Основная страна' : 'Запасная страна $slot',
    [
      (
        icon: Icons.auto_mode_rounded,
        text: 'Авто (по пингу)',
        danger: false,
        onTap: () {
          if (slot < prefs.length) {
            prefs.removeAt(slot);
            set(prefs);
          }
        },
      ),
      for (final c in list)
        (
          icon: Icons.flag_outlined,
          text:
              '${c.name.country}${c.subs}${c.delay == null ? '' : '  ·  ${c.delay} мс'}',
          danger: false,
          onTap: () {
            final now = [
              for (final p in prefs)
                if (p != c.code) p,
            ];
            now.insert(slot.clamp(0, now.length), c.code);
            set(now.take(3).toList());
          },
        ),
    ],
  );
}

class _AiServer extends ConsumerWidget {
  const _AiServer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // (built again only when what the page shows changes: see [EngineState.settled])
    ref.watch(engineProvider.select((e) => e.settled));
    final s = ref.read(engineProvider);
    final r = s.rules;
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final ink = Palette.ink(dark);

    Widget slotTile(bool lte, int slot, List<String> prefs) {
      final code = slot < prefs.length ? prefs[slot] : null;
      final item = code == null
          ? null
          : _countriesOf(s, lte).where((c) => c.code == code).firstOrNull;
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () =>
            unawaited(_pickCountry(context, ref, lte: lte, slot: slot)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  '${slot + 1}',
                  style: mono(
                    context,
                    13,
                    colour: soft,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
              if (item != null) ...[
                flagMark(item.name.flag, width: 30),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  item == null
                      ? (code ?? 'Авто (по пингу)')
                      : '${item.name.country}${item.subs}',
                  style: mono(context, 14, weight: FontWeight.w700),
                ),
              ),
              if (item?.delay != null)
                Text(
                  '${item!.delay} мс',
                  style: mono(context, 12.5, weight: FontWeight.w800),
                ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: soft),
            ],
          ),
        ),
      );
    }

    Widget network(bool lte) {
      final prefs = lte ? r.aiLte : r.aiWifi;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          decoration: Palette.style == 4
              ? SoftTokens.raisedDeco(dark, radius: 24)
              : BoxDecoration(
                  color: Palette.plate(dark),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: ink.withValues(alpha: .28)),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    lte
                        ? Icons.signal_cellular_alt_rounded
                        : Icons.wifi_rounded,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    onComputer
                        ? 'Страны'
                        : lte
                        ? 'Мобильная сеть'
                        : 'Wi-Fi',
                    style: mono(context, 14.5, weight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                lte
                    ? 'Страны из белых списков (БС): работает первая отвечающая, остальные запасные.'
                    : 'Работает первая отвечающая страна, остальные запасные.',
                style: desc(context, 11),
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < 3; i++) ...[
                if (i > 0)
                  Divider(height: 1, color: ink.withValues(alpha: .14)),
                slotTile(lte, i, prefs),
              ],
            ],
          ),
        ),
      );
    }

    return _Sub(
      title: 'ИИ: один сервер',
      children: [
        _switch(
          context,
          'ИИ: один сервер для всех',
          r.aiGroup,
          (v) => engine.setRules(r.copyWith(aiGroup: v)),
          hint:
              'ChatGPT, Claude, Gemini и другие держатся одного адреса: смену они не любят.',
        ),
        if (r.aiGroup) ...[
          const SizedBox(height: 8),
          network(false),
          if (!(defaultTargetPlatform == TargetPlatform.windows)) network(true),
        ],
        _hint(
          context,
          defaultTargetPlatform == TargetPlatform.windows
              ? 'Без выбора сервер подбирается по пингу. Со следующего подключения.'
              : 'Основная и запасные страны выбираются отдельно для каждой сети. Без выбора сервер подбирается по пингу. Со следующего подключения.',
        ),
      ],
    );
  }
}

class _Ads extends ConsumerStatefulWidget {
  const _Ads();

  @override
  ConsumerState<_Ads> createState() => _AdsState();
}

class _AdsState extends ConsumerState<_Ads> {
  final _domain = TextEditingController();

  @override
  void dispose() {
    _domain.dispose();
    super.dispose();
  }

  static final _valid = RegExp(
    r'^(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}$',
  );

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final soft = Palette.soft(isDark(context));
    void add() {
      var d = _domain.text.trim().toLowerCase();
      d = d.replaceFirst(RegExp(r'^[a-z]+://'), '').split('/').first;
      if (!_valid.hasMatch(d)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Введите домен, например example.com'),
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }
      if (!r.adAllow.contains(d)) {
        engine.setRules(r.copyWith(adAllow: [...r.adAllow, d]));
      }
      _domain.clear();
    }

    final on = r.adLevel > 0;
    return _Sub(
      title: 'Реклама',
      children: [
        Text(
          'ДОП. ЗАЩИТА',
          style: mono(
            context,
            11,
            colour: soft,
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Paper(
          radius: 18,
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          onTap: () => _open(context, const _ServersSettings()),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, color: Palette.ink(isDark(context))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WARP, Psiphon, цепочка',
                      style: mono(context, 14, weight: FontWeight.w700),
                    ),
                    Text(
                      r.chain.isEmpty ? 'Выключена' : 'Цепочка включена',
                      style: desc(context, 11),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: soft),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'РЕКЛАМА',
          style: mono(
            context,
            11,
            colour: soft,
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Блокировка работает во всех приложениях: домены из списков не открываются. Если что-то сломалось, добавьте домен в исключения ниже.',
          style: desc(context, 11),
        ),
        const SizedBox(height: 10),
        _switch(
          context,
          'Блокировать рекламу',
          on,
          (v) => engine.setRules(r.copyWith(adLevel: v ? 2 : 0)),
          hint:
              'Рекламные домены. Строже уровень: больше списков и выше риск поломок.',
          icon: Icons.block_rounded,
        ),
        if (on) ...[
          const SizedBox(height: 4),
          SegmentedChoice(
            height: 40,
            compact: true,
            labels: const ['Мягко', 'Обычно', 'Строго'],
            icons: const [Icons.circle, Icons.circle, Icons.circle],
            selected: (r.adLevel - 1).clamp(0, 2),
            onChanged: (i) => engine.setRules(r.copyWith(adLevel: i + 1)),
          ),
          _hint(context, switch (r.adLevel) {
            1 => 'Один список: минимум блокировок, сайты ломаются реже.',
            3 =>
              'Три списка: максимум блокировок, выше риск поломок сайтов и приложений.',
            _ => 'Два списка: баланс между защитой и совместимостью.',
          }),
        ],
        const SizedBox(height: 8),
        _switch(
          context,
          'Защита от фишинга и вредоносных сайтов',
          r.phishing,
          (v) => engine.setRules(r.copyWith(phishing: v)),
          hint:
              'Блокирует мошеннические и заражённые сайты, обычные не затрагивает.',
          icon: Icons.gpp_good_rounded,
        ),
        _switch(
          context,
          'Майнеры',
          r.miners,
          (v) => engine.setRules(r.copyWith(miners: v)),
          hint: 'Блокирует сайты, которые майнят криптовалюту на устройстве.',
          icon: Icons.memory_rounded,
        ),
        const SizedBox(height: 18),
        Text(
          'ИСКЛЮЧЕНИЯ',
          style: mono(
            context,
            11,
            colour: soft,
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
        _hint(
          context,
          'Домен и его поддомены не блокируются. Введите адрес и нажмите «+».',
        ),
        const SizedBox(height: 10),
        Paper(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _domain,
                  onSubmitted: (_) => add(),
                  style: mono(context, 13),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: 'example.com',
                    hintStyle: mono(context, 13, colour: soft),
                  ),
                ),
              ),
              IconButton(icon: const Icon(Icons.add_rounded), onPressed: add),
            ],
          ),
        ),
        for (final d in r.adAllow)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(d, style: mono(context, 13, weight: FontWeight.w700)),
            trailing: IconButton(
              icon: Icon(Icons.close_rounded, color: soft),
              onPressed: () => engine.setRules(
                r.copyWith(
                  adAllow: [
                    for (final x in r.adAllow)
                      if (x != d) x,
                  ],
                ),
              ),
            ),
          ),
        _hint(context, 'Применяется при следующем подключении.'),
      ],
    );
  }
}

/// The core's journal: the last lines of what it wrote.
/// One line of the core's journal.
class _LogLine {
  _LogLine(this.level, this.time, this.source, this.text);

  final String level;
  final String time;
  final String source;
  final String text;

  static final _re = RegExp(
    r'^\+\d{4} \d{4}-\d{2}-\d{2} (\d{2}:\d{2}:\d{2}) (\w+) (?:\[[^\]]*\] )?(?:([\w/\[\]\-. ]+?): )?(.*)$',
  );

  static _LogLine? parse(String line) {
    final m = _re.firstMatch(line);
    if (m == null) return null;
    return _LogLine(
      m.group(2)!.toLowerCase(),
      m.group(1)!,
      m.group(3) ?? 'core',
      m.group(4) ?? '',
    );
  }
}

/// The core's journal: its lines with the level, the source and the time, a filter, the level of what is kept.
class _Logs extends ConsumerStatefulWidget {
  const _Logs();

  @override
  ConsumerState<_Logs> createState() => _LogsState();
}

class _LogsState extends ConsumerState<_Logs> {
  String _filter = '';
  String _show = 'all';
  bool _paused = false;
  List<_LogLine> _lines = const [];

  File? get _file {
    final dir = ref.read(engineProvider.notifier).dir;
    return dir == null ? null : File('$dir/box.log');
  }

  void _load() {
    final f = _file;
    if (f == null || !f.existsSync()) {
      _lines = const [];
      return;
    }
    final raw = f.readAsLinesSync();
    final tail = raw.skip(raw.length > 600 ? raw.length - 600 : 0);
    _lines = [for (final l in tail) ?_LogLine.parse(l)].reversed.toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    if (!_paused) _load();
    final shown = [
      for (final l in _lines)
        if ((_show == 'all' ||
                (_show == 'smart'
                    ? l.text.contains('smart[')
                    : l.level == _show)) &&
            (_filter.isEmpty ||
                l.text.toLowerCase().contains(_filter.toLowerCase()) ||
                l.source.toLowerCase().contains(_filter.toLowerCase())))
          l,
    ].take(200).toList();
    Color levelColour(String level) => switch (level) {
      'error' || 'fatal' || 'panic' => Palette.alert,
      'warn' || 'warning' => const Color(0xFFE8A33D),
      _ => soft,
    };
    Widget chip(String label, bool on, VoidCallback tap) => GestureDetector(
      onTap: tap,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: Palette.style == 4
            ? (on
                  ? SoftTokens.pillDeco(dark, radius: 14)
                  : SoftTokens.recessedDeco(dark, radius: 14))
            : BoxDecoration(
                color: on
                    ? Palette.ink(dark).withValues(alpha: .14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Palette.ink(dark).withValues(alpha: .35)),
              ),
        child: Text(label, style: mono(context, 11.5, weight: FontWeight.w700)),
      ),
    );
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            'Логи',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: Palette.style == 4
                      ? SoftTokens.recessedDeco(dark, radius: 12)
                      : BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Palette.ink(dark).withValues(alpha: .3),
                          ),
                        ),
                  child: Text('Буфер 600', style: desc(context, 10.5)),
                ),
                IconButton(
                  icon: Icon(
                    _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  ),
                  onPressed: () => setState(() => _paused = !_paused),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () {
                    _file?.writeAsStringSync('');
                    setState(() => _lines = const []);
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text: [
                          for (final l in shown)
                            '${l.time} ${l.level} ${l.source}: ${l.text}',
                        ].join('\n'),
                      ),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Журнал скопирован'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text(
                      'Журнал пуст',
                      style: mono(context, 13, colour: soft),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      color: Palette.ink(dark).withValues(alpha: .1),
                    ),
                    itemBuilder: (context, i) {
                      final l = shown[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  l.level,
                                  style: mono(
                                    context,
                                    11,
                                    colour: levelColour(l.level),
                                    weight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    l.source,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: mono(
                                      context,
                                      11.5,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(l.time, style: desc(context, 10.5)),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(l.text, style: desc(context, 11.5)),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Paper(
              radius: 14,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                onChanged: (v) => setState(() => _filter = v),
                style: mono(context, 13),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Фильтр',
                  hintStyle: mono(context, 13, colour: soft),
                  icon: Icon(Icons.search_rounded, color: soft),
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                for (final (v, label) in const [
                  ('all', 'Все'),
                  ('smart', 'Смены сервера'),
                  ('error', 'error'),
                  ('warn', 'warn'),
                  ('info', 'info'),
                ])
                  chip(label, _show == v, () => setState(() => _show = v)),
                const SizedBox(width: 8),
                for (final (v, label) in const [
                  ('warn', 'Ядро: warn'),
                  ('info', 'Ядро: info'),
                  ('debug', 'Ядро: debug'),
                ])
                  chip(
                    label,
                    r.logLevel == v,
                    () => engine.setRules(r.copyWith(logLevel: v)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 120),
        ],
      ),
    );
  }
}

class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    Widget entry(String version, String date, String text, bool current) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: current ? Palette.red : soft.withValues(alpha: .6),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    version,
                    style: mono(context, 14, weight: FontWeight.w800),
                  ),
                  const SizedBox(width: 10),
                  Text(date, style: desc(context, 12)),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 22),
                child: Text(text, style: desc(context, 11.5)),
              ),
            ],
          ),
        );
    return _Sub(
      title: 'О программе',
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Container(
              width: 120,
              height: 120,
              alignment: Alignment.center,
              decoration: Palette.style == 4
                  ? SoftTokens.raisedDeco(dark, radius: 28)
                  : BoxDecoration(
                      color: Palette.plate(dark),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: Palette.ink(dark).withValues(alpha: .2),
                      ),
                    ),
              child: const AppWordmark(height: 36),
            ),
            const SizedBox(width: 20),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('AVET', style: mono(context, 22, weight: FontWeight.w800)),
                const SizedBox(height: 4),
                ValueListenableBuilder<String>(
                  valueListenable: Updates.versionName,
                  builder: (context, v, _) => Text(
                    'Версия ${v.isEmpty ? '2.0' : v}',
                    style: mono(context, 13, weight: FontWeight.w700),
                  ),
                ),
                Text('Ядро: sing-box', style: desc(context, 11.5)),
                Text('by aramikkk', style: desc(context, 11.5)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),
        // the developer can be thanked on a card: at the top, in the accent
        const _Thanks(),
        const SizedBox(height: 14),
        const UpdateBlock(),
        const SizedBox(height: 14),
        Text(
          'ЧТО НОВОГО',
          style: mono(
            context,
            11,
            colour: soft,
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        entry(
          '2.3.87',
          '01.01',
          'Обновлено ядро sing-box 1.14.13: стабильнее переключения между Wi‑Fi и мобильной сетью и меньше размер приложения. Появились избранные серверы (★) во всех темах и режим «Только избранные серверы» в Автовыборе с сохранением работы на LTE. В «Соединениях» и «Топологии» теперь видна причина маршрута, в Настройках — статус ограничений батареи и внешняя автоматизация (Samsung Routines, Tasker, MacroDroid, выключена по умолчанию и защищена ключом). Расширен список доменов Claude, улучшена совместимость с новыми подписками и доставка пушей по Wi‑Fi. Обновлён AVET Mini 1.0.6.',
          true,
        ),
        entry(
          '2.3.86',
          '30.12',
          'Обновлено ядро sing-box 1.14.12 и улучшена работа протокола XHTTP. Устранены долгие загрузки в мессенджерах и MAX после сна телефона без обрыва активных звонков. Добавлены плавные анимации и скраббинг графиков, раскрывающиеся карточки в «Соединениях», шторка деталей в «Трафике» и кэш иконок приложений для мгновенного запуска. Обновлён AVET Mini 1.0.5.',
          false,
        ),
        entry(
          '2.3.85',
          '29.12',
          'На главном экране Sand появились 3 компактные пилюли быстрого переключения стран с плавной анимацией без дублирования текущей страны. Графики скорости и пинга стали ровнее и нагляднее, а в режиме «Без акцента» логотип и иконка получили спокойный графитовый оттенок.',
          false,
        ),
        entry(
          '2.3.84',
          '28.12',
          'Улучшена работа Gemini и приложения Google через ИИ-группу: неподдерживаемые страны исключаются автоматически, а при сбое одного сервера AVET сам подбирает рабочий.',
          false,
        ),
        entry(
          '2.3.83',
          '28.12',
          'По умолчанию включён чистый монохромный стиль Sand в стиле Material 3. Обновлена «Статистика» с двумя карточками скорости и пинга, кнопка питания стала круглой, а нижняя панель — компактнее. Обновлён AVET Mini 1.0.4.',
          false,
        ),
        entry(
          '2.3.82',
          '27.12',
          'Большое обновление стабильности: на Windows исправлено автообновление и вызов окна из трея, на Android — совместная работа «Постоянной VPN» и «Домашнего Wi‑Fi», автоподъём после обновления и обновлённая плитка в шторке. Исправлены переключатели групп маршрутизации, ввод IP-адресов и подсетей в правилах сайтов и защита пароля раздачи при импорте резервной копии. Обновлён AVET Mini 1.0.3.',
          false,
        ),
        entry(
          '2.3.81',
          '26.12',
          'Обновлён блок включения в стиле Sand на телефонах, планшетах и ПК: режимы сверху, кнопка по центру и шкалы скорости по бокам. Ускорена доставка пуш-уведомлений в спящем режиме и доработан повторный автоподбор сервера при тормозах. На Windows окно подстраивается под масштаб экрана и запускается без белого мерцания.',
          false,
        ),
        entry(
          '2.3.80',
          '25.12',
          'Появился фоновый «Домашний Wi‑Fi» с автопаузой дома и включением при выходе, а в уведомлении — кнопка «Другой сервер». Добавлены 4 виджета Android с поддержкой всех 5 тем, резервное копирование настроек в файл .avet, обновлённая «Топология» и расширенное меню трея на Windows.',
          false,
        ),
        entry(
          '2.3.79',
          '23.12',
          'Улучшено обновление подписок (не тратятся лишние слоты устройств у провайдера, рабочие серверы сохраняются при сбое сети), снижен расход памяти, убраны скачки при переключениях Wi‑Fi ↔ LTE и стабилизирован замер отдачи на мобильной сети.',
          false,
        ),
        entry(
          '2.3.78',
          '22.12',
          'Устранены подтормаживания при переключении вкладок (плавные 120 Гц), стиль Sand стал темой по умолчанию и получил панорамный режим для планшетов, складных экранов, ПК и автомагнитол. Обновлено ядро sing-box 1.14.10, добавлена смена цвета иконки для всех акцентов, проверка DNS и долгое нажатие на ⚡ для проверки спящих серверов.',
          false,
        ),
        entry(
          '2.3.77',
          '21.12',
          'Новый стиль «Sand» (Темы → Стиль): симметричный дуэт двух матовых скульптурных блоков на сплошном фоне (тёплый песочный камень днём и матовый базальт ночью), мягкая типографика Manrope, шкала доставки и потерь пакетов, плавная анимация пинга, двойной ступенчатый обод диска питания с переключателем режимов внизу и единое оформление всех разделов.',
          false,
        ),
        entry(
          '2.3.76',
          '21.12',
          'Ускоренное переключение «Авто» при высоком пинге и чередующихся таймаутах — в открытом приложении, в фоне и в группах мульти-серверов (включая свои приложения). Настройка «Лимит памяти ядра» на Android теперь честно применяет выбранный предел (300 / 450 / 500 МБ). Тема «Без акцента» стала чисто чёрной днём и белой ночью без синевы на LTE. В ручных правилах «Сайты» поддерживаются IP-адреса и подсети (CIDR), а на LTE фоновые обращения к домашней сети 192.168.x.x сразу отклоняются без 5-секундных зависаний.',
          false,
        ),
        entry(
          '2.3.69',
          '09.12',
          'Цвет акцента выбирается одной полосой: нажмите на неё и прокручивайте вверх или вниз. Добавлено десять новых цветов. В Atlas есть переключатель «Мягкий оттенок»: акцент становится спокойнее и темнее. В AVET Mini появились пять оформлений со своими фонами.',
          false,
        ),
        entry(
          '2.3.68',
          '08.12',
          'Появился AVET для Windows 10 и 11 и лёгкая версия AVET Mini. С выключенным экраном фоновые замеры идут в десять раз реже: батарея расходуется меньше. Уведомление не врёт, пока приложение свёрнуто, а VPN, включённый из шторки, приложение сразу видит. Карточка с кнопкой включения есть и до первого подключения. Тонкие линии между вкладками, мульти-серверами и режимами.',
          false,
        ),
        entry(
          '2.3.61',
          '07.12',
          'Широкие экраны переделаны: на разложенном складном карточка посередине и другие серверы по бокам, в машине страны и карточка слева, карта справа. На главной (Atlas) кнопка «обновить подписки» рядом с настройками, нажатие на AVET открывает «О программе». Вкладки переключаются коротким свайпом. Цифры пинга не дёргаются из-за пары миллисекунд, опрос раз в 5 секунд. После обновления подписки сохраняются выключенные страны. Список соединений не разрастается за несколько дней. Мульти серверы на новой установке выключены. Ядро обновлено до sing-box 1.14.7.',
          false,
        ),
        entry(
          '2.3.49',
          '05.12',
          'Вы в другой стране? Выберите её в «Маршрутизации»: всё пойдёт напрямую, а российские приложения, банки, маркетплейсы и сайты .ru через VPN-сервер в России. Для Китая, Ирана, Туркменистана и Мьянмы наоборот: всё через VPN, местные сайты напрямую. Если это не нужно, есть переключатель. Когда сеть телефона в другой стране, главная сама предложит сменить маршруты. На карте можно выбрать город другой страны или найти любой поиском. Выключенная кнопка VPN стала крупнее и мягко пульсирует.',
          false,
        ),
        entry(
          '2.3.41',
          '04.12',
          'Список серверов (Atlas) переделан: открывается снизу, серверы по странам, крупные карточки. Город на карте можно выбрать вручную: нажмите на него. Новая нижняя панель в цвет темы. Замер скорости по нажатию полный, без урезания. Топология в оттенках акцентного цвета. Карточка на главной один раз пульсирует, когда «Авто» переходит на другой сервер. Прокрутка и переключение вкладок легче. Если обновление не даёт установиться (например, в машине), файл можно сохранить в «Загрузки».',
          false,
        ),
        entry(
          '2.3.27',
          '04.12',
          'Замеры скорости идут только пока приложение на экране и берут не больше 15 МБ через VPN и напрямую. Спящие серверы снова спят: при открытии все проверяются не чаще раза в 15 минут. Мульти-серверы пингуются реже, главная меньше нагружает телефон. Место на карте берётся свежее: деревня по дороге и подменённый сигнал спутников больше не держат точку. Суперлайт без старой панели. Включена раздача: на главной адрес и порт для другого устройства. В нижней панели у открытой вкладки только название.',
          false,
        ),
        entry(
          '2.3.14',
          '02.12',
          'Серверы белых списков без своей страны стоят на карте в разных частях Европы: «Ёлка», «Обход» и «Антиглушилка» каждая в своём месте. «Вручную → Авто» показывается сразу, а карточка пульсирует, пока выбор не вернётся в «Авто».',
          false,
        ),
        entry(
          '2.3.12',
          '02.12',
          'Широкие экраны (машина, раскрытый складной телефон, телефон на боку): блоки слева, карта справа во всю высоту, панель вкладок под блоками. Подписи на карте не вылезают за край и не лезут друг на друга. Окно «Серверы» спокойнее: «БС» сказано один раз в подписи, строки без тяжёлых контуров. Замер скорости не мешает смене сервера. Установка обновления пробует запасные способы и называет причину, если не вышло.',
          false,
        ),
        entry(
          '2.3.3',
          '02.12',
          'Маршрутизация по приложениям: под списком приложений отдельное правило «Использовать VPN только в выбранных приложениях», весь остальной трафик идёт напрямую. Новые акценты: «Без акцента» (чёрный днём, белый ночью) и зелёный «Терминал». Заставка и фон иконки ровного холодного цвета, логотип на карте Atlas. Колода серверов листается быстрее и сортируется по пингу, подписи на карте больше не наезжают друг на друга.',
          false,
        ),
        entry(
          '2.3.0',
          '02.12',
          'Подписки вроде Atlanta, где одна страна это несколько серверов, больше не раздуваются: сервер и его запасной через мост, без лишних записей. Если сервер отвечает на пинг, но не пропускает трафик, AVET уходит с него сам, быстрее и в фоне тоже, а ядро 30 минут не возвращается на него. Подписка добавлена или включена: ядро перезапускается и страны сразу видны. DNS для прямых сайтов у телефона. Подписку теперь можно добавить по QR-коду, огромные публичные списки не ломают подключение (лимит 300 серверов на подписку). Atlas: красный пинг, подписка и протокол над страной, ровный холодный старт, точная секунда в «В сети». DNS только Google и Cloudflare с запасными.',
          false,
        ),
        entry(
          '2.1.2',
          '01.12',
          'Заметный блок обновления: яркая карточка с кнопкой «Скачать и установить» и прогрессом загрузки. Проверка обновлений работает и на мобильной сети с белыми списками. Полная история версий здесь.',
          false,
        ),
        entry(
          '2.1.1',
          '01.12',
          'Главная больше не застывает картинкой (тёмная карта под светлыми блоками, старая страна, неменяющиеся цифры) после смены вкладок или сворачивания.',
          false,
        ),
        entry(
          '2.1.0',
          '01.12',
          'Новый стиль Atlas по умолчанию: карта с маршрутом до сервера и мостом обхода, колода серверов со свайпами, пинг с графиком. Скорость через VPN и напрямую замеряется сама. На LTE только серверы белых списков. Автовыбор не перебирает серверы, когда пропал интернет у самой сети. Плавные настройки.',
          false,
        ),
        entry(
          '2.0.8',
          '27.11',
          'Восемь шрифтов и три толщины, простой режим (лёгкий вид и реже опросы), ровный фон по умолчанию, подсветка только своего блока, быстрее переключение тормозящих сервисов, новая молния.',
          false,
        ),
        entry(
          '2.0.6–2.0.7',
          '25.11',
          'Фон Fallen с метеорами, рамки блоков сообщают о событиях, «нет сети» вместо прочерка, плавные свайпы вкладок, плитки трафика от 10 МБ, быстрее переход с Wi-Fi на мобильную сеть.',
          false,
        ),
        entry(
          '2.0.5',
          '25.11',
          'Перескок портов Hysteria2, ECH и проверка сертификата по SHA-256 из ссылок, повтор загрузки подписки через VPN, быстрая TCP-проверка серверов перед тестом.',
          false,
        ),
        entry(
          '2.0.1–2.0.4',
          '24–25.11',
          'Обновление из приложения с GitHub и проверка раз в сутки, иконка в цвет акцента, яркие и неоновые цвета, объём Liquid во всех стилях, плавная смена вкладок и страниц.',
          false,
        ),
        entry(
          '2.0',
          '17.11',
          'Первая стабильная версия, заменяет старое приложение. Всё из него перенесено, добавлено своё: умный автовыбор и спящие серверы, несколько подписок, Суперлайт, мульти серверы для Wi-Fi и LTE, IPv6, мультиплексирование, резервная копия настроек.',
          false,
        ),
        entry(
          '1.0 beta',
          '17.11',
          'Новое приложение на своём ядре sing-box: вкладки, режимы, подписки, маршрутизация, статистика, топология. Стили Glass, Mosaic и Studio, плитка быстрых настроек.',
          false,
        ),
      ],
    );
  }
}

/// "Thank the developer": a card in the accent with a heart; a tap brings the cards to copy.
class _Thanks extends StatelessWidget {
  const _Thanks();

  @override
  Widget build(BuildContext context) {
    final accent = Palette.mark(isDark(context));
    // (with no accent the card is black or white: the words take the other one)
    final on = accent.computeLuminance() > .55 ? Colors.black : Colors.white;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => unawaited(showDonateSheet(context)),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 10, 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color.lerp(accent, Colors.white, .16)!, accent],
            ),
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: .32),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on.withValues(alpha: .18),
                ),
                child: Icon(Icons.favorite_rounded, color: on, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Поблагодарить разработчика',
                      style: mono(
                        context,
                        15,
                        weight: FontWeight.w800,
                        colour: on,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'AVET бесплатный. Перевод на карту — по желанию',
                      style: mono(
                        context,
                        11.5,
                        colour: on.withValues(alpha: .85),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: on, size: 26),
            ],
          ),
        ),
      ),
    );
  }
}

/// The language list as a sheet from the bottom, as the old app opens it from the Settings' row.
Future<void> showLanguageSheet(BuildContext context) => showSheet<void>(
  context: context,
  backgroundColor: Colors.transparent,
  isScrollControlled: true,
  builder: (context) {
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    const langs = [
      'English',
      'العربية',
      'Español',
      'فارسی',
      'Français',
      'Bahasa Indonesia',
      'Português (Brasil)',
      'Русский',
      'Türkçe',
      '中文 (中国)',
      '中文 (台灣)',
    ];
    return Container(
      height: MediaQuery.sizeOf(context).height * .62,
      decoration: BoxDecoration(
        color: Palette.plate(dark),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: soft.withValues(alpha: .6),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Row(
              children: [
                Icon(Icons.translate_rounded, color: Palette.ink(dark)),
                const SizedBox(width: 12),
                Text('Язык', style: mono(context, 16, weight: FontWeight.w800)),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final l in langs)
                  ListTile(
                    title: Text(
                      l,
                      style: mono(context, 15, weight: FontWeight.w700),
                    ),
                    trailing: l == 'Русский'
                        ? Icon(Icons.check_rounded, color: Palette.red)
                        : null,
                    onTap: () {
                      Navigator.pop(context);
                      if (l != 'Русский') {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Пока доступен только русский'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  },
);

class _HomeServer extends ConsumerStatefulWidget {
  const _HomeServer();

  @override
  ConsumerState<_HomeServer> createState() => _HomeServerState();
}

class _HomeServerState extends ConsumerState<_HomeServer> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // (built again only when what the page shows changes: see [EngineState.settled])
    ref.watch(engineProvider.select((e) => e.settled));
    final s = ref.read(engineProvider);
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final summary = s.homeServers > 0 ? engine.homeServerSummary() : null;
    Widget block(List<Widget> kids) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: Palette.style == 4
            ? SoftTokens.raisedDeco(dark, radius: 24)
            : BoxDecoration(
                color: Palette.plate(dark),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Palette.ink(dark).withValues(alpha: .28)),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: kids,
        ),
      ),
    );
    return _Sub(
      title: 'Свой сервер',
      children: [
        if (summary != null)
          block([
            Text(
              'WireGuard сохранён',
              style: mono(context, 14.5, weight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(summary, style: desc(context, 11.5)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.rules.homeServer
                        ? 'Режим «Сервер» включён'
                        : 'Режим «Сервер» выключен',
                    style: mono(context, 12.5, weight: FontWeight.w700),
                  ),
                ),
                Switch(
                  value: s.rules.homeServer,
                  onChanged: (_) => unawaited(engine.toggleHomeServer()),
                ),
              ],
            ),
            Text(
              'Включается и на главном экране: кнопкой с домиком в блоке «Мульти серверы».',
              style: desc(context, 11),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => unawaited(engine.removeWireguard()),
              child: const Text('Удалить сервер'),
            ),
          ]),
        block([
          Text(
            summary == null ? 'Добавить сервер' : 'Заменить сервер',
            style: mono(context, 14.5, weight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Вставьте конфиг WireGuard в формате sing-box (JSON с endpoints). Ключи хранятся только в закрытой папке приложения.',
            style: desc(context, 11.5),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 4,
            maxLines: 8,
            style: mono(context, 11),
            decoration: InputDecoration(
              hintText: '{"endpoints":[{"type":"wireguard", ...}]}',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _BigButton(
                  label: 'Вставить',
                  icon: Icons.content_paste_rounded,
                  onTap: () async {
                    final d = await Clipboard.getData(Clipboard.kTextPlain);
                    if (d?.text != null) setState(() => _text.text = d!.text!);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BigButton(
                  label: 'Сохранить',
                  icon: Icons.check_rounded,
                  onTap: () {
                    final err = engine.saveWireguard(_text.text);
                    setState(() => _error = err);
                    if (err == null) {
                      _text.clear();
                      FocusScope.of(context).unfocus();
                    }
                  },
                ),
              ),
            ],
          ),
        ]),
        _hint(
          context,
          'Режим «Сервер»: через ваш WireGuard идёт трафик к его адресам (например, домашняя сеть), остальное напрямую. Подписка не используется. Применяется сразу.',
        ),
      ],
    );
  }
}

class _AutoChoice extends ConsumerWidget {
  const _AutoChoice();

  static const _names = ['Оптимальная', 'Быстрая', 'Стабильная', 'Умная'];
  static const _tols = [25, 50, 100, 200];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    Widget network(bool lte) {
      final strategy = (lte ? r.strategyLte : r.strategy).clamp(0, 3);
      final tol = lte ? r.autoTolLte : r.autoTol;
      final raw = Engine.autoInterval(r, lte);
      final every = raw.endsWith('s')
          ? '${raw.substring(0, raw.length - 1)} с'
          : '${raw.substring(0, raw.length - 1)} мин';
      final change = Engine.autoTolerance(r, lte);
      final text = [
        'Баланс. Раз в $every замер серверов; переход на лучший, если он быстрее минимум на $change мс.',
        'Минимальная задержка. Замер раз в $every, переход при выигрыше от $change мс. Быстро реагирует на ухудшение, трафика чуть больше, сервер меняется чаще.',
        'Постоянство. Замер раз в $every, переход только при выигрыше от $change мс. Для долгих сессий и звонков.',
        lte
            ? 'Очки за скорость, стабильность и привычку. Смена, если другой впереди на 4 очка; сервер держится не менее 90 с.'
            : 'Очки за скорость, стабильность и привычку. Смена, если другой впереди на 6 очков; сервер держится не менее 5 минут.',
      ][strategy];
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: Palette.style == 4
              ? SoftTokens.raisedDeco(dark, radius: 24)
              : BoxDecoration(
                  color: Palette.plate(dark),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Palette.ink(dark).withValues(alpha: .28)),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    lte
                        ? Icons.signal_cellular_alt_rounded
                        : Icons.wifi_rounded,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    onComputer
                        ? 'Как выбирать'
                        : lte
                        ? 'Мобильная сеть'
                        : 'Wi-Fi',
                    style: mono(context, 14.5, weight: FontWeight.w800),
                  ),
                  const Spacer(),
                  Text('каждые $every', style: desc(context, 11.5)),
                ],
              ),
              const SizedBox(height: 4),
              Text(text, style: desc(context, 11.5)),
              const SizedBox(height: 12),
              SegmentedChoice(
                height: 40,
                compact: true,
                labels: _names,
                icons: const [
                  Icons.circle,
                  Icons.circle,
                  Icons.circle,
                  Icons.circle,
                ],
                selected: strategy,
                onChanged: (i) => engine.setRules(
                  lte ? r.copyWith(strategyLte: i) : r.copyWith(strategy: i),
                ),
              ),
              _Reveal(
                show: strategy == 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Самообучение',
                                style: mono(context, 13, weight: FontWeight.w700),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Страны, которыми вы пользуетесь чаще, получают плюс в очках. Скорость главнее.',
                                style: desc(context, 11.5),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: r.habit > 0,
                          onChanged: (v) {
                            _haptic();
                            engine.setRules(r.copyWith(habit: v ? 2 : 0));
                          },
                        ),
                      ],
                    ),
                    _Reveal(
                      show: r.habit > 0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 10),
                          Text(
                            'Сила привычки',
                            style: mono(context, 13, weight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          SegmentedChoice(
                            height: 40,
                            compact: true,
                            labels: const ['Слабая', 'Средняя', 'Сильная'],
                            icons: const [
                              Icons.circle,
                              Icons.circle,
                              Icons.circle,
                            ],
                            selected: (r.habit - 1).clamp(0, 2),
                            onChanged: (i) =>
                                engine.setRules(r.copyWith(habit: i + 1)),
                          ),
                          const SizedBox(height: 8),
                          SoftPress(
                            pressedScale: 0.97,
                            onTap: () {
                              engine.resetHabits();
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                'Сбросить обучение',
                                style: mono(
                                  context,
                                  12.5,
                                  weight: FontWeight.w700,
                                  colour: (Palette.style == 4 && SoftTokens.m3)
                                      ? SoftTokens.accentTint(
                                          isDark(context),
                                          Palette.mark(isDark(context)),
                                        )
                                      : Palette.red,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Спящие серверы',
                                style: mono(context, 13, weight: FontWeight.w700),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                onComputer
                                    ? 'Проверяются только лучшие серверы, остальные спят.'
                                    : 'Проверяются только лучшие серверы, остальные спят и не тратят батарею.',
                                style: desc(context, 11.5),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: lte ? r.sleepLte : r.sleepWifi,
                          onChanged: (v) {
                            _haptic();
                            engine.setRules(
                              lte
                                  ? r.copyWith(sleepLte: v)
                                  : r.copyWith(sleepWifi: v),
                            );
                          },
                        ),
                      ],
                    ),
                    _Reveal(
                      show: lte ? r.sleepLte : r.sleepWifi,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 10),
                          Text(
                            'Сколько серверов проверять',
                            style: mono(context, 13, weight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          SegmentedChoice(
                            height: 40,
                            compact: true,
                            labels: const ['5', '10', '15', '20'],
                            icons: const [
                              Icons.circle,
                              Icons.circle,
                              Icons.circle,
                              Icons.circle,
                            ],
                            selected: const [5, 10, 15, 20]
                                .indexOf(lte ? r.sleepCountLte : r.sleepCount)
                                .clamp(0, 3),
                            onChanged: (i) => engine.setRules(
                              lte
                                  ? r.copyWith(
                                      sleepCountLte: const [5, 10, 15, 20][i],
                                    )
                                  : r.copyWith(
                                      sleepCount: const [5, 10, 15, 20][i],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _Reveal(
                show: strategy == 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 14),
                    Text(
                      'Менять сервер, если другой быстрее на',
                      style: mono(context, 13, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    SegmentedChoice(
                      height: 40,
                      compact: true,
                      labels: [for (final v in _tols) '$v мс'],
                      icons: [for (final _ in _tols) Icons.circle],
                      selected: _tols.indexOf(tol).clamp(0, 3),
                      onChanged: (i) => engine.setRules(
                        lte
                            ? r.copyWith(autoTolLte: _tols[i])
                            : r.copyWith(autoTol: _tols[i]),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final servers = ref.watch(engineProvider.select((e) => e.servers));
    final activeTags = {
      for (final x in servers)
        if (!onComputer || !Networks.isMobileOnly('${x['tag']}')) '${x['tag']}',
    };
    final activePinned = r.pinned.where(activeTags.contains).toSet().length;
    final starredHint = activePinned == 0
        ? (r.pinned.isEmpty
              ? 'Отметьте нужные серверы звёздочкой ★ в списке серверов'
              : 'Ни один из сохранённых избранных не найден в текущих подписках — берутся все серверы')
        : 'Автовыбор работает среди $activePinned избранных (при отсутствии в сети — берутся все)';
    return _Sub(
      title: 'Автовыбор',
      children: [
        _switch(
          context,
          'Только избранные серверы',
          r.onlyPinned,
          (v) => engine.setRules(r.copyWith(onlyPinned: v)),
          hint: starredHint,
        ),
        const SizedBox(height: 4),
        network(false),
        if (!(defaultTargetPlatform == TargetPlatform.windows)) network(true),
      ],
    );
  }
}

class _ServersSettings extends ConsumerWidget {
  const _ServersSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    return _Sub(
      title: 'Серверы',
      children: [
        _switch(
          context,
          'Только Европа',
          r.europeOnly,
          (v) => engine.setRules(r.copyWith(europeOnly: v, cisOnly: false)),
          hint: 'Серверы вне Европы не используются.',
        ),
        _switch(
          context,
          'Весь мир, кроме России и Беларуси',
          ref.watch(engineProvider.select((e) => e.subs.length)) >= 0 &&
              engine.cisOff,
          (v) => engine.setWithoutCis(v),
          hint: r.needsRussia
              ? 'Пока включены маршруты другой страны, Россия остаётся включённой.'
              : defaultTargetPlatform == TargetPlatform.windows
              ? 'Выключает Россию и Беларусь.'
              : 'Выключает Россию и Беларусь в странах Wi-Fi и LTE. Включить одну из них для одной сети можно в «Управлении подписками».',
        ),
        if (!(defaultTargetPlatform == TargetPlatform.windows))
          _switch(
            context,
            'Серверы по типу сети',
            r.byNetwork,
            (v) => engine.setRules(r.copyWith(byNetwork: v)),
            hint:
                'На мобильном интернете — только «LTE Only», на Wi-Fi — остальные. Переключается при смене сети.',
          ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: Palette.style == 4
              ? SoftTokens.raisedDeco(isDark(context), radius: 24)
              : BoxDecoration(
                  color: Palette.plate(isDark(context)),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Palette.ink(isDark(context)).withValues(alpha: .28),
                  ),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.link_rounded, size: 20),
                  const SizedBox(width: 10),
                  Text(
                    'Цепочка',
                    style: mono(context, 14.5, weight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                onComputer
                    ? 'Трафик идёт на выбранный сервер, затем на сервер выхода: провайдер не видит адрес выхода.'
                    : 'Трафик идёт на выбранный сервер, затем на сервер выхода: провайдер не видит адрес выхода. Серверы для мобильной сети (БС) остаются доступными.',
                style: desc(context, 11),
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  final all = ref.read(engineProvider);
                  unawaited(
                    _rowsSheet(context, 'Первый сервер цепочки', [
                      (
                        icon: Icons.link_off_rounded,
                        text: 'Без цепочки',
                        danger: false,
                        onTap: () => engine.setRules(r.copyWith(chain: '')),
                      ),
                      for (final x in all.servers)
                        (
                          icon: Icons.dns_outlined,
                          text: ServerName.of('${x['tag']}').label,
                          danger: false,
                          onTap: () =>
                              engine.setRules(r.copyWith(chain: '${x['tag']}')),
                        ),
                    ]),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: Palette.style == 4
                      ? SoftTokens.recessedDeco(isDark(context), radius: 18)
                      : BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Palette.ink(isDark(context)).withValues(alpha: .3),
                          ),
                        ),
                  child: Row(
                    children: [
                      if (r.chain.isNotEmpty) ...[
                        flagMark(ServerName.of(r.chain).flag, width: 30),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          r.chain.isEmpty
                              ? 'Без цепочки'
                              : ServerName.of(r.chain).label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono(context, 14, weight: FontWeight.w700),
                        ),
                      ),
                      Icon(
                        Icons.unfold_more_rounded,
                        color: Palette.soft(isDark(context)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        _hint(context, 'Применяется при следующем подключении.'),
        const SizedBox(height: 14),
        _MenuRow(
          icon: Icons.home_rounded,
          title: 'Свой сервер',
          subtitle: 'Личный WireGuard: дом, офис',
          onTap: () => _open(context, const _HomeServer()),
        ),
      ],
    );
  }
}

class _PingSettings extends ConsumerWidget {
  const _PingSettings();

  static const _targets = [
    ('', 'Google', 'www.gstatic.com/generate_204'),
    (
      'https://connectivitycheck.gstatic.com/generate_204',
      'Google · резерв',
      'connectivitycheck.gstatic.com/generate_204',
    ),
    (
      'https://cp.cloudflare.com/generate_204',
      'Cloudflare',
      'cp.cloudflare.com/generate_204',
    ),
    (
      'https://captive.apple.com/hotspot-detect.html',
      'Apple',
      'captive.apple.com/hotspot-detect.html',
    ),
    (
      'https://detectportal.firefox.com/success.txt',
      'Firefox',
      'detectportal.firefox.com/success.txt',
    ),
    (
      'https://www.msftconnecttest.com/connecttest.txt',
      'Microsoft',
      'www.msftconnecttest.com/connecttest.txt',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final soft = Palette.soft(isDark(context));
    final dark = isDark(context);
    Widget block(List<Widget> rows) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: Palette.style == 4
            ? SoftTokens.raisedDeco(dark, radius: 24)
            : BoxDecoration(
                color: Palette.plate(dark),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Palette.ink(dark).withValues(alpha: .28)),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rows,
        ),
      ),
    );
    Widget caption(String t, {String? hint}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t, style: mono(context, 14.5, weight: FontWeight.w700)),
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(hint, style: desc(context, 11.5)),
        ],
        const SizedBox(height: 12),
      ],
    );
    Widget choice(
      List<int> values,
      String Function(int) label,
      int now,
      void Function(int) set,
    ) => SegmentedChoice(
      height: 40,
      compact: true,
      labels: [for (final v in values) label(v)],
      icons: [for (final _ in values) Icons.circle],
      selected: values.indexOf(now),
      onChanged: (i) => set(values[i]),
    );
    return _Sub(
      title: 'Пинг',
      children: [
        _switch(
          context,
          'Проверять при открытии',
          r.pingOnOpen,
          (v) => engine.setRules(r.copyWith(pingOnOpen: v)),
          hint: 'При открытии приложения серверы измеряются заново.',
        ),
        const SizedBox(height: 2),
        block([
          caption(
            'Метод запроса',
            hint:
                'HTTPS ближе к реальной загрузке сайтов, пинг выше. HTTP мерит только ответ сервера, пинг ниже.',
          ),
          SegmentedChoice(
            height: 40,
            labels: const ['HTTP', 'HTTPS'],
            icons: const [Icons.lock_open_rounded, Icons.lock_rounded],
            selected: r.pingHttp ? 0 : 1,
            onChanged: (i) => engine.setRules(r.copyWith(pingHttp: i == 0)),
          ),
        ]),
        block([
          caption('Адрес проверки'),
          for (final (i, t) in _targets.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                color: Palette.ink(dark).withValues(alpha: .14),
              ),
            InkWell(
              onTap: () => engine.setRules(r.copyWith(pingUrl: t.$1)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      r.pingUrl == t.$1
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: r.pingUrl == t.$1 ? Palette.ink(dark) : soft,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.$2,
                            style: mono(context, 14, weight: FontWeight.w700),
                          ),
                          Text(
                            '${r.pingHttp ? 'http' : 'https'}://${t.$3}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: desc(context, 10.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ]),
        block([
          caption(
            defaultTargetPlatform == TargetPlatform.windows
                ? 'Таймаут ответа сервера'
                : 'Таймаут ответа сервера: Wi-Fi',
            hint:
                'Сколько ждать ответа сервера, прежде чем считать его недоступным.',
          ),
          choice(
            const [5, 10, 30, 60, 90, 120],
            (v) => '$v с',
            r.pingTimeout,
            (v) => engine.setRules(r.copyWith(pingTimeout: v)),
          ),
        ]),
        if (!(defaultTargetPlatform == TargetPlatform.windows))
          block([
            caption(
              'Таймаут ответа сервера: LTE',
              hint:
                  'В мобильной сети (особенно в машине) ответ медленнее: если серверы «не отвечают», поставьте 60–90 секунд. Со следующего подключения.',
            ),
            choice(
              const [10, 30, 60, 90, 120],
              (v) => '$v с',
              r.pingTimeoutLte,
              (v) => engine.setRules(r.copyWith(pingTimeoutLte: v)),
            ),
          ]),
        block([
          caption('Проверять серверы каждые'),
          choice(
            const [1, 3, 5, 10],
            (v) => '$v мин',
            r.pingEvery,
            (v) => engine.setRules(r.copyWith(pingEvery: v)),
          ),
        ]),
        block([
          caption(
            defaultTargetPlatform == TargetPlatform.windows
                ? 'Пинг считается плохим от'
                : 'Wi-Fi: пинг считается плохим от',
            hint:
                'Значок пинга и шкалы краснеют, когда задержка достигает этого значения.',
          ),
          choice(
            const [150, 250, 400],
            (v) => '$v мс',
            r.slowMs,
            (v) => engine.setRules(r.copyWith(slowMs: v)),
          ),
        ]),
        if (!(defaultTargetPlatform == TargetPlatform.windows))
          block([
            caption(
              'LTE: пинг считается плохим от',
              hint:
                  'В мобильной сети пинг выше, поэтому порог задаётся отдельно.',
            ),
            choice(
              const [300, 500, 800],
              (v) => '$v мс',
              r.slowMsLte,
              (v) => engine.setRules(r.copyWith(slowMsLte: v)),
            ),
          ]),
      ],
    );
  }
}

class _Themes extends ConsumerWidget {
  const _Themes();

  static const _modes = ['Системная', 'Светлая', 'Тёмная'];

  Widget _caption(BuildContext context, String text, {bool first = false}) =>
      Padding(
        padding: EdgeInsets.fromLTRB(6, first ? 4 : 22, 6, 10),
        child: Text(
          text,
          style: mono(
            context,
            11,
            colour: Palette.soft(isDark(context)),
            spacing: 2.4,
            weight: FontWeight.w800,
          ),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final ink = Palette.ink(dark);
    final chosenAccent = r.accent;
    final volumeBlock = [
      _caption(context, 'ОБЪЁМ'),
      Paper(
        radius: 18,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // (Atlas and Фарфор draw their own blocks: the volume changes nothing there, shown grey)
            IgnorePointer(
              ignoring: r.style == 3 || r.style == 4,
              child: Opacity(
                opacity: r.style == 3 || r.style == 4 ? .45 : 1,
                child: SegmentedChoice(
                  height: 40,
                  compact: true,
                  labels: const ['Плоско', 'Рельеф', 'Liquid'],
                  icons: const [Icons.circle, Icons.circle, Icons.circle],
                  // (the volumes are 0 flat, 1 relief and 3 Liquid: 2, the glass, is gone)
                  selected: r.depth >= 2 ? 2 : r.depth.clamp(0, 1),
                  onChanged: (i) => ref
                      .read(engineProvider.notifier)
                      .setRules(r.copyWith(depth: i == 2 ? 3 : i)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
              child: Text(
                r.style == 4
                    ? (r.sandM3
                          ? 'В режиме Material 3 объём задаётся тональными слоями.'
                          : 'В стиле Sand объём не меняется: у него свой мягкий рельеф.')
                    : r.style == 3
                    ? 'В стиле Атлас объём не меняется: у него свои блоки.'
                    : switch (r.depth) {
                        1 =>
                          'Рельеф: глубокая тень, блик и подсветка акцентом по нижнему краю.',
                        3 =>
                          'Liquid: прозрачное стекло без заливки: ночью тёмное, днём светлое, цвет блоку даёт фон за ним.',
                        _ => 'Плоско: блоки без объёма.',
                      },
                style: desc(context, 11.5),
              ),
            ),
            if (r.style != 3 && r.style != 4)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
                child: Text(
                  'Объём применяется на главной и во вкладках. Страницы настроек остаются плоскими.',
                  style: desc(context, 11),
                ),
              ),
            if ((r.lightLook || r.superLight) && r.style != 3 && r.style != 4)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
                child: Text(
                  r.lightLook
                      ? 'Сейчас включён лёгкий вид: блоки плоские, пока он не выключен (простой режим ниже).'
                      : 'Сейчас включён Суперлайт: блоки плоские, пока он не выключен.',
                  style: desc(context, 11).copyWith(color: Palette.red),
                ),
              ),
          ],
        ),
      ),
    ];

    final accentBlock = [
      _caption(context, 'ЦВЕТ АКЦЕНТА'),
      Paper(
        radius: 18,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AccentStrip(
              chosen: chosenAccent < 0
                  ? (r.style == 4
                        ? Palette.monoAccent
                        : (r.style >= 1 ? 18 : 0))
                  : chosenAccent,
              onPick: (i) => engine.setRules(r.copyWith(accent: i)),
            ),
            _Reveal(
              show: r.style == 3,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Мягкий оттенок',
                          style: mono(context, 12, colour: soft, spacing: 0),
                        ),
                      ),
                      Switch(
                        value: r.softAccent,
                        onChanged: (v) {
                          _haptic();
                          engine.setRules(r.copyWith(softAccent: v));
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ];

    return _Sub(
      title: 'Темы',
      children: [
        // 1. Стиль (all 5 themes visible at once in a balanced 3 + 2 grid — zero horizontal clipping)
        Paper(
          radius: 18,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 12),
                child: Text(
                  'Стиль',
                  style: mono(context, 13.5, weight: FontWeight.w800),
                ),
              ),
              Row(
                children: [
                  Expanded(child: _stylePick(context, ref, r, const (0, 'Glass'))),
                  const SizedBox(width: 10),
                  Expanded(child: _stylePick(context, ref, r, const (1, 'Mosaic'))),
                  const SizedBox(width: 10),
                  Expanded(child: _stylePick(context, ref, r, const (3, 'Studio'))),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _stylePick(
                      context,
                      ref,
                      r,
                      const (4, 'Atlas'),
                      widePreview: true,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _stylePick(
                      context,
                      ref,
                      r,
                      const (5, 'Sand'),
                      widePreview: true,
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
                child: Text(switch (r.style) {
                  4 =>
                    'Sand: два симметричных матовых блока — сверху страна, шкала связи и статистика, снизу скульптурный диск питания и режимы.',
                  3 =>
                    'Atlas: шапка цвета акцента с пингом, карточка сервера поверх неё, мульти серверы плитками, плавающая панель внизу.',
                  2 =>
                    'Studio: белые плитки на фоне из наклонных линий, кнопка-кольцо из пунктира.',
                  1 => 'Mosaic: крупные плитки, яркий пинг, крупные цифры.',
                  _ =>
                    'Glass: прозрачные блоки на мягком цветном фоне, один акцент.',
                }, style: desc(context, 11.5)),
              ),
              _Reveal(
                show: r.style == 4,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Container(
                        height: 1,
                        color: SoftTokens.divider(dark),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Material 3',
                                style: mono(
                                  context,
                                  13,
                                  weight: FontWeight.w800,
                                  spacing: 0,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Плоские тональные блоки, связные кнопки и парящая панель вкладок',
                                style: desc(context, 11.5),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Switch(
                          value: r.sandM3,
                          onChanged: (v) {
                            _haptic();
                            engine.setRules(r.copyWith(sandM3: v));
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // 2. Цвет акцента — directly under Стиль!
        ...accentBlock,
        // 3. Оформление — 1-tap direct System / Light / Dark switch
        _caption(context, 'ОФОРМЛЕНИЕ'),
        Paper(
          radius: 18,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Row(
                  children: [
                    Icon(Icons.brightness_6_rounded, size: 19, color: soft),
                    const SizedBox(width: 10),
                    Text(
                      'Тема оформления',
                      style: mono(context, 14, weight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              SegmentedChoice(
                height: 42,
                compact: true,
                labels: _modes,
                icons: const [
                  Icons.brightness_auto_rounded,
                  Icons.light_mode_rounded,
                  Icons.dark_mode_rounded,
                ],
                selected: r.theme.clamp(0, 2),
                onChanged: (i) => engine.setRules(r.copyWith(theme: i)),
              ),
            ],
          ),
        ),
        _caption(context, 'ПРОСТОЙ РЕЖИМ'),
        Paper(
          radius: 18,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _switch(
                context,
                'Лёгкий вид',
                r.lightLook,
                // (off takes the fewer polls off too: they come on top of it)
                (v) {
                  final was = r.fewPolls;
                  engine.setRules(
                    v
                        ? r.copyWith(lightLook: true)
                        : r.copyWith(lightLook: false, fewPolls: false),
                  );
                  if (!v && was && ref.read(engineProvider).on) {
                    unawaited(engine.restart());
                  }
                },
                hint:
                    'Без лишних анимаций, прозрачности и объёма: блоки плоские, фон стоит, переходы короткие. Меньше нагрузка на систему.',
                icon: Icons.blur_off_rounded,
              ),
              Divider(
                height: 1,
                thickness: 1,
                color: Palette.ink(dark).withValues(alpha: .14),
              ),
              _switch(
                context,
                'Реже опросы',
                r.fewPolls,
                (v) {
                  engine.setRules(
                    v
                        ? r.copyWith(fewPolls: true, lightLook: true)
                        : r.copyWith(fewPolls: false),
                  );
                  // the core checks the servers at its own pace: it is made again with the new one
                  if (ref.read(engineProvider).on) {
                    unawaited(engine.restart());
                  }
                },
                hint: onComputer
                    ? 'Вдобавок к лёгкому виду: ядро, пинг, соединения и мульти серверы опрашиваются в 2–3 раза реже, серверы проверяются вдвое реже. Всё остаётся на месте, только обновляется не так часто. Меньше расход памяти и процессора.'
                    : 'Вдобавок к лёгкому виду: ядро, пинг, соединения и мульти серверы опрашиваются в 2–3 раза реже, серверы проверяются вдвое реже. Всё остаётся на месте, только обновляется не так часто. Меньше расход батареи, памяти и процессора.',
                icon: Icons.av_timer_rounded,
              ),
            ],
          ),
        ),
        _caption(context, 'МАСШТАБ И ШРИФТ'),
        Paper(
          radius: 18,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.text_fields_rounded, color: soft),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Размер шрифта',
                      style: mono(context, 14, weight: FontWeight.w700),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: RollTicker(
                      text: '${(r.fontScale * 100).round()}%',
                      numericValue: r.fontScale,
                      alignment: Alignment.center,
                      style: mono(context, 12.5, weight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton.outlined(
                    onPressed: () {
                      _haptic();
                      engine.setRules(
                        r.copyWith(
                          fontScale: (r.fontScale - .05).clamp(.8, 1.25),
                        ),
                      );
                    },
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  Expanded(
                    child: Slider(
                      min: .8,
                      max: 1.25,
                      divisions: 9,
                      activeColor: (Palette.style == 4 && SoftTokens.m3)
                          ? SoftTokens.accentTint(
                              isDark(context),
                              Palette.mark(isDark(context)),
                            )
                          : Palette.red,
                      value: r.fontScale.clamp(.8, 1.25),
                      onChanged: (v) =>
                          engine.setRules(r.copyWith(fontScale: v)),
                    ),
                  ),
                  IconButton.outlined(
                    onPressed: () {
                      _haptic();
                      engine.setRules(
                        r.copyWith(
                          fontScale: (r.fontScale + .05).clamp(.8, 1.25),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              Row(
                children: [
                  for (final p in const [.8, .9, 1.0, 1.1, 1.25])
                    Expanded(
                      child: SoftPress(
                        pressedScale: 0.96,
                        onTap: () {
                          engine.setRules(r.copyWith(fontScale: p));
                        },
                        child: AnimatedContainer(
                          duration: reduceMotionNow
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          alignment: Alignment.center,
                          decoration: Palette.style == 4
                              ? ((r.fontScale - p).abs() < .01
                                    ? SoftTokens.pillDeco(dark, radius: 12)
                                    : SoftTokens.recessedDeco(dark, radius: 12))
                              : BoxDecoration(
                                  color: (r.fontScale - p).abs() < .01
                                      ? ink
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: ink.withValues(alpha: .35),
                                  ),
                                ),
                          child: Text(
                            '${(p * 100).round()}%',
                            style: mono(
                              context,
                              11.5,
                              weight: FontWeight.w700,
                              colour: Palette.style == 4
                                  ? ((r.fontScale - p).abs() < .01
                                        ? ink
                                        : Palette.soft(dark))
                                  : ((r.fontScale - p).abs() < .01
                                        ? Palette.paper(dark)
                                        : null),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Шрифт на главной и во вкладках',
                style: mono(context, 13, weight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 3.2,
                children: [
                  for (final (i, (face, _, grow)) in Palette.textFonts.indexed)
                    SoftPress(
                      pressedScale: 0.96,
                      onTap: () {
                        engine.setRules(r.copyWith(textFont: i));
                      },
                      child: AnimatedContainer(
                        duration: reduceMotionNow
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: Palette.style == 4
                            ? (r.textFont == i
                                  ? SoftTokens.pillDeco(dark, radius: 14)
                                  : SoftTokens.recessedDeco(dark, radius: 14))
                            : BoxDecoration(
                                color: r.textFont == i ? ink : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: ink.withValues(
                                    alpha: r.textFont == i ? 1 : .25,
                                  ),
                                ),
                              ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            face,
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: face,
                              fontSize: 14 * grow,
                              fontWeight: FontWeight.w700,
                              color: Palette.style == 4
                                  ? (r.textFont == i ? ink : Palette.soft(dark))
                                  : (r.textFont == i
                                        ? Palette.paper(dark)
                                        : ink),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Толщина текста на главной и во вкладках',
                style: mono(context, 13, weight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SegmentedChoice(
                height: 40,
                compact: true,
                labels: const ['Тоньше', 'Обычно', 'Толще'],
                icons: const [Icons.circle, Icons.circle, Icons.circle],
                selected: r.textWeight.clamp(0, 2),
                onChanged: (i) => engine.setRules(r.copyWith(textWeight: i)),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: Palette.style == 4
                    ? SoftTokens.recessedDeco(dark, radius: 14)
                    : BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: ink.withValues(alpha: .2)),
                      ),
                child: Row(
                  children: [
                    Text(
                      'Aa',
                      style: mono(context, 18, weight: FontWeight.w800),
                    ),
                    const SizedBox(width: 14),
                    // (as the home screen and the tabs show it, at the weight chosen)
                    Text(
                      'AVET · 54 мс · Финляндия',
                      style: TextStyle(
                        fontFamily:
                            Palette.textFonts[r.textFont.clamp(0, 7)].$1,
                        fontSize:
                            12.5 * Palette.textFonts[r.textFont.clamp(0, 7)].$3,
                        letterSpacing:
                            Palette.textFonts[r.textFont.clamp(0, 7)].$2
                            ? 1
                            : .25,
                        color: ink,
                        fontWeight: weighedText(
                          Palette.depth >= 2
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => engine.setRules(r.copyWith(fontScale: 1.0)),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Сбросить'),
                ),
              ),
            ],
          ),
        ),
        // Объём moved lower down per user request
        ...volumeBlock,
        // the figures, the pattern of dots and the tone of the sheet belong to the Dot Matrix look only: the others have no use for them
        _Reveal(
          show: r.style == 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _caption(context, 'ЦИФРЫ'),
              Paper(
                radius: 18,
                padding: const EdgeInsets.all(10),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                  decoration: BoxDecoration(
                    color: dark ? const Color(0xFF151515) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      for (final (i, d) in DigitStyle.values.indexed)
                        Expanded(
                          child: SoftPress(
                            pressedScale: 0.96,
                            onTap: () {
                              engine.setRules(r.copyWith(digits: i));
                            },
                            child: AnimatedContainer(
                              duration: reduceMotionNow
                                  ? Duration.zero
                                  : const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: r.digits == i
                                    ? (dark
                                          ? const Color(0xFF2A2A2A)
                                          : const Color(0xFFEDEBE6))
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  _DigitSample(d),
                                  const SizedBox(height: 8),
                                  Text(
                                    d.label,
                                    style: mono(
                                      context,
                                      11,
                                      spacing: 0,
                                      weight: r.digits == i
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                      colour: r.digits == i ? ink : soft,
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
              _caption(context, 'ФОН'),
              Paper(
                radius: 18,
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final i in Backdrops.order)
                          SoftPress(
                            pressedScale: 0.96,
                            onTap: () {
                              ref
                                  .read(engineProvider.notifier)
                                  .setRules(r.copyWith(bg: i));
                            },
                            child: AnimatedContainer(
                              duration: reduceMotionNow
                                  ? Duration.zero
                                  : const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              height: 38,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: r.bg == i
                                    ? Palette.red
                                    : Palette.ink(
                                        isDark(context),
                                      ).withValues(alpha: .08),
                                borderRadius: BorderRadius.circular(19),
                              ),
                              child: Text(
                                Backdrops.names[i],
                                style: mono(
                                  context,
                                  12.5,
                                  weight: FontWeight.w700,
                                  colour: r.bg == i
                                      ? Palette.onAccent
                                      : Palette.ink(isDark(context)),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
                      child: Text(
                        '${Backdrops.descriptions[r.bg.clamp(0, Backdrops.names.length - 1)]} ${Backdrops.events}',
                        style: desc(context, 11.5),
                      ),
                    ),
                    Divider(height: 18, color: ink.withValues(alpha: .14)),
                    Text(
                      'Оттенок',
                      style: mono(context, 14, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    SegmentedChoice(
                      height: 38,
                      compact: true,
                      labels: const ['Нейтральный', 'Тёплый', 'Холодный'],
                      icons: const [
                        Icons.circle_outlined,
                        Icons.circle_outlined,
                        Icons.circle_outlined,
                      ],
                      selected: r.paperTone,
                      onChanged: (i) =>
                          engine.setRules(r.copyWith(paperTone: i)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // (the icon on a phone's desktop; Windows' is the program's own)
        if (!onComputer)
          Paper(
            radius: 18,
            padding: EdgeInsets.zero,
            child: _switch(
              context,
              'Иконка в цвет акцента',
              r.tintIcon,
              (v) => engine.setRules(r.copyWith(tintIcon: v)),
              hint:
                  'Иконка на рабочем столе повторяет цвет акцента. Она меняется, когда вы выходите из приложения; на пару секунд может пропасть.',
              icon: Icons.palette_outlined,
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _stylePick(
    BuildContext context,
    WidgetRef ref,
    RuleSettings r,
    (int, String) e, {
    bool widePreview = false,
  }) {
    final dark = isDark(context);
    final softStyle = Palette.style == 4;
    final engine = ref.read(engineProvider.notifier);
    final styleOf = switch (e.$1) {
      5 => 4,
      4 => 3,
      3 => 2,
      1 => 1,
      _ => 0,
    };
    final on = r.style == styleOf;
    final accentCol = (Palette.style == 4 && SoftTokens.m3)
        ? SoftTokens.accentTint(dark, Palette.mark(dark))
        : Palette.red;
    final inner = AnimatedContainer(
      duration: reduceMotionNow
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 9),
      decoration: softStyle
          ? (on
                ? SoftTokens.raisedDeco(
                    dark,
                    radius: 20,
                    color: SoftTokens.pillOn(dark),
                    borderColor: accentCol,
                    borderWidth: 1.8,
                  )
                : SoftTokens.recessedDeco(dark, radius: 20))
          : BoxDecoration(
              color: Palette.ink(dark).withValues(alpha: .04),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: on
                    ? accentCol
                    : Palette.ink(dark).withValues(alpha: .2),
                width: on ? 2.4 : 1,
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: widePreview ? 78 : 74,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: CustomPaint(
                painter: _StylePreview(
                  e.$1,
                  dark: dark,
                  m3: e.$1 == 5 ? r.sandM3 : false,
                ),
                size: Size.infinite,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    e.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(
                      context,
                      12.5,
                      weight: on ? FontWeight.w800 : FontWeight.w700,
                      colour: softStyle && !on ? Palette.soft(dark) : null,
                    ),
                  ),
                ),
                if (softStyle && on) ...[
                  const SizedBox(width: 5),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accentCol,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return SoftPress(
      pressedScale: 0.96,
      onTap: () {
        engine.setRules(r.switchedTo(styleOf));
      },
      child: inner,
    );
  }
}

/// One sample of a figures style on the black tile: 128.
class _DigitSample extends StatelessWidget {
  const _DigitSample(this.style);

  final DigitStyle style;

  @override
  Widget build(BuildContext context) {
    return Figure(
      '128',
      size: 24,
      colour: Palette.ink(isDark(context)),
      style: style,
    );
  }
}

class _Countries extends ConsumerStatefulWidget {
  const _Countries();

  @override
  ConsumerState<_Countries> createState() => _CountriesState();
}

class _CountriesState extends ConsumerState<_Countries> {
  bool _lte = false;
  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    // (built again only when what the page shows changes: see [EngineState.settled])
    ref.watch(engineProvider.select((e) => e.settled));
    final s = ref.read(engineProvider);
    final engine = ref.read(engineProvider.notifier);
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    // the best delay of a country's servers, from what the core measured (the servers' delays looked up in a map made
    // once: searched in the list for every server inside the sort, a build took some 35 ms, and the page is built anew
    // every few seconds as the state changes)
    final delays = <String, int?>{for (final e in s.states) e.tag: e.delay};
    int? delayOf(Iterable<String> tags) {
      int? best;
      for (final t in tags) {
        final d = delays[t];
        if (d != null && (best == null || d < best)) best = d;
      }
      return best;
    }

    final cards = <Widget>[];
    for (final (i, sub) in s.subs.indexed) {
      if (!sub.enabled) continue;
      // this subscription's own switches (a country off here is not off in another subscription)
      final off = _lte ? sub.offLteOr(s.rules) : sub.offOr(s.rules);
      final spareOff = _lte ? sub.offSpareOr(s.rules) : sub.offOr(s.rules);
      void toggle(String c, bool on, {bool spare = false}) => engine
          .setSubscriptionCountry(sub.url, c, on, mobile: _lte, spare: spare);
      final tags = [
        for (final x in s.servers)
          // mobile data lists the whitelist servers and, after them, the ordinary countries as the spare ones
          if (s.providers['${x['tag']}'] == sub.name &&
              (_lte || !Networks.isMobileOnly('${x['tag']}')))
            '${x['tag']}',
      ];
      final byCountry = <String, List<String>>{};
      final names = <String, ServerName>{};
      final mobileCodes = <String>{};
      // the countries with ordinary servers (on mobile data: the spare ones), and each kind's servers
      final plainCodes = <String>{};
      final whitelistOf = <String, List<String>>{};
      final plainOf = <String, List<String>>{};
      for (final t in tags) {
        final code = Engine.countryOf(t);
        if (code == null) continue;
        if (Networks.isMobileOnly(t)) {
          mobileCodes.add(code);
          (whitelistOf[code] ??= []).add(t);
        } else {
          plainCodes.add(code);
          (plainOf[code] ??= []).add(t);
        }
        (byCountry[code] ??= []).add(t);
        names.putIfAbsent(code, () => ServerName.of(t));
      }
      final bestOf = {
        for (final c in byCountry.keys) c: delayOf(byCountry[c]!),
      };
      final codes = byCountry.keys.toList()
        ..sort((a, b) {
          final m =
              (mobileCodes.contains(b) ? 1 : 0) -
              (mobileCodes.contains(a) ? 1 : 0);
          if (m != 0) return m;
          // by the ping of the country's best server (those not measured yet last, by name)
          final da = bestOf[a];
          final db = bestOf[b];
          if (da != null && db != null && da != db) return da.compareTo(db);
          if (da != null && db == null) return -1;
          if (da == null && db != null) return 1;
          return names[a]!.country.compareTo(names[b]!.country);
        });
      final active = codes.where((c) => !off.contains(c)).length;
      Widget rowOf(String c, {bool spare = false}) {
        // on mobile data a row is a country's whitelist servers, or (spare) its ordinary ones
        final list = spare ? spareOff : off;
        final mine = !_lte
            ? byCountry[c]!
            : (spare ? plainOf[c] : whitelistOf[c]) ?? byCountry[c]!;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: BoxDecoration(
              color: Palette.ink(dark).withValues(alpha: .05),
              borderRadius: BorderRadius.circular(14),
            ),
            child: AnimatedOpacity(
              duration: reduceMotionNow
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              opacity: list.contains(c) ? .5 : 1,
              child: Row(
                children: [
                  flagMark(names[c]!.flag, width: 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          names[c]!.country,
                          style: mono(context, 14, weight: FontWeight.w800),
                        ),
                        if (_lte && !spare && mobileCodes.contains(c))
                          Text('БС', style: desc(context, 10.5)),
                        if (c == 'RU' && s.rules.needsRussia)
                          Text(
                            'нужна для маршрутов',
                            style: desc(context, 10.5),
                          ),
                      ],
                    ),
                  ),
                  if (delayOf(mine) case final d?)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (d < 250 ? const Color(0xFF3FB56A) : Palette.red)
                            .withValues(alpha: .16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$d мс',
                        style: mono(
                          context,
                          11,
                          colour: d < 250
                              ? const Color(0xFF3FB56A)
                              : Palette.red,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  Switch(
                    value: !list.contains(c),
                    onChanged: (v) {
                      _haptic();
                      toggle(c, v, spare: spare);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      }

      final mainCodes = [
        for (final c in codes)
          if (!_lte || mobileCodes.contains(c)) c,
      ];
      // (a country with both kinds is in both parts: its whitelist servers above, its ordinary ones among the spare)
      final spare = [
        for (final c in codes)
          if (_lte && plainCodes.contains(c)) c,
      ];
      final open = _open.contains(sub.name);
      cards.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Paper(
            radius: 18,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${sub.name}${i == 0 ? '  ·  активный' : ''}',
                  style: mono(context, 14, weight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  defaultTargetPlatform == TargetPlatform.windows
                      ? '$active/${codes.length}'
                      : '${_lte ? 'LTE' : 'Wi-Fi'}: $active/${codes.length}',
                  style: desc(context, 11),
                ),
                const SizedBox(height: 10),
                for (final c in mainCodes) rowOf(c),
                // mobile data: whether this subscription's ordinary servers are spare ones at all (off by itself when
                // it has whitelist servers, on when it has none)
                if (_lte &&
                    spare.isNotEmpty &&
                    s.servers.any((x) => Networks.isMobileOnly('${x['tag']}')))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 0, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Запасные страны',
                                style: mono(
                                  context,
                                  13,
                                  weight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                mobileCodes.isEmpty
                                    ? 'Белых списков в подписке нет: её серверы работают на LTE как запасные.'
                                    : 'Обычные серверы подписки, если не отвечает ни один сервер БС.',
                                style: desc(context, 10.5),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: engine.sparesOf(sub.name),
                          onChanged: (v) =>
                              engine.setSubscriptionSpares(sub.url, v),
                        ),
                      ],
                    ),
                  ),
                if (spare.isNotEmpty &&
                    (!_lte || engine.sparesOf(sub.name))) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(
                      () => open ? _open.remove(sub.name) : _open.add(sub.name),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Запасные страны · ${spare.where((c) => !spareOff.contains(c)).length}/${spare.length}',
                              style: mono(
                                context,
                                12,
                                colour: soft,
                                weight: FontWeight.w800,
                              ),
                            ),
                          ),
                          AnimatedRotation(
                            turns: open ? .5 : 0,
                            duration: reduceMotionNow
                                ? Duration.zero
                                : const Duration(milliseconds: 240),
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: soft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: reduceMotionNow
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: open
                        ? Column(
                            children: [
                              for (final c in spare) rowOf(c, spare: true),
                            ],
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return _Sub(
      title: 'Управление подписками',
      children: [
        _hint(
          context,
          defaultTargetPlatform == TargetPlatform.windows
              ? 'Страны с серверами подписки и пинг до них. Отмеченные используются, снятые нет.'
              : 'Страны с серверами подписки и пинг до них. Отмеченные используются, снятые нет. Отдельно для Wi-Fi и LTE.',
        ),
        const SizedBox(height: 12),
        if (!(defaultTargetPlatform == TargetPlatform.windows))
          SegmentedChoice(
            height: 40,
            labels: const ['Wi-Fi', 'LTE'],
            icons: const [
              Icons.wifi_rounded,
              Icons.signal_cellular_alt_rounded,
            ],
            selected: _lte ? 1 : 0,
            onChanged: (i) => setState(() => _lte = i == 1),
          ),
        const SizedBox(height: 14),
        if (cards.isEmpty)
          _hint(context, 'Сначала добавьте подписку.')
        else
          ...cards,
        _hint(context, 'Применяется при следующем подключении.'),
      ],
    );
  }
}

/// A square preview of a look: only the top part of the screen (the header, the modes and the first blocks), no panel.
class _StylePreview extends CustomPainter {
  _StylePreview(this.kind, {this.dark = true, this.m3 = false});

  final int kind;
  final bool dark;
  final bool m3;

  /// Atlas: a header in the blue with the big figure, a white card over its edge, tiles below (one of them blue)
  static void _atlas(Canvas canvas, double w, double h) {
    const blue = Color(0xFF2F5BE0);
    canvas.drawRect(
      Offset.zero & Size(w, h),
      Paint()..color = const Color(0xFF0F1115),
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(0, 0, w, h * .46),
        bottomLeft: Radius.circular(w * .1),
        bottomRight: Radius.circular(w * .1),
      ),
      Paint()..color = blue,
    );
    final white = Paint()..color = const Color(0xFFF2F2EE);
    final faint = Paint()..color = const Color(0x55FFFFFF);
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * .1,
        h * .12,
        w * .46,
        h * .22,
        const Radius.circular(3),
      ),
      white,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * .68,
        h * .13,
        w * .79,
        h * .24,
        const Radius.circular(3),
      ),
      white,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * .82,
        h * .13,
        w * .93,
        h * .24,
        const Radius.circular(3),
      ),
      faint,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * .08,
        h * .32,
        w * .92,
        h * .56,
        Radius.circular(w * .07),
      ),
      Paint()..color = const Color(0xFF22252C),
    );
    canvas.drawCircle(
      Offset(w * .79, h * .44),
      w * .06,
      Paint()
        ..color = blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .025,
    );
    for (var i = 0; i < 4; i++) {
      final l = i.isEven ? w * .08 : w * .52;
      final t = i < 2 ? h * .62 : h * .81;
      canvas.drawRRect(
        RRect.fromLTRBR(
          l,
          t,
          l + w * .4,
          t + h * .16,
          Radius.circular(w * .05),
        ),
        Paint()..color = i == 1 ? blue : const Color(0xFF22252C),
      );
    }
  }

  /// Фарфор: 2 symmetrical 50/50 soft matte blocks — top country+graphite/accent scale+trough, bottom concentric dial+modes
  static void _soft(Canvas canvas, double w, double h, bool dark, bool m3) {
    final s = w < h ? w : h;
    final accent = m3
        ? SoftTokens.accentTint(dark, Palette.mark(dark))
        : const Color(0xFFE25B3C);
    final bg = SoftTokens.bg(dark);
    final card = SoftTokens.slab(dark);
    final well = SoftTokens.well(dark);
    final pill = m3
        ? SoftTokens.tonalContainer(dark, Palette.mark(dark))
        : SoftTokens.pillOn(dark);
    final graphite = m3
        ? (dark ? const Color(0xFF767676) : const Color(0xFF6A6A6A))
        : (dark ? const Color(0xFF787570) : const Color(0xFF6E6B65));

    canvas.drawRect(Offset.zero & Size(w, h), Paint()..color = bg);
    // Top 50% block
    canvas.drawRRect(
      RRect.fromLTRBR(w * .08, h * .07, w * .92, h * .48, Radius.circular(s * .14)),
      Paint()..color = card,
    );
    // Packet-loss & ping scale (above ping)
    canvas.drawRRect(
      RRect.fromLTRBR(w * .14, h * .14, w * .86, h * .23, Radius.circular(s * .045)),
      Paint()..color = well,
    );
    for (var i = 0; i < 10; i++) {
      final lx = w * (.168 + i * .067);
      canvas.drawRRect(
        RRect.fromLTRBR(lx, h * .158, lx + w * .043, h * .212, Radius.circular(s * .016)),
        Paint()..color = i == 7 ? accent : graphite,
      );
    }
    // Auto | Pick pill
    canvas.drawRRect(
      RRect.fromLTRBR(w * .14, h * .27, w * .56, h * .35, Radius.circular(s * .04)),
      Paint()..color = well,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(w * .15, h * .28, w * .35, h * .34, Radius.circular(s * .035)),
      Paint()..color = pill,
    );
    // Bottom trough
    canvas.drawRRect(
      RRect.fromLTRBR(w * .14, h * .38, w * .86, h * .44, Radius.circular(s * .04)),
      Paint()..color = well,
    );
    // Bottom 50% block (Variant B: modes track on top, centered power dial + flanking vertical speed meters below)
    canvas.drawRRect(
      RRect.fromLTRBR(w * .08, h * .53, w * .92, h * .94, Radius.circular(s * .14)),
      Paint()..color = card,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(w * .14, h * .565, w * .86, h * .625, Radius.circular(s * .04)),
      Paint()..color = well,
    );
    // Left & right vertical speed meters
    canvas.drawRRect(
      RRect.fromLTRBR(w * .15, h * .685, w * .185, h * .875, Radius.circular(s * .02)),
      Paint()..color = well,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(w * .15, h * .775, w * .185, h * .875, Radius.circular(s * .02)),
      Paint()..color = accent,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(w * .815, h * .685, w * .85, h * .875, Radius.circular(s * .02)),
      Paint()..color = well,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(w * .815, h * .72, w * .85, h * .875, Radius.circular(s * .02)),
      Paint()..color = graphite,
    );
    canvas.drawCircle(
      Offset(w * .5, h * .78),
      s * .155,
      Paint()..color = well,
    );
    canvas.drawCircle(
      Offset(w * .5, h * .78),
      s * .124,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * .030,
    );
    canvas.drawCircle(
      Offset(w * .5, h * .78),
      s * .080,
      Paint()..color = card,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (kind == 5) {
      _soft(canvas, w, h, dark, m3);
      return;
    }
    if (kind == 4) {
      _atlas(canvas, w, h);
      return;
    }
    final mosaic = kind == 1;
    final studio = kind == 3;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = mosaic ? const Color(0xFF0E0E10) : const Color(0xFF151515),
    );
    if (studio) {
      final fine = Paint()
        ..color = const Color(0x14FFFFFF)
        ..strokeWidth = 1;
      for (var x = -h; x < w + h; x += 9) {
        canvas.drawLine(Offset(x, 0), Offset(x + h * .62, h), fine);
      }
      final lime = Paint()
        ..color = const Color(0xFF2F7BFF)
        ..strokeWidth = 1.6;
      for (final x in [w * .2, w * .55, w * .92]) {
        canvas.drawLine(Offset(x, 0), Offset(x + h * .62, h), lime);
      }
    } else if (!mosaic) {
      final dot = Paint()..color = const Color(0x1AFFFFFF);
      for (var x = 6.0; x < w; x += 9) {
        for (var y = 6.0; y < h; y += 9) {
          canvas.drawCircle(Offset(x, y), .8, dot);
        }
      }
    }
    RRect rr(double l, double t, double r, double b, double rad) =>
        RRect.fromRectAndRadius(
          Rect.fromLTRB(l, t, r, b),
          Radius.circular(rad),
        );
    final line = Paint()
      ..color = const Color(0x55FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final red = (mosaic || studio)
        ? const Color(0xFF2F7BFF)
        : const Color(0xFFE8231C);
    canvas.drawRRect(
      rr(w * .36, h * .07, w * .64, h * .11, 2),
      Paint()..color = red,
    );
    canvas.drawCircle(Offset(w * .9, h * .09), 3, line);
    for (var i = 0; i < 3; i++) {
      final l = w * (.08 + i * .30);
      final box = rr(l, h * .16, l + w * .26, h * .27, mosaic ? 7 : 5);
      if (mosaic) {
        canvas.drawRRect(box, Paint()..color = const Color(0xFF2A2A2F));
      } else {
        canvas.drawRRect(box, line);
      }
    }
    if (studio) {
      final glass = Paint()..color = const Color(0xCC26262B);
      canvas.drawRRect(rr(w * .08, h * .32, w * .92, h * .56, 9), glass);
      for (var i = 0; i < 3; i++) {
        final l = w * (.11 + i * .27);
        canvas.drawRRect(
          rr(l, h * .345, l + w * .23, h * .535, 6),
          Paint()..color = const Color(0xFF34343A),
        );
      }
      canvas.drawRRect(rr(w * .08, h * .62, w * .92, h * .78, 9), glass);
      canvas.drawRRect(rr(w * .08, h * .82, w * .92, h * .94, 9), glass);
    } else if (mosaic) {
      canvas.drawRRect(
        rr(w * .08, h * .32, w * .92, h * .62, 12),
        Paint()..color = red,
      );
      canvas.drawRRect(
        rr(w * .08, h * .66, w * .48, h * .88, 9),
        Paint()..color = const Color(0xFF2A2A2F),
      );
      canvas.drawRRect(
        rr(w * .52, h * .66, w * .92, h * .88, 9),
        Paint()..color = const Color(0xFFFF6B3D),
      );
    } else {
      final plate = rr(w * .08, h * .32, w * .92, h * .72, 4);
      canvas.drawRRect(plate, Paint()..color = const Color(0xFF1B1B1B));
      canvas.drawRRect(plate, line);
      final bar = Paint()..color = const Color(0xCCFFFFFF);
      for (var i = 0; i < 14; i++) {
        final bh = h * (.03 + (i * 7 % 5) * .012);
        canvas.drawRect(
          Rect.fromLTWH(w * .14 + i * w * .052, h * .64 - bh, w * .03, bh),
          i > 10 ? (Paint()..color = red) : bar,
        );
      }
      canvas.drawLine(Offset(w * .12, h * .65), Offset(w * .88, h * .65), line);
      canvas.drawRRect(rr(w * .08, h * .77, w * .92, h * .9, 4), line);
    }
  }

  @override
  bool shouldRepaint(_StylePreview old) =>
      old.kind != kind || old.dark != dark || old.m3 != m3;
}

/// A block closed by default: the title with how much is inside and an arrow; a tap opens it.
class _Collapsible extends StatefulWidget {
  const _Collapsible({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  State<_Collapsible> createState() => _CollapsibleState();
}

class _CollapsibleState extends State<_Collapsible> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final soft = Palette.soft(isDark(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Paper(
          radius: 16,
          padding: EdgeInsets.zero,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: mono(context, 14, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(widget.subtitle, style: desc(context, 11.5)),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? .5 : 0,
                    duration: reduceMotionNow
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    child: Icon(Icons.keyboard_arrow_down_rounded, color: soft),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: reduceMotionNow
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(children: widget.children),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// The accent as one strip: it shows the chosen colour; a tap opens a wheel of colour bars, and a scroll up or down picks
/// (the colour is set when the wheel stops); a tap on the middle bar closes it.
class _AccentStrip extends StatefulWidget {
  const _AccentStrip({required this.chosen, required this.onPick});
  final int chosen;
  final ValueChanged<int> onPick;

  @override
  State<_AccentStrip> createState() => _AccentStripState();
}

class _AccentStripState extends State<_AccentStrip> {
  static const _extent = 54.0;
  bool _open = false;
  FixedExtentScrollController? _wheel;
  int _at = 0;

  static final List<int> _order = [
    for (var n = 0; n < Palette.accents.length; n++)
      if (!Palette.hiddenAccents.contains(n) && n != Palette.monoAccent) n,
    Palette.monoAccent,
  ];

  @override
  void dispose() {
    _wheel?.dispose();
    super.dispose();
  }

  Widget _bar(int i, bool dark, {double height = 46, double near = 0}) {
    final c = Palette.accentFor(i, Palette.style, dark);
    final on = c.computeLuminance() > .5
        ? const Color(0xFF151515)
        : Colors.white;
    return Container(
      height: height + 8 * near,
      margin: EdgeInsets.symmetric(
        vertical: 4 * (1 - near),
        horizontal: 10 * (1 - near),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        Palette.accentNames[i],
        style: mono(
          context,
          13,
          colour: on,
          spacing: 0,
          weight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return AnimatedSize(
      duration: reduceMotionNow
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      alignment: Alignment.topCenter,
      child: !_open
          ? SoftPress(
              pressedScale: 0.97,
              onTap: () {
                _at = _order.indexOf(widget.chosen).clamp(0, _order.length - 1);
                _wheel?.dispose();
                _wheel = FixedExtentScrollController(initialItem: _at);
                setState(() => _open = true);
              },
              child: Stack(
                alignment: Alignment.centerRight,
                children: [
                  _bar(widget.chosen, dark, height: 52),
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: Icon(
                      Icons.unfold_more_rounded,
                      color:
                          Palette.accentFor(
                                widget.chosen,
                                Palette.style,
                                dark,
                              ).computeLuminance() >
                              .5
                          ? const Color(0xFF151515)
                          : Colors.white,
                    ),
                  ),
                ],
              ),
            )
          : SizedBox(
              height: _extent * 5,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  NotificationListener<ScrollEndNotification>(
                    onNotification: (_) {
                      widget.onPick(_order[_at]);
                      return false;
                    },
                    child: ListWheelScrollView.useDelegate(
                      controller: _wheel,
                      itemExtent: _extent,
                      diameterRatio: 100,
                      perspective: .0001,
                      overAndUnderCenterOpacity: .5,
                      physics: const FixedExtentScrollPhysics(),
                      onSelectedItemChanged: (n) {
                        if (n != _at) _haptic();
                        _at = n;
                      },
                      childDelegate: ListWheelChildBuilderDelegate(
                        childCount: _order.length,
                        builder: (context, n) => GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _haptic();
                            if (n == _at) {
                              widget.onPick(_order[n]);
                              setState(() => _open = false);
                            } else {
                              _wheel?.animateToItem(
                                n,
                                duration: reduceMotionNow
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                curve: Curves.easeOut,
                              );
                            }
                          },
                          child: AnimatedBuilder(
                            animation: _wheel!,
                            builder: (context, _) {
                              final at = _wheel!.hasClients
                                  ? _wheel!.offset / _extent
                                  : _at.toDouble();
                              final near = (1 - (at - n).abs()).clamp(0.0, 1.0);
                              return _bar(_order[n], dark, near: near);
                            },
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
}

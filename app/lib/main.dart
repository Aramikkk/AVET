import 'dart:ui' show FramePhase, PlatformDispatcher, PointerDeviceKind;

// the library of the collector the service runs while the screen is closed: it must be part of the app, or the engine cannot find it
// ignore: unused_import
import 'package:avet/collector.dart' show collectorMain;
import 'package:avet/platform/window_chrome.dart';
import 'package:avet/ui/pc_mouse.dart';
import 'package:avet/state/diag.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/figures.dart';
import 'package:avet/ui/launch_screen.dart';
import 'package:avet/ui/motion.dart' show Frozen, RouteLog;
import 'package:avet/ui/shell.dart';
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/widgets.dart';
import 'package:avet/ui/toast.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A build made with --dart-define=FRAMELOG=true prints, every few seconds, how long the frames took (for measuring).
final _rootLog = RouteLog('root');
const _frameLog = bool.fromEnvironment('FRAMELOG');
const _frameDump = bool.fromEnvironment('FRAMEDUMP');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // what goes wrong is written to the diagnostic log (the first lines of the error, no more)
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    // with the first places of the app's own code it came through, so it can be found
    final where = (details.stack?.toString().split('\n') ?? const <String>[])
        .where((l) => l.contains('package:avet/'))
        .take(3)
        .map((l) => l.replaceFirst(RegExp(r'^#\d+\s+'), '').trim())
        .join(' < ');
    diag(
      'error: ${details.exceptionAsString().split('\n').first}${where.isEmpty ? '' : ' @ $where'}',
    );
    previous?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    // (a speed test's connections closed while one was still being read: nothing went wrong)
    if ('$error'.contains('Reading from a closed socket')) return true;
    diag(
      'error: ${error.toString().split('\n').first} @ ${stack.toString().split('\n').first}',
    );
    return false;
  };
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    PaintingBinding.instance.imageCache.maximumSizeBytes = 48 << 20;
    final interval = Stopwatch()..start();
    int count = 0, slow = 0, build = 0, raster = 0;
    WidgetsBinding.instance.addTimingsCallback((batch) {
      for (final frame in batch) {
        final b = frame.buildDuration.inMilliseconds;
        final r = frame.rasterDuration.inMilliseconds;
        count++;
        if (b > build) build = b;
        if (r > raster) raster = r;
        if (b >= 50 || r >= 50) slow++;
      }
      if (interval.elapsed.inSeconds >= 60 ||
          (interval.elapsed.inSeconds >= 5 &&
              (build >= 250 || raster >= 250))) {
        diag(
          'frames: n=$count slow50=$slow buildMaxMs=$build rasterMaxMs=$raster cacheKB=${PaintingBinding.instance.imageCache.currentSizeBytes ~/ 1024}',
        );
        count = slow = build = raster = 0;
        interval.reset();
      }
    });
  }
  if (_frameLog) {
    final build = <int>[];
    final raster = <int>[];
    final gaps = <int>[];
    int? lastVsync;
    var at = DateTime.now();
    WidgetsBinding.instance.addTimingsCallback((timings) {
      for (final t in timings) {
        build.add(t.buildDuration.inMicroseconds);
        raster.add(t.rasterDuration.inMicroseconds);
        // the time between one frame's start and the next one's: the pace the eye sees (a missed refresh is a long gap)
        final v = t.timestampInMicroseconds(FramePhase.vsyncStart);
        if (_frameDump && lastVsync != null && v - lastVsync! < 120000) {
          // ignore: avoid_print
          print(
            'F gap=${((v - lastVsync!) / 1000).toStringAsFixed(1)} b=${(t.buildDuration.inMicroseconds / 1000).toStringAsFixed(1)} r=${(t.rasterDuration.inMicroseconds / 1000).toStringAsFixed(1)} total=${(t.totalSpan.inMicroseconds / 1000).toStringAsFixed(1)}',
          );
        }
        if (lastVsync != null) gaps.add(v - lastVsync!);
        lastVsync = v;
      }
      if (DateTime.now().difference(at).inSeconds >= 4 && build.length > 5) {
        int pct(List<int> v, double p) {
          final s = [...v]..sort();
          return s[(s.length * p).floor().clamp(0, s.length - 1)];
        }

        final slow = [
          for (var i = 0; i < build.length; i++)
            if (build[i] + 0 > 16000 || raster[i] > 16000) 1,
        ].length;
        // ignore: avoid_print
        print(
          'FRAMES n=${build.length} build p50=${pct(build, .5) ~/ 1000} p90=${pct(build, .9) ~/ 1000} '
          'max=${pct(build, 1) ~/ 1000}ms raster p50=${pct(raster, .5) ~/ 1000} p90=${pct(raster, .9) ~/ 1000} '
          'max=${pct(raster, 1) ~/ 1000}ms slow=$slow '
          'gaps>12ms=${gaps.where((g) => g > 12000 && g < 400000).length} >20ms=${gaps.where((g) => g > 20000 && g < 400000).length} '
          'max=${gaps.where((g) => g < 400000).fold<int>(0, (a, b) => a > b ? a : b) ~/ 1000}ms',
        );
        build.clear();
        raster.clear();
        gaps.clear();
        at = DateTime.now();
      }
    });
  }
  runApp(const ProviderScope(child: AvetApp()));
}

/// What 100% of the font setting is: the text as it was at 85%, which suits the screens better.
// (100% is what 105% was before: the text a step larger for all)
const _baseText = .85 * 1.05;

final _rootNavigator = GlobalKey<NavigatorState>();

class AvetApp extends ConsumerWidget {
  const AvetApp({super.key});

  static Object? _lastVisualKey;

  ThemeData _theme(Brightness brightness, int accent) {
    final dark = brightness == Brightness.dark;
    final softStyle = Palette.style == 4;
    final m3On = softStyle && SoftTokens.m3;
    final face = softStyle ? 'Manrope' : Palette.textFonts[Palette.textFont].$1;
    final accentColor = Palette.accentFor(accent, Palette.style, dark);
    final onAccent = accentColor.computeLuminance() > 0.5
        ? const Color(0xFF151515)
        : Colors.white;
    final m3Primary = SoftTokens.accentTint(dark, accentColor);
    final m3OnPrimary = SoftTokens.m3Mono
        ? SoftTokens.scheme(dark).onPrimary
        : (m3Primary.computeLuminance() > 0.45
              ? const Color(0xFF141414)
              : Colors.white);
    final m3Scheme = m3On
        ? SoftTokens.scheme(dark).copyWith(
            primary: m3Primary,
            onPrimary: m3OnPrimary,
            primaryContainer: SoftTokens.tonalContainer(dark, accentColor),
            onPrimaryContainer: SoftTokens.onTonalContainer(dark, accentColor),
          )
        : null;
    return ThemeData(
      brightness: brightness,
      useMaterial3: true,
      // the pages open by their own transition (see openPage); the screen under them is moved by the shell
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final p in TargetPlatform.values) p: const _PlainTransition(),
        },
      ),
      fontFamily: face,
      scaffoldBackgroundColor: Palette.paper(dark),
      dialogTheme: DialogThemeData(
        backgroundColor: Palette.plate(dark),
        surfaceTintColor: Colors.transparent,
        elevation: (softStyle && !m3On) ? 8 : 0,
        shadowColor: Colors.black.withValues(alpha: dark ? .5 : .18),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(softStyle ? 28 : 24),
          side: softStyle
              ? BorderSide.none
              : BorderSide(color: Palette.ink(dark).withValues(alpha: .28)),
        ),
        titleTextStyle: TextStyle(
          fontFamily: face,
          fontWeight: FontWeight.w800,
          fontSize: 18,
          color: Palette.ink(dark),
        ),
        contentTextStyle: TextStyle(
          fontFamily: face,
          fontSize: 13.5,
          color: Palette.ink(dark),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Palette.plate(dark),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(softStyle ? 20 : 16),
          side: softStyle
              ? BorderSide.none
              : BorderSide(color: Palette.ink(dark).withValues(alpha: .28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Palette.ink(dark),
        contentTextStyle: TextStyle(
          fontFamily: face,
          fontSize: 12.5,
          color: Palette.paper(dark),
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(softStyle ? 18 : 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: Palette.ink(dark),
          textStyle: TextStyle(
            fontFamily: face,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      inputDecorationTheme: softStyle
          ? InputDecorationTheme(
              filled: true,
              fillColor: m3On
                  ? SoftTokens.well(dark)
                  : (dark ? const Color(0xFF151413) : const Color(0xFFC8C4BE)),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 13,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(
                  color: m3On ? m3Primary : accentColor,
                  width: 1.4,
                ),
              ),
              hintStyle: TextStyle(color: Palette.soft(dark)),
            )
          : InputDecorationTheme(
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(
                  color: Palette.ink(dark).withValues(alpha: .4),
                ),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Palette.ink(dark), width: 1.6),
              ),
              hintStyle: TextStyle(color: Palette.soft(dark)),
            ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: Palette.ink(dark),
        selectionHandleColor: Palette.ink(dark),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => m3On
              ? (states.contains(WidgetState.selected)
                    ? m3Scheme!.onPrimary
                    : m3Scheme!.outline)
              : (states.contains(WidgetState.selected)
                    ? (softStyle && !dark && accentColor.computeLuminance() <= 0.5
                          ? const Color(0xFFF8F6F2)
                          : onAccent)
                    : (softStyle
                          ? (dark
                                ? const Color(0xFF504E4A)
                                : const Color(0xFFF6F4F0))
                          : Palette.soft(dark))),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => m3On
              ? (states.contains(WidgetState.selected)
                    ? m3Scheme!.primary
                    : m3Scheme!.surfaceContainerHighest)
              : (states.contains(WidgetState.selected)
                    ? accentColor
                    : (softStyle
                          ? (dark
                                ? const Color(0xFF151413)
                                : const Color(0xFFC2BEB7))
                          : Colors.transparent)),
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => m3On
              ? (states.contains(WidgetState.selected)
                    ? Colors.transparent
                    : m3Scheme!.outline)
              : (states.contains(WidgetState.selected)
                    ? accentColor
                    : (softStyle
                          ? (dark
                                ? Colors.white.withValues(alpha: .08)
                                : Colors.black.withValues(alpha: .06))
                          : Palette.soft(dark))),
        ),
        thumbIcon: WidgetStateProperty.resolveWith(
          (states) => m3On
              ? (states.contains(WidgetState.selected)
                    ? Icon(Icons.check_rounded, color: m3Scheme!.primary)
                    : null)
              : Icon(
                  states.contains(WidgetState.selected)
                      ? Icons.check_rounded
                      : Icons.remove_rounded,
                  color: states.contains(WidgetState.selected)
                      ? accentColor
                      : (softStyle
                            ? (dark
                                  ? const Color(0xFFBEB9B2)
                                  : const Color(0xFF6E6A63))
                            : Palette.paper(dark)),
                ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Palette.ink(dark)
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Palette.paper(dark)
                : Palette.ink(dark),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: Palette.ink(dark).withValues(alpha: .35)),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          textStyle: WidgetStatePropertyAll(
            TextStyle(
              fontFamily: Palette.textFonts[Palette.textFont].$1,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
      colorScheme:
          m3Scheme ??
          ColorScheme.fromSeed(
            seedColor: accentColor,
            brightness: brightness,
          ).copyWith(primary: accentColor),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(
      engineProvider.select(
        (e) => (
          e.rules.theme,
          e.rules.accent,
          e.rules.paperTone,
          e.rules.digits,
          e.rules.fontScale,
          e.rules.style,
          e.rules.depth,
          e.rules.bg,
          e.rules.lightLook || e.rules.superLight,
          e.rules.textWeight,
          e.rules.textFont,
          // (on mobile data the accent is a lighter shade of itself: the network shows at a glance)
          e.network == 'mobile' && e.on,
          e.rules.softAccent,
          e.rules.sandM3,
        ),
      ),
    );
    final night = ref.watch(engineProvider.select((e) => e.rules.nightMode));
    final hour = DateTime.now().hour;
    final nightNow = night && (hour >= 23 || hour < 7);
    Palette.tone = look.$3;
    Palette.style = look.$6;
    Palette.softAccent = look.$13;
    final m3Idx = look.$2 < 0 ? Palette.monoAccent : look.$2;
    final m3Mono = m3Idx == Palette.monoAccent || m3Idx == Palette.inkAccent;
    final m3Seed = m3Mono
        ? const Color(0xFF777777)
        : Palette.accents[m3Idx.clamp(0, Palette.accents.length - 1)];
    SoftTokens.syncM3(enabled: look.$14, seed: m3Seed, mono: m3Mono);
    // (the light look: flat blocks, no glass)
    Palette.depth = look.$9 ? 0 : look.$7;
    Palette.bg = look.$8;
    Palette.textWeight = look.$10;
    Palette.textFont = look.$11;
    digitStyleNow = look.$6 == 4
        ? DigitStyle.wide
        : DigitStyle.values[look.$4.clamp(0, DigitStyle.values.length - 1)];
    return MaterialApp(
      navigatorKey: _rootNavigator,
      navigatorObservers: [_rootLog],
      // (no stretch at the end of a list: its first frame took ~28 ms to draw, a hitch at every edge)
      scrollBehavior: const _NoStretch(),
      scaffoldMessengerKey: messengerKey,
      title: 'AVET',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light, look.$2),
      darkTheme: _theme(Brightness.dark, look.$2),
      themeAnimationDuration: Duration.zero,
      themeMode: switch (nightNow ? 2 : look.$1) {
        1 => ThemeMode.light,
        2 => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        Palette.red = Palette.accentFor(look.$2, look.$6, dark, mobile: look.$12);
        Palette.mono = false;
        final visualKey = (
          dark,
          look.$2,
          look.$6,
          look.$3,
          look.$7,
          look.$8,
          look.$12,
          look.$13,
          look.$14,
        );
        if (_lastVisualKey != null && _lastVisualKey != visualKey) {
          Frozen.invalidate();
        }
        _lastVisualKey = visualKey;
        paintWindow(Palette.paper(dark), dark);
        final mq = MediaQuery.of(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
            systemNavigationBarIconBrightness:
                dark ? Brightness.light : Brightness.dark,
          ),
          child: MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(look.$5 * _baseText)),
            child: PcBack(
              navigator: _rootNavigator,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
      home: const _Boot(),
    );
  }
}

/// The launch screen until the engine has read its files, then the app (the first frames are never an empty page).
class _Boot extends ConsumerStatefulWidget {
  const _Boot();

  @override
  ConsumerState<_Boot> createState() => _BootState();
}

class _BootState extends ConsumerState<_Boot> {
  bool _held = true;

  @override
  void initState() {
    super.initState();
    // at least a moment, so the name is seen and the app does not jump
    Future<void>.delayed(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _held = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = ref.watch(engineProvider.select((e) => e.ready));
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      child: (_held || !ready)
          ? const LaunchScreen(key: ValueKey('launch'))
          : const Shell(key: ValueKey('shell')),
    );
  }
}

/// No transition of its own for a page of the navigator (the pages bring theirs).
class _PlainTransition extends PageTransitionsBuilder {
  const _PlainTransition();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

/// The app's scrolling without the overscroll's stretch (or glow): a list stops at its end.
class _NoStretch extends MaterialScrollBehavior {
  const _NoStretch();

  // (on a computer a list can also be dragged with the mouse, not only turned with its wheel)
  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    if (defaultTargetPlatform == TargetPlatform.windows)
      PointerDeviceKind.mouse,
  };

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:avet/ui/motion.dart';
import 'package:avet/ui/pixel_flag.dart' show FlatFlags;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Warm Pebble (Day #EAE7E2 on #DBD8D3) & Warm Basalt (Night #242322 on #171615)
/// tokens for the «Фарфор» (Soft UI) look, with an optional Material 3 Dynamic Tonal mode ([m3]).
abstract final class SoftTokens {
  static bool m3 = false;
  static bool _m3Mono = true;
  static bool get m3Mono => _m3Mono;
  static ColorScheme? _m3Dark;
  static ColorScheme? _m3Light;
  static final Map<int, Color> _m3Cache = {};

  static void syncM3({
    required bool enabled,
    required Color seed,
    bool mono = false,
  }) {
    if (m3 != enabled || _m3Mono != mono) _m3Cache.clear();
    m3 = enabled;
    _m3Mono = mono;
    if (!enabled) return;
    _m3Dark ??= ColorScheme.fromSeed(
      seedColor: const Color(0xFF777777),
      brightness: Brightness.dark,
      dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
    );
    _m3Light ??= ColorScheme.fromSeed(
      seedColor: const Color(0xFF777777),
      brightness: Brightness.light,
      dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
    );
  }

  static ColorScheme _scheme(bool dark) {
    final cached = dark ? _m3Dark : _m3Light;
    if (cached != null) return cached;
    final built = ColorScheme.fromSeed(
      seedColor: const Color(0xFF777777),
      brightness: dark ? Brightness.dark : Brightness.light,
      dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
    );
    if (dark) {
      _m3Dark = built;
    } else {
      _m3Light = built;
    }
    return built;
  }

  static ColorScheme scheme(bool dark) => _scheme(dark);

  static Color _calmAccent(
    Color c, {
    required double targetL,
    double maxS = 0.62,
  }) {
    final hsl = HSLColor.fromColor(c);
    if (hsl.saturation < 0.04) return c;
    return hsl
        .withSaturation(math.min(hsl.saturation, maxS))
        .withLightness(
          ui.lerpDouble(hsl.lightness, targetL, 0.55)!.clamp(0.18, 0.78),
        )
        .toColor();
  }

  static Color _cachedM3(int tag, bool dark, Color accent, Color Function() build) {
    if (_m3Cache.length > 128) _m3Cache.clear();
    final key = Object.hash(tag, dark, _m3Mono, accent.toARGB32());
    return _m3Cache.putIfAbsent(key, build);
  }

  static Color accentTint(bool dark, Color accent) {
    if (!m3) return accent;
    if (_m3Mono) return ink(dark);
    return _cachedM3(1, dark, accent, () {
      var hsl = HSLColor.fromColor(accent);
      if (hsl.saturation < 0.04) return accent;
      hsl = hsl.withSaturation(math.min(hsl.saturation, 0.60));
      if (dark) {
        var l = hsl.lightness.clamp(0.62, 0.78);
        final bgLum = const Color(0xFF1F1F1F).computeLuminance();
        var col = hsl.withLightness(l).toColor();
        while (l < 0.86 &&
            (col.computeLuminance() + 0.05) / (bgLum + 0.05) < 4.6) {
          l = (l + 0.03).clamp(0.0, 0.86);
          col = hsl.withLightness(l).toColor();
        }
        return col;
      } else {
        var l = hsl.lightness.clamp(0.18, 0.44);
        final bgLum = Colors.white.computeLuminance();
        var col = hsl.withLightness(l).toColor();
        while (l > 0.14 &&
            (bgLum + 0.05) / (col.computeLuminance() + 0.05) < 4.6) {
          l = (l - 0.03).clamp(0.14, 1.0);
          col = hsl.withLightness(l).toColor();
        }
        return col;
      }
    });
  }

  static Color tonalContainer(bool dark, Color accent) {
    if (!m3) {
      return dark
          ? Color.lerp(const Color(0xFF1F1E1C), accent, 0.24)!
          : Color.lerp(const Color(0xFFFAF8F4), accent, 0.16)!;
    }
    return _cachedM3(2, dark, accent, () {
      final base = _scheme(dark).primaryContainer;
      if (_m3Mono) return base;
      return dark
          ? Color.lerp(
              base,
              _calmAccent(accent, targetL: 0.56, maxS: 0.64),
              0.28,
            )!
          : Color.lerp(
              base,
              _calmAccent(accent, targetL: 0.36, maxS: 0.64),
              0.34,
            )!;
    });
  }

  static Color onTonalContainer(bool dark, Color accent) {
    if (!m3) {
      return dark
          ? Color.lerp(Colors.white, accent, 0.42)!
          : Color.lerp(const Color(0xFF1B1A18), accent, 0.72)!;
    }
    return _cachedM3(3, dark, accent, () {
      final base = _scheme(dark).onPrimaryContainer;
      if (_m3Mono) return base;
      return dark
          ? Color.lerp(
              base,
              _calmAccent(accent, targetL: 0.20, maxS: 0.58),
              0.30,
            )!
          : Colors.white;
    });
  }

  static Color dockBg(bool dark) {
    if (!m3) return slab(dark);
    final s = _scheme(dark);
    return dark ? s.surfaceContainerHigh : s.surfaceContainerLow;
  }

  static Color bg(bool dark) {
    if (!m3) return dark ? const Color(0xFF171615) : const Color(0xFFDBD8D3);
    final s = _scheme(dark);
    return dark ? s.surface : s.surfaceContainer;
  }

  static Color bgTop(bool dark) => m3
      ? bg(dark)
      : (dark ? const Color(0xFF1C1B1A) : const Color(0xFFDFDCD7));

  static Color bgBottom(bool dark) => m3
      ? bg(dark)
      : (dark ? const Color(0xFF131211) : const Color(0xFFD6D3CE));

  static Color slab(bool dark) {
    if (!m3) return dark ? const Color(0xFF242322) : const Color(0xFFEAE7E2);
    final s = _scheme(dark);
    return dark ? s.surfaceContainer : s.surfaceContainerLowest;
  }

  static Color slabTop(bool dark) => m3
      ? slab(dark)
      : (dark ? const Color(0xFF282725) : const Color(0xFFEFEDE8));

  static Color slabBottom(bool dark) => m3
      ? slab(dark)
      : (dark ? const Color(0xFF201F1E) : const Color(0xFFE4E1DC));

  static Color well(bool dark) {
    if (!m3) return dark ? const Color(0xFF151413) : const Color(0xFFC8C4BE);
    return _scheme(dark).surfaceContainerHigh;
  }

  static Color pillOn(bool dark) {
    if (!m3) return dark ? const Color(0xFF31302E) : const Color(0xFFF6F4F0);
    final s = _scheme(dark);
    return dark ? s.surfaceContainerHighest : s.surfaceContainerLowest;
  }

  static Color ink(bool dark) => m3
      ? _scheme(dark).onSurface
      : (dark ? const Color(0xFFF4F3F0) : const Color(0xFF191816));

  static Color muted(bool dark) => m3
      ? _scheme(dark).onSurfaceVariant
      : (dark ? const Color(0xFFA29F9A) : const Color(0xFF5E5B56));

  static Color _dayShadowBase() => const Color(0xFF706B63);

  static Color okDot(bool dark) =>
      dark ? const Color(0xFF38C97B) : const Color(0xFF26A662);

  static Color divider(bool dark) => m3
      ? _scheme(dark).outlineVariant.withValues(alpha: dark ? .45 : .60)
      : (dark ? const Color(0x18FFFFFF) : const Color(0x17191816));

  static Color hi(bool dark) => dark
      ? const Color(0xFFF5F2EC).withValues(alpha: .045)
      : Colors.white.withValues(alpha: .84);

  static Color sh(bool dark) => dark
      ? const Color(0xFF030303).withValues(alpha: .74)
      : _dayShadowBase().withValues(alpha: .44);

  static Color shSoft(bool dark) => dark
      ? const Color(0xFF030303).withValues(alpha: .56)
      : _dayShadowBase().withValues(alpha: .32);

  static Color shContact(bool dark) => dark
      ? Colors.black.withValues(alpha: .50)
      : _dayShadowBase().withValues(alpha: .20);

  static Color insetHi(bool dark) => dark
      ? const Color(0xFFF5F2EC).withValues(alpha: .075)
      : Colors.white.withValues(alpha: .82);

  static Color insetSh(bool dark) => dark
      ? const Color(0xFF030303).withValues(alpha: .76)
      : _dayShadowBase().withValues(alpha: .64);

  static Color rim(bool dark) => dark
      ? const Color(0xFFF5F2EC).withValues(alpha: .11)
      : Colors.white.withValues(alpha: .94);

  static LinearGradient backdrop(bool dark) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [bgTop(dark), bg(dark), bgBottom(dark)],
    stops: const [0.0, 0.55, 1.0],
  );

  static LinearGradient cardSurfaceGradient(bool dark) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [slabTop(dark), slab(dark), slabBottom(dark)],
    stops: const [0.0, 0.5, 1.0],
  );

  /// Plush non-faceted 3D cushion shadows: wide 360° velvet on Night, and rich dual light-bounce + deep neutral shadow on Day!
  static List<BoxShadow> raisedShadows(bool dark, {bool strong = false}) {
    if (m3) {
      return dark
          ? const []
          : [
              BoxShadow(
                color: _scheme(false).shadow.withValues(
                  alpha: strong ? .10 : .05,
                ),
                offset: const Offset(0, 2),
                blurRadius: strong ? 12 : 7,
              ),
            ];
    }
    return dark
      ? (strong
            ? [
                BoxShadow(
                  color: const Color(0xFF030303).withValues(alpha: .68),
                  offset: const Offset(0, 3),
                  blurRadius: 32,
                  spreadRadius: 2,
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF030303).withValues(alpha: .50),
                  offset: const Offset(0, 2),
                  blurRadius: 15,
                  spreadRadius: 0.5,
                ),
              ])
      : (strong
            ? [
                BoxShadow(
                  color: hi(false),
                  offset: const Offset(0, -5),
                  blurRadius: 18,
                  spreadRadius: 0,
                ),
                BoxShadow(
                  color: sh(false),
                  offset: const Offset(0, 9),
                  blurRadius: 28,
                  spreadRadius: 1,
                ),
                BoxShadow(
                  color: shContact(false),
                  offset: const Offset(0, 3),
                  blurRadius: 8,
                ),
              ]
            : [
                BoxShadow(
                  color: hi(false).withValues(alpha: .76),
                  offset: const Offset(0, -2.5),
                  blurRadius: 9,
                ),
                BoxShadow(
                  color: shSoft(false),
                  offset: const Offset(0, 4.5),
                  blurRadius: 14,
                  spreadRadius: 0.5,
                ),
              ]);
  }

  static ShapeDecoration raisedDeco(
    bool dark, {
    double radius = 22,
    Color? color,
    bool strong = false,
    Color? borderColor,
    double borderWidth = 1,
  }) => ShapeDecoration(
    color: color ?? slab(dark),
    shape: RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
      side: borderColor == null
          ? BorderSide.none
          : BorderSide(color: borderColor, width: borderWidth),
    ),
    shadows: raisedShadows(dark, strong: strong),
  );

  static ShapeDecoration pillDeco(bool dark, {double radius = 16}) =>
      ShapeDecoration(
        color: pillOn(dark),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
        shadows: m3
            ? const []
            : [
          BoxShadow(
            color: shSoft(dark),
            offset: const Offset(0, 3),
            blurRadius: 8,
          ),
          BoxShadow(
            color: hi(dark),
            offset: const Offset(0, -1),
            blurRadius: 2,
          ),
        ],
      );

  static ShapeDecoration recessedDeco(bool dark, {double radius = 16}) =>
      ShapeDecoration(
        color: well(dark),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

/// Tactile physical press feedback wrapper (subtle spring scale + optional click haptic).
class SoftPress extends StatefulWidget {
  const SoftPress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.96,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final bool haptic;

  @override
  State<SoftPress> createState() => _SoftPressState();
}

class _SoftPressState extends State<SoftPress> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null && widget.onLongPress == null) return widget.child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) {
          setState(() => _down = false);
        },
        onTap: widget.onTap == null
            ? null
            : () {
              if (widget.haptic && hapticsNow && !reduceMotionNow) {
                HapticFeedback.selectionClick();
              }
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              setState(() => _down = false);
              if (widget.haptic && hapticsNow && !reduceMotionNow) {
                HapticFeedback.mediumImpact();
              }
              widget.onLongPress!();
            },
      child: AnimatedScale(
        scale: _down && !reduceMotionNow ? widget.pressedScale : 1.0,
        duration: reduceMotionNow
            ? Duration.zero
            : const Duration(milliseconds: 115),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
      ),
    );
  }
}

/// One-shot staggered tactile entrance for home blocks (instant when reduced motion is enabled).
class SoftEnter extends StatefulWidget {
  const SoftEnter({
    super.key,
    required this.child,
    this.delayMs = 0,
  });

  final Widget child;
  final int delayMs;

  @override
  State<SoftEnter> createState() => _SoftEnterState();
}

class _SoftEnterState extends State<SoftEnter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _opacity = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.045),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    if (reduceMotionNow) {
      _ctrl.value = 1;
    } else if (widget.delayMs == 0) {
      _ctrl.forward();
    } else {
      Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _ctrl.forward();
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotionNow) return widget.child;
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// Borderless in «Плавная лунка» mode so raised porcelain cards and pills never look faceted or outlined.
class _RimHighlightPainter extends CustomPainter {
  const _RimHighlightPainter({
    required this.radius,
    required this.circle,
    required this.color,
  });

  final double radius;
  final bool circle;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(_RimHighlightPainter old) => false;
}

/// A soft raised matte pill/thumb with directional top-left rim highlight (no 4-sided outline).
class SoftPill extends StatelessWidget {
  const SoftPill({
    super.key,
    required this.child,
    this.radius = 17,
    this.color,
    this.width,
    this.height,
    this.alignment = Alignment.center,
    this.padding,
  });

  final Widget child;
  final double radius;
  final Color? color;
  final double? width;
  final double? height;
  final AlignmentGeometry alignment;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (SoftTokens.m3) {
      return Container(
        width: width,
        height: height,
        padding: padding,
        alignment: alignment,
        decoration: ShapeDecoration(
          color: color ?? SoftTokens.pillOn(dark),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          shadows: dark ? const [] : SoftTokens.raisedShadows(false),
        ),
        child: child,
      );
    }
    return CustomPaint(
      foregroundPainter: _RimHighlightPainter(
        radius: radius,
        circle: false,
        color: SoftTokens.rim(dark),
      ),
      child: Container(
        width: width,
        height: height,
        padding: padding,
        alignment: alignment,
        decoration: SoftTokens.raisedDeco(
          dark,
          radius: radius,
          color: color ?? SoftTokens.pillOn(dark),
        ),
        child: child,
      ),
    );
  }
}

/// A soft raised matte surface (dual neutral-cool drop shadow + directional top-left rim highlight).
class SoftRaised extends StatelessWidget {
  const SoftRaised({
    super.key,
    required this.child,
    this.radius = 24,
    this.borderRadius,
    this.padding,
    this.color,
    this.strong = false,
    this.circle = false,
    this.width,
    this.height,
    this.borderColor,
    this.borderWidth = 1,
    this.onTap,
  });

  final Widget child;
  final double radius;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final bool strong;
  final bool circle;
  final double? width;
  final double? height;
  final Color? borderColor;
  final double borderWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final useGrad = strong && color == null;
    final side = borderColor == null
        ? BorderSide.none
        : BorderSide(color: borderColor!, width: borderWidth);
    final inner = Container(
      width: width,
      height: height,
      padding: padding,
      decoration: ShapeDecoration(
        color: useGrad ? null : (color ?? SoftTokens.slab(dark)),
        gradient: useGrad ? SoftTokens.cardSurfaceGradient(dark) : null,
        shape: circle
            ? CircleBorder(side: side)
            : RoundedSuperellipseBorder(
                borderRadius: borderRadius ?? BorderRadius.circular(radius),
                side: side,
              ),
        shadows: SoftTokens.raisedShadows(dark, strong: strong),
      ),
      child: child,
    );
    final box = borderColor != null
        ? inner
        : CustomPaint(
            foregroundPainter: _RimHighlightPainter(
              radius: radius,
              circle: circle,
              color: SoftTokens.rim(dark),
            ),
            child: inner,
          );
    if (onTap == null) return box;
    return SoftPress(onTap: onTap, child: box);
  }
}

/// A recessed matte groove/well with clipped dual inner shadow.
class SoftRecessed extends StatelessWidget {
  const SoftRecessed({
    super.key,
    required this.child,
    this.radius = 22,
    this.padding,
    this.color,
    this.circle = false,
    this.depth = 1.0,
    this.width,
    this.height,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final bool circle;
  final double depth;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = color ?? SoftTokens.well(dark);
    if (SoftTokens.m3) {
      return Container(
        width: width,
        height: height,
        padding: padding,
        decoration: ShapeDecoration(
          color: fill,
          shape: circle
              ? const CircleBorder()
              : RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(radius),
                ),
        ),
        child: child,
      );
    }
    return CustomPaint(
      painter: _InnerShadowPainter(
        color: fill,
        radius: radius,
        circle: circle,
        depth: depth,
        darkShadow: SoftTokens.insetSh(dark),
        lightHighlight: SoftTokens.insetHi(dark),
      ),
      child: Container(
        width: width,
        height: height,
        padding: padding,
        child: child,
      ),
    );
  }
}

class _InnerShadowPainter extends CustomPainter {
  const _InnerShadowPainter({
    required this.color,
    required this.radius,
    required this.circle,
    required this.depth,
    required this.darkShadow,
    required this.lightHighlight,
  });

  final Color color;
  final double radius;
  final bool circle;
  final double depth;
  final Color darkShadow;
  final Color lightHighlight;

  static const _sigmaOffsets = [
    -0.95,
    -0.50,
    -0.15,
    0.15,
    0.45,
    0.78,
    1.12,
    1.48,
    1.88,
    2.32,
  ];
  static const _gaussianCdf = [
    0.829,
    0.691,
    0.560,
    0.440,
    0.326,
    0.218,
    0.131,
    0.069,
    0.030,
    0.010,
  ];

  /// Zero-blur Gaussian-profile inner shadow using 10 concentric `drawDRRect` iso-contours
  /// (avoids Impeller's slow CPU path tessellation + offscreen Gaussian blur for evenOdd paths).
  static void _paintInsetBand(
    Canvas canvas,
    Rect rect,
    RRect inner,
    Color color,
    double maxAlpha,
    double sigma,
  ) {
    if (maxAlpha <= 0.001 || sigma <= 0.01) return;
    final pad = sigma * 2.5 + 8.0;
    final outer = RRect.fromRectAndRadius(
      rect.inflate(pad),
      Radius.circular(math.max(inner.tlRadiusX, inner.tlRadiusY) + pad),
    );
    var covered = 0.0;
    for (var k = _sigmaOffsets.length - 1; k >= 0; k--) {
      final want = (maxAlpha * _gaussianCdf[k]).clamp(0.0, 0.999);
      if (want <= covered + 0.0005) continue;
      final stepAlpha = ((want - covered) / (1.0 - covered)).clamp(0.0, 1.0);
      final d = _sigmaOffsets[k] * sigma;
      final hole = d >= 0 ? inner.deflate(d) : inner.inflate(-d);
      final paint = Paint()..color = color.withValues(alpha: stepAlpha);
      if (hole.width <= 0.5 || hole.height <= 0.5) {
        canvas.drawRect(rect, paint);
      } else {
        canvas.drawDRRect(outer, hole, paint);
      }
      covered = want;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1) return;
    final rect = Offset.zero & size;
    final r = circle ? math.min(size.width, size.height) / 2 : radius;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r));
    final rse = circle ? null : RSuperellipse.fromRectAndRadius(rect, Radius.circular(r));
    final isDarkWell = color.computeLuminance() < 0.15;

    if (color.a > 0) {
      // «Плавная лунка» (Seamless Molded Dimple): deeper core contrast (0.38 Night / 0.28 Day)
      // so grooves have lush unmistakable tactile depth on both themes!
      final rimBase = Color.lerp(
        color,
        isDarkWell ? SoftTokens.slab(true) : SoftTokens.slab(false),
        isDarkWell ? 0.38 : 0.28,
      )!;
      if (rse != null) {
        canvas.drawRSuperellipse(rse, Paint()..color = rimBase);
      } else {
        canvas.drawRRect(rrect, Paint()..color = rimBase);
      }
    }

    canvas.save();
    if (rse != null) {
      canvas.clipRSuperellipse(rse);
    } else {
      canvas.clipRRect(rrect);
    }
    if (color.a > 0) {
      final coreInset = (math.min(size.width, size.height) * 0.10).clamp(
        2.4,
        5.8,
      );
      final coreBlur = (coreInset * 1.35).clamp(3.6, 8.2);
      canvas.drawRRect(
        rrect.deflate(coreInset * 0.55),
        Paint()
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, coreBlur),
      );
    }
    final sigma = (isDarkWell ? 9.0 : 7.8) * depth;
    _paintInsetBand(
      canvas,
      rect,
      rrect
          .deflate(isDarkWell ? 1.0 : 0.6)
          .shift(Offset(0, (isDarkWell ? 0.8 : 2.2) * depth)),
      darkShadow,
      darkShadow.a * (isDarkWell ? 0.62 : 0.92),
      sigma,
    );

    // On Day, add a wide soft lower pillow bounce (zero sharp 1px line!) to amplify lush sunken depth
    if (!isDarkWell && lightHighlight.a > 0) {
      _paintInsetBand(
        canvas,
        rect,
        rrect.shift(Offset(0, -2.4 * depth)),
        lightHighlight,
        lightHighlight.a * 0.82,
        4.6 * depth,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InnerShadowPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.circle != circle ||
      old.depth != depth ||
      old.darkShadow != darkShadow ||
      old.lightHighlight != lightHighlight;
}

/// Sculpted circular «Фарфор» flag medallion: recessed circular porcelain collar + raised domed satin flag cabochon
/// with 360° specular rim highlight (no rectangular border or clipped corners).
class SoftFlagMedallion extends StatefulWidget {
  const SoftFlagMedallion({
    super.key,
    required this.flag,
    this.size = 52,
  });

  final String? flag;
  final double size;

  @override
  State<SoftFlagMedallion> createState() => _SoftFlagMedallionState();
}

class _SoftFlagMedallionState extends State<SoftFlagMedallion> {
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final flag = widget.flag;
    final code = (flag == null || flag.isEmpty) ? null : _flagCodeOf(flag);
    final hasVector = code != null && _SoftCircleFlagPainter.supports(code);
    final flatImage = (!hasVector && flag != null && flag.isNotEmpty)
        ? FlatFlags.of(flag, () {
            if (mounted) setState(() {});
          })
        : null;

    final pad = (widget.size * 0.115).clamp(4.5, 6.5);
    final inner = widget.size - pad * 2;

    return SoftRecessed(
      circle: true,
      width: widget.size,
      height: widget.size,
      color: SoftTokens.well(dark),
      padding: EdgeInsets.all(pad),
      child: Container(
        width: inner,
        height: inner,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: SoftTokens.slab(dark),
          boxShadow: SoftTokens.raisedShadows(dark),
        ),
        child: CustomPaint(
          painter: _SoftCircleFlagPainter(
            code: code,
            flatImage: flatImage,
            dark: dark,
            fallbackColor: SoftTokens.muted(dark),
          ),
          foregroundPainter: _RimHighlightPainter(
            radius: inner / 2,
            circle: true,
            color: Colors.white.withValues(alpha: dark ? .24 : .72),
          ),
        ),
      ),
    );
  }

  static String? _flagCodeOf(String flag) {
    final runes = flag.runes.toList();
    if (runes.length < 2) return null;
    final a = runes[0] - 0x1F1E6;
    final b = runes[1] - 0x1F1E6;
    if (a < 0 || a > 25 || b < 0 || b > 25) return null;
    return String.fromCharCodes([0x41 + a, 0x41 + b]);
  }
}

class _SoftCircleFlagPainter extends CustomPainter {
  const _SoftCircleFlagPainter({
    required this.code,
    required this.flatImage,
    required this.dark,
    required this.fallbackColor,
  });

  final String? code;
  final ui.Image? flatImage;
  final bool dark;
  final Color fallbackColor;

  static bool supports(String code) => _painters.containsKey(code);

  static Paint _fill(int argb) => Paint()
    ..color = Color(argb)
    ..isAntiAlias = true;

  static void Function(Canvas, double) _h(
    List<int> colors, [
    List<double>? weights,
  ]) {
    final w = weights ?? List<double>.filled(colors.length, 1.0);
    final total = w.fold<double>(0, (a, b) => a + b);
    return (canvas, s) {
      var y = 0.0;
      for (var i = 0; i < colors.length; i++) {
        final h = s * w[i] / total;
        canvas.drawRect(Rect.fromLTWH(-1, y, s + 2, h + 0.8), _fill(colors[i]));
        y += h;
      }
    };
  }

  static void Function(Canvas, double) _v(List<int> colors) => (canvas, s) {
    final w = s / colors.length;
    for (var i = 0; i < colors.length; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * w, -1, w + 0.8, s + 2),
        _fill(colors[i]),
      );
    }
  };

  static void Function(Canvas, double) _nordic(
    int bg,
    int cross, {
    int? inner,
  }) => (canvas, s) {
    canvas.drawRect(Rect.fromLTWH(-1, -1, s + 2, s + 2), _fill(bg));
    final cx = s * 0.30;
    final cw = s * 0.20;
    final cy = s * 0.40;
    canvas.drawRect(Rect.fromLTWH(cx, -1, cw, s + 2), _fill(cross));
    canvas.drawRect(Rect.fromLTWH(-1, cy, s + 2, cw), _fill(cross));
    if (inner != null) {
      final iw = cw * 0.48;
      final pad = (cw - iw) / 2;
      canvas.drawRect(
        Rect.fromLTWH(cx + pad, -1, iw, s + 2),
        _fill(inner),
      );
      canvas.drawRect(
        Rect.fromLTWH(-1, cy + pad, s + 2, iw),
        _fill(inner),
      );
    }
  };

  static Path _starPath(Offset center, double outerR, double innerR) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outerR : innerR;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = Offset(
        center.dx + math.cos(a) * r,
        center.dy + math.sin(a) * r,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    return path..close();
  }

  // Refined satin palette tailored for circular porcelain cabochons (no harsh #000000 hole or toxic neon primaries)
  static final Map<String, void Function(Canvas, double)> _painters = {
    'DE': _h([0xFF1F2229, 0xFFC92A2A, 0xFFE8B923]),
    'NL': _h([0xFFB02530, 0xFFF4F5F7, 0xFF234B8E]),
    'EE': _h([0xFF1B74C4, 0xFF1F2229, 0xFFF4F5F7]),
    'LV': _h([0xFF96323B, 0xFFF4F5F7, 0xFF96323B], [2, 1.1, 2]),
    'LT': _h([0xFFEAB31A, 0xFF176D48, 0xFFBD2D33]),
    'PL': _h([0xFFF4F5F7, 0xFFD1263E], [1, 1]),
    'RU': _h([0xFFF4F5F7, 0xFF1D479E, 0xFFCC2E28]),
    'UA': _h([0xFF185BB4, 0xFFEEC81B], [1, 1]),
    'AT': _h([0xFFD93240, 0xFFF4F5F7, 0xFFD93240]),
    'HU': _h([0xFFC7303E, 0xFFF4F5F7, 0xFF457353]),
    'BG': _h([0xFFF4F5F7, 0xFF158D68, 0xFFCA3020]),
    'ES': _h([0xFFAD2026, 0xFFE9B916, 0xFFAD2026], [1, 1.8, 1]),
    'LU': _h([0xFFD93442, 0xFFF4F5F7, 0xFF1E9AD3]),
    'AM': _h([0xFFCC2B2B, 0xFF1B4598, 0xFFE6961E]),
    'RS': _h([0xFFC1343C, 0xFF1E4488, 0xFFF4F5F7]),
    'SG': (canvas, s) {
      _h([0xFFD93440, 0xFFF4F5F7], [1, 1])(canvas, s);
      canvas.drawCircle(
        Offset(s * 0.34, s * 0.27),
        s * 0.13,
        _fill(0xFFF4F5F7),
      );
      canvas.drawCircle(
        Offset(s * 0.39, s * 0.27),
        s * 0.115,
        _fill(0xFFD93440),
      );
    },
    'FR': _v([0xFF184F99, 0xFFF4F5F7, 0xFFD93B34]),
    'IT': _v([0xFF148A47, 0xFFF4F5F7, 0xFFC8313B]),
    'BE': _v([0xFF1F2229, 0xFFEBC934, 0xFFD8343C]),
    'RO': _v([0xFF173685, 0xFFECC524, 0xFFC72434]),
    'IE': _v([0xFF1D925F, 0xFFF4F5F7, 0xFFE8823A]),
    'SE': _nordic(0xFF1468A3, 0xFFF0C319),
    'FI': _nordic(0xFFF4F5F7, 0xFF143C84),
    'DK': _nordic(0xFFC21D37, 0xFFF4F5F7),
    'NO': _nordic(0xFFB81B38, 0xFFF4F5F7, inner: 0xFF122862),
    'IS': _nordic(0xFF164896, 0xFFF4F5F7, inner: 0xFFCC2636),
    'CH': (canvas, s) {
      canvas.drawRect(Rect.fromLTWH(-1, -1, s + 2, s + 2), _fill(0xFFCC2B24));
      final w = _fill(0xFFF4F5F7);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(s / 2, s / 2),
            width: s * 0.19,
            height: s * 0.56,
          ),
          Radius.circular(s * 0.03),
        ),
        w,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(s / 2, s / 2),
            width: s * 0.56,
            height: s * 0.19,
          ),
          Radius.circular(s * 0.03),
        ),
        w,
      );
    },
    'JP': (canvas, s) {
      canvas.drawRect(Rect.fromLTWH(-1, -1, s + 2, s + 2), _fill(0xFFF4F5F7));
      canvas.drawCircle(Offset(s / 2, s / 2), s * 0.27, _fill(0xFFBC1835));
    },
    'TR': (canvas, s) {
      canvas.drawRect(Rect.fromLTWH(-1, -1, s + 2, s + 2), _fill(0xFFC9242B));
      canvas.drawCircle(Offset(s * 0.43, s * 0.50), s * 0.22, _fill(0xFFF4F5F7));
      canvas.drawCircle(Offset(s * 0.485, s * 0.50), s * 0.175, _fill(0xFFC9242B));
      canvas.drawPath(
        _starPath(Offset(s * 0.67, s * 0.50), s * 0.105, s * 0.042),
        _fill(0xFFF4F5F7),
      );
    },
    'KZ': (canvas, s) {
      canvas.drawRect(Rect.fromLTWH(-1, -1, s + 2, s + 2), _fill(0xFF159BB8));
      canvas.drawCircle(Offset(s * 0.52, s * 0.48), s * 0.20, _fill(0xFFF0C628));
    },
    'CZ': (canvas, s) {
      _h([0xFFF4F5F7, 0xFFCC2832], [1, 1])(canvas, s);
      final tri = Path()
        ..moveTo(-1, -1)
        ..lineTo(s * 0.52, s * 0.50)
        ..lineTo(-1, s + 1)
        ..close();
      canvas.drawPath(tri, _fill(0xFF1B4B8F));
    },
    'AE': (canvas, s) {
      _h([0xFF178248, 0xFFF4F5F7, 0xFF1F2229])(canvas, s);
      canvas.drawRect(Rect.fromLTWH(-1, -1, s * 0.31, s + 2), _fill(0xFFC9262E));
    },
    'PT': (canvas, s) {
      canvas.drawRect(Rect.fromLTWH(-1, -1, s * 0.43, s + 2), _fill(0xFF186E3D));
      canvas.drawRect(
        Rect.fromLTWH(s * 0.42, -1, s * 0.62, s + 2),
        _fill(0xFFC4262E),
      );
      canvas.drawCircle(Offset(s * 0.42, s * 0.50), s * 0.16, _fill(0xFFE8BE25));
    },
    'CA': (canvas, s) {
      canvas.drawRect(Rect.fromLTWH(-1, -1, s + 2, s + 2), _fill(0xFFF4F5F7));
      canvas.drawRect(Rect.fromLTWH(-1, -1, s * 0.25, s + 2), _fill(0xFFCC262E));
      canvas.drawRect(
        Rect.fromLTWH(s * 0.75, -1, s * 0.27, s + 2),
        _fill(0xFFCC262E),
      );
      canvas.drawPath(
        _starPath(Offset(s * 0.50, s * 0.50), s * 0.18, s * 0.085),
        _fill(0xFFCC262E),
      );
    },
    'GB': (canvas, s) {
      canvas.drawRect(Rect.fromLTWH(-1, -1, s + 2, s + 2), _fill(0xFF12296E));
      for (final (col, w) in [(0xFFF4F5F7, s * 0.19), (0xFFC61D34, s * 0.075)]) {
        final p = _fill(col)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w;
        canvas.drawLine(Offset.zero, Offset(s, s), p);
        canvas.drawLine(Offset(s, 0), Offset(0, s), p);
      }
      canvas.drawRect(
        Rect.fromLTWH(s * 0.36, -1, s * 0.28, s + 2),
        _fill(0xFFF4F5F7),
      );
      canvas.drawRect(
        Rect.fromLTWH(-1, s * 0.36, s + 2, s * 0.28),
        _fill(0xFFF4F5F7),
      );
      canvas.drawRect(
        Rect.fromLTWH(s * 0.415, -1, s * 0.17, s + 2),
        _fill(0xFFC61D34),
      );
      canvas.drawRect(
        Rect.fromLTWH(-1, s * 0.415, s + 2, s * 0.17),
        _fill(0xFFC61D34),
      );
    },
    'US': (canvas, s) {
      const stripes = 9;
      final sh = s / stripes;
      for (var i = 0; i < stripes; i++) {
        canvas.drawRect(
          Rect.fromLTWH(-1, i * sh, s + 2, sh + 0.6),
          _fill(i.isEven ? 0xFFB8293A : 0xFFF4F5F7),
        );
      }
      final cw = s * 0.52;
      final ch = sh * 5;
      canvas.drawRect(Rect.fromLTWH(-1, -1, cw + 1, ch + 1), _fill(0xFF283A72));
      final dot = _fill(0xFFF4F5F7);
      for (var r = 0; r < 3; r++) {
        for (var c = 0; c < 3; c++) {
          canvas.drawCircle(
            Offset(s * (0.13 + c * 0.13), ch * (0.24 + r * 0.26)),
            s * 0.026,
            dot,
          );
        }
      }
    },
    'GR': (canvas, s) {
      const stripes = 9;
      final sh = s / stripes;
      for (var i = 0; i < stripes; i++) {
        canvas.drawRect(
          Rect.fromLTWH(-1, i * sh, s + 2, sh + 0.6),
          _fill(i.isEven ? 0xFF175BA6 : 0xFFF4F5F7),
        );
      }
      final cSide = sh * 5;
      canvas.drawRect(Rect.fromLTWH(-1, -1, cSide + 1, cSide + 1), _fill(0xFF175BA6));
      canvas.drawRect(
        Rect.fromLTWH(cSide * 0.39, -1, cSide * 0.22, cSide + 1),
        _fill(0xFFF4F5F7),
      );
      canvas.drawRect(
        Rect.fromLTWH(-1, cSide * 0.39, cSide + 1, cSide * 0.22),
        _fill(0xFFF4F5F7),
      );
    },
  };

  void _paintFallbackGlobe(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.28;
    final p = Paint()
      ..color = fallbackColor.withValues(alpha: .72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..isAntiAlias = true;
    canvas.drawCircle(c, r, p);
    canvas.drawOval(
      Rect.fromCenter(center: c, width: r * 1.05, height: r * 2),
      p,
    );
    canvas.drawLine(Offset(c.dx - r, c.dy), Offset(c.dx + r, c.dy), p);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 2 || size.height <= 2) return;
    final rect = Offset.zero & size;
    final s = size.width;

    canvas.save();
    canvas.clipPath(Path()..addOval(rect));

    final vec = code == null ? null : _painters[code!];
    if (vec != null) {
      vec(canvas, s);
    } else if (flatImage != null) {
      final iw = flatImage!.width.toDouble();
      final ih = flatImage!.height.toDouble();
      final side = math.min(iw, ih);
      final src = Rect.fromLTWH((iw - side) / 2, (ih - side) / 2, side, side);
      canvas.drawImageRect(
        flatImage!,
        src,
        rect,
        Paint()
          ..filterQuality = FilterQuality.high
          ..isAntiAlias = true,
      );
    } else {
      _paintFallbackGlobe(canvas, size);
      canvas.restore();
      return;
    }

    // Domed matte porcelain cabochon glaze: soft top-left satin highlight + subtle bottom-right depth shade
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: dark ? .14 : .20),
            Colors.transparent,
            Colors.black.withValues(alpha: dark ? .24 : .12),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(rect),
    );

    canvas.restore();

    // Subtle full-360° hairline inner ring so dark stripes remain crisply defined all around
    canvas.drawCircle(
      rect.center,
      s / 2 - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..isAntiAlias = true
        ..color = dark
            ? Colors.white.withValues(alpha: .11)
            : const Color(0xFF16181C).withValues(alpha: .12),
    );
  }

  @override
  bool shouldRepaint(_SoftCircleFlagPainter old) =>
      old.code != code ||
      !identical(old.flatImage, flatImage) ||
      old.dark != dark ||
      old.fallbackColor != fallbackColor;
}

/// Gentle status LED indicator (steady at rest for zero idle GPU load; softly pulsing when [pulse] is true, e.g. high ping).
class SoftLiveLed extends StatefulWidget {
  const SoftLiveLed({
    super.key,
    required this.active,
    required this.color,
    this.size = 7.0,
    this.pulse = false,
  });

  final bool active;
  final Color color;
  final double size;
  final bool pulse;

  @override
  State<SoftLiveLed> createState() => _SoftLiveLedState();
}

class _SoftLiveLedState extends State<SoftLiveLed>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  bool get _shouldPulse => widget.active && widget.pulse && !reduceMotionNow;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (_shouldPulse) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(SoftLiveLed old) {
    super.didUpdateWidget(old);
    if (_shouldPulse) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else if (_pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.color.withValues(alpha: .35),
          shape: BoxShape.circle,
        ),
      );
    }
    if (!_shouldPulse) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: widget.color.withValues(alpha: 0.48),
              blurRadius: 5.5,
            ),
          ],
        ),
      );
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_pulse.value);
          return Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: widget.color.withValues(alpha: 0.35 + 0.45 * t),
                  blurRadius: 5 + 4 * t,
                  spreadRadius: 0.5 * t,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Recessed circular radial stability gauge with smoothly animated progress arc.
class SoftRingGauge extends StatelessWidget {
  const SoftRingGauge({
    super.key,
    required this.progress,
    required this.label,
    required this.accent,
    this.size = 70,
  });

  final double progress;
  final String label;
  final Color accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final clamped = progress.clamp(0.0, 1.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SoftRecessed(
            circle: true,
            depth: 1.0,
            color: SoftTokens.well(dark),
            width: size,
            height: size,
            child: const SizedBox.expand(),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: clamped),
            duration: reduceMotionNow
                ? Duration.zero
                : const Duration(milliseconds: 520),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => CustomPaint(
              size: Size.square(size),
              painter: _RingGaugePainter(
                progress: v,
                accent: accent,
                track: dark
                    ? Colors.white.withValues(alpha: .07)
                    : const Color(0xFF16181C).withValues(alpha: .08),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(size * 0.21),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.3,
                  color: accent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  const _RingGaugePainter({
    required this.progress,
    required this.accent,
    required this.track,
  });

  final double progress;
  final Color accent;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final stroke = (size.width * 0.068).clamp(3.6, 5.2);
    final radius = size.width * 0.405;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (progress <= 0.001) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      progress * math.pi * 2,
      false,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingGaugePainter old) =>
      old.progress != progress || old.accent != accent || old.track != track;
}

/// 4-bar tactile LED signal equalizer for active servers ratio.
class SoftSignalBars extends StatelessWidget {
  const SoftSignalBars({
    super.key,
    required this.ratio,
    required this.active,
    required this.accent,
  });

  final double ratio;
  final bool active;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lit = !active
        ? 0
        : (ratio <= 0
              ? 0
              : (ratio * 4).ceil().clamp(1, 4));
    const heights = [8.0, 13.0, 18.0, 22.0];
    return SizedBox(
      height: 22,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            AnimatedContainer(
              duration: reduceMotionNow
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              width: 4,
              height: heights[i],
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                color: i < lit ? accent : SoftTokens.well(dark),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Physical hardware rocker switch button (recessed when OFF, raised porcelain keycap + lit LED when ON).
class SoftRockerSwitch extends StatelessWidget {
  const SoftRockerSwitch({
    super.key,
    required this.label,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = SoftTokens.ink(dark);
    final muted = SoftTokens.muted(dark);

    final inner = FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: reduceMotionNow
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? accent : muted.withValues(alpha: .32),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: accent.withValues(alpha: .65),
                          blurRadius: 7,
                        ),
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Golos Text',
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w800 : FontWeight.w700,
                color: active ? ink : muted,
              ),
            ),
          ],
        ),
      ),
    );

    return SoftPress(
      onTap: onTap,
      pressedScale: 0.95,
      child: SizedBox(
        height: 40,
        child: AnimatedSwitcher(
          duration: reduceMotionNow
              ? Duration.zero
              : const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: active
              ? SoftPill(
                  key: const ValueKey('on'),
                  height: 40,
                  radius: 20,
                  child: inner,
                )
              : SoftRecessed(
                  key: const ValueKey('off'),
                  height: 40,
                  radius: 20,
                  color: SoftTokens.well(dark),
                  child: Center(child: inner),
                ),
        ),
      ),
    );
  }
}

/// Centerpiece recessed power dial with smoothly animated accent arc, breathing glow, expanding activation ripple & morphing tactile core.
class SoftDial extends StatefulWidget {
  const SoftDial({
    super.key,
    required this.size,
    required this.on,
    required this.connecting,
    required this.accent,
    required this.progress,
    required this.onTap,
  });

  final double size;
  final bool on;
  final bool connecting;
  final Color accent;
  final double progress;
  final VoidCallback onTap;

  @override
  State<SoftDial> createState() => _SoftDialState();
}

class _SoftDialState extends State<SoftDial> with TickerProviderStateMixin {
  bool _pressed = false;
  late final AnimationController _spin;
  late final AnimationController _breathe;
  late final AnimationController _elev;
  late final AnimationController _wave;
  late final AnimationController _arc;
  double _arcTarget = 0.0;

  double _computeTargetProgress() => widget.connecting
      ? 0.34
      : (widget.on ? widget.progress.clamp(0.18, 0.92) : 0.0);

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _breathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
      value: 1.0,
    );
    _elev = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
      value: widget.on || widget.connecting ? 1.0 : 0.0,
    );
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
    _arcTarget = _computeTargetProgress();
    _arc = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: _arcTarget,
    );
    _syncAnims(stateChanged: true);
  }

  void _syncAnims({bool stateChanged = false}) {
    final targetElev = widget.on || widget.connecting ? 1.0 : 0.0;
    final nextArc = _computeTargetProgress();
    if (reduceMotionNow) {
      _spin.stop();
      _breathe.stop();
      _wave.stop();
      _elev.value = targetElev;
      _arcTarget = nextArc;
      _arc.value = nextArc;
      return;
    }
    final arcMoved = (nextArc - _arcTarget).abs() > 0.004;
    if (stateChanged || arcMoved) {
      _arcTarget = nextArc;
      _arc.animateTo(
        nextArc,
        duration: stateChanged
            ? const Duration(milliseconds: 620)
            : _kSoftProbeGlide,
        curve: _kSoftProbeCurve,
      );
    }
    if (stateChanged) {
      _elev.animateTo(
        targetElev,
        duration: const Duration(milliseconds: 440),
        curve: targetElev > 0.5 ? Curves.easeOutCubic : Curves.easeInOutCubic,
      );
    }
    if (widget.connecting) {
      if (!_spin.isAnimating) _spin.repeat();
      _breathe.stop();
      _breathe.value = 1.0;
    } else if (widget.on) {
      _spin.stop();
      // One-shot warm glow swell on connect or quality shift (skipped in M3 where glow is off so GPU sleeps at 0 FPS).
      if (SoftTokens.m3) {
        _breathe.stop();
        _breathe.value = 1.0;
      } else if (stateChanged || (arcMoved && !_breathe.isAnimating)) {
        _breathe.forward(from: 0);
      }
    } else {
      _spin.stop();
      _breathe.stop();
      _breathe.value = 1.0;
    }
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DoubleProperty('arcValue', _arc.value));
  }

  @override
  void didUpdateWidget(SoftDial old) {
    super.didUpdateWidget(old);
    final wasActive = old.on || old.connecting;
    final nowActive = widget.on || widget.connecting;
    final stateChanged = old.on != widget.on || old.connecting != widget.connecting;
    if ((wasActive != nowActive || (!old.on && widget.on)) &&
        !reduceMotionNow) {
      _wave.forward(from: 0);
    }
    _syncAnims(stateChanged: stateChanged);
  }

  @override
  void dispose() {
    _spin.dispose();
    _breathe.dispose();
    _elev.dispose();
    _wave.dispose();
    _arc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lipPad = (widget.size * 0.038).clamp(5.0, 9.0);
    final wellSize = widget.size - lipPad * 2;
    final coreSize = wellSize * 0.625;
    final ink = SoftTokens.ink(dark);
    final muted = SoftTokens.muted(dark);
    final wellColor = SoftTokens.well(dark);
    final slabColor = SoftTokens.m3
        ? SoftTokens.pillOn(dark)
        : SoftTokens.slab(dark);

    final dialCore = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        if (hapticsNow && !reduceMotionNow) HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed && !reduceMotionNow ? 0.93 : 1.0,
        duration: reduceMotionNow
            ? Duration.zero
            : const Duration(milliseconds: 115),
        curve: Curves.easeOutCubic,
        child: AnimatedBuilder(
          animation: _elev,
          builder: (context, _) {
            final e = _elev.value.clamp(0.0, 1.0);
            final liftScale = 0.965 + 0.035 * e;
            final coreFill = Color.lerp(wellColor, slabColor, e)!;
            final iconCol = Color.lerp(muted, ink, e)!;
            if (SoftTokens.m3) {
              final tonalBg = SoftTokens.tonalContainer(dark, widget.accent);
              final onTonal = SoftTokens.onTonalContainer(dark, widget.accent);
              final m3CoreFill = Color.lerp(
                SoftTokens.slab(dark),
                tonalBg,
                e,
              )!;
              final m3IconCol = Color.lerp(muted, onTonal, e)!;
              return Transform.scale(
                scale: liftScale,
                child: Container(
                  width: coreSize,
                  height: coreSize,
                  decoration: BoxDecoration(
                    color: m3CoreFill,
                    shape: BoxShape.circle,
                  ),
                  child: _coreContent(
                    m3IconCol,
                    muted,
                    wellSize,
                    labelColor: widget.on ? onTonal : null,
                  ),
                ),
              );
            }
            return Transform.scale(
              scale: liftScale,
              child: CustomPaint(
                painter: e < 0.99
                    ? _InnerShadowPainter(
                        color: Colors.transparent,
                        radius: coreSize / 2,
                        circle: true,
                        depth: 1.1 * (1.0 - e),
                        darkShadow: SoftTokens.insetSh(
                          dark,
                        ).withValues(
                          alpha: SoftTokens.insetSh(dark).a * (1.0 - e),
                        ),
                        lightHighlight: SoftTokens.insetHi(
                          dark,
                        ).withValues(
                          alpha: SoftTokens.insetHi(dark).a * (1.0 - e),
                        ),
                      )
                    : null,
                foregroundPainter: e > 0.04
                    ? _RimHighlightPainter(
                        radius: coreSize / 2,
                        circle: true,
                        color: SoftTokens.rim(dark).withValues(
                          alpha: SoftTokens.rim(dark).a * e,
                        ),
                      )
                    : null,
                child: Container(
                  width: coreSize,
                  height: coreSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: coreFill,
                    boxShadow: e > 0.04
                        ? [
                            for (final s in SoftTokens.raisedShadows(
                              dark,
                              strong: true,
                            ))
                              BoxShadow(
                                color: s.color.withValues(
                                  alpha: s.color.a * e,
                                ),
                                offset: s.offset * e,
                                blurRadius: s.blurRadius * e,
                                spreadRadius: s.spreadRadius * e,
                              ),
                          ]
                        : null,
                  ),
                  child: _coreContent(iconCol, muted, wellSize),
                ),
              ),
            );
          },
        ),
      ),
    );

    final dialStack = Stack(
      alignment: Alignment.center,
      children: [
        SoftRecessed(
          circle: true,
          depth: 1.55,
          color: wellColor,
          width: wellSize,
          height: wellSize,
          child: const SizedBox.expand(),
        ),
        // Soft expanding tactile pressure ripple when toggling or completing connection
        AnimatedBuilder(
          animation: _wave,
          builder: (context, _) {
            if (!_wave.isAnimating) return const SizedBox.shrink();
            final wt = Curves.easeOutCubic.transform(_wave.value);
            final r =
                coreSize * 0.50 + (wellSize * 0.48 - coreSize * 0.50) * wt;
            return IgnorePointer(
              child: Container(
                width: r * 2,
                height: r * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: SoftTokens.accentTint(dark, widget.accent).withValues(
                      alpha: 0.34 * (1.0 - wt),
                    ),
                    width: 2.2 * (1.0 - 0.45 * wt),
                  ),
                ),
              ),
            );
          },
        ),
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: Listenable.merge([_arc, _spin, _breathe]),
            builder: (context, _) {
              final showGlow = widget.on && !widget.connecting && !SoftTokens.m3;
              final glow = showGlow && !reduceMotionNow && _breathe.isAnimating
                  ? 0.56 + 0.44 * math.sin(math.pi * _breathe.value)
                  : 0.56;
              return CustomPaint(
                size: Size.square(wellSize),
                painter: _DialArcPainter(
                  accent: SoftTokens.accentTint(dark, widget.accent),
                  track: dark
                      ? Colors.white.withValues(alpha: .06)
                      : const Color(0xFF16181C).withValues(alpha: .065),
                  progress: _arc.value,
                  rotation: widget.connecting
                      ? _spin.value * math.pi * 2
                      : -math.pi * 0.25,
                  strokeWidth: wellSize * (dark ? 0.036 : 0.040),
                  showGlow: showGlow,
                  glowIntensity: glow,
                  dark: dark,
                ),
              );
            },
          ),
        ),
        dialCore,
      ],
    );

    return Semantics(
      button: true,
      label: widget.on ? 'Выключить VPN' : 'Включить VPN',
      child: SoftTokens.m3
          ? Container(
              width: widget.size,
              height: widget.size,
              padding: EdgeInsets.all(lipPad),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: wellColor,
              ),
              child: dialStack,
            )
          : SoftRaised(
              circle: true,
              width: widget.size,
              height: widget.size,
              padding: EdgeInsets.all(lipPad),
              child: dialStack,
            ),
    );
  }

  Widget _coreContent(
    Color iconColor,
    Color muted,
    double wellSize, {
    Color? labelColor,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final stateKey = widget.connecting
        ? 'connecting'
        : (widget.on ? 'on' : 'off');
    final label = widget.connecting
        ? 'Подключение'
        : (widget.on ? 'Защищено' : 'Включить');
    return Padding(
      padding: EdgeInsets.all(wellSize * 0.065),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedSwitcher(
            duration: reduceMotionNow
                ? Duration.zero
                : const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutBack,
            switchOutCurve: Curves.easeInCubic,
            child: widget.connecting
                ? SizedBox(
                    key: const ValueKey('ico-conn'),
                    width: wellSize * 0.16,
                    height: wellSize * 0.16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      strokeCap: StrokeCap.round,
                      color: SoftTokens.m3
                          ? (labelColor ??
                                SoftTokens.accentTint(dark, widget.accent))
                          : widget.accent,
                    ),
                  )
                : Icon(
                    Icons.power_settings_new_rounded,
                    key: ValueKey('ico-${widget.on}'),
                    size: wellSize * 0.195,
                    color: iconColor,
                  ),
          ),
          SizedBox(height: wellSize * 0.028),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AnimatedSwitcher(
              duration: reduceMotionNow
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.25),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: Text(
                label,
                key: ValueKey(stateKey),
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: (wellSize * 0.068).clamp(10.5, 13.5),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.15,
                  color:
                      labelColor ??
                      (widget.on || widget.connecting
                          ? (SoftTokens.m3
                                ? SoftTokens.accentTint(dark, widget.accent)
                                : widget.accent)
                          : muted),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DialArcPainter extends CustomPainter {
  const _DialArcPainter({
    required this.accent,
    required this.track,
    required this.progress,
    required this.rotation,
    required this.strokeWidth,
    this.showGlow = false,
    this.glowIntensity = 0.0,
    this.dark = true,
  });

  final Color accent;
  final Color track;
  final double progress;
  final double rotation;
  final double strokeWidth;
  final bool showGlow;
  final double glowIntensity;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.412;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth * 0.9,
    );

    final clamped = progress.clamp(0.0, 0.94);
    if (clamped <= 0.001) return;
    final sweep = clamped * math.pi * 2;
    const tau = math.pi * 2;
    const pad = 0.07;
    final tailCol = accent.withValues(alpha: dark ? .24 : .36);
    final midCol = accent.withValues(alpha: dark ? .78 : .84);
    final s1 = (pad / tau).clamp(0.01, 0.12);
    final s2 = ((pad + sweep * 0.56) / tau).clamp(s1 + 0.01, 0.94);
    final s3 = ((pad + sweep + 0.04) / tau).clamp(s2 + 0.01, 0.985);

    // Full 0..2π periodic SweepGradient whose start (0.0) and end (1.0) share the exact same color,
    // preventing any 0/2π seam wrap or round-cap shimmer in Impeller.
    final shader = SweepGradient(
      colors: [tailCol, tailCol, midCol, accent, tailCol],
      stops: [0.0, s1, s2, s3, 1.0],
      transform: GradientRotation(rotation - pad),
    ).createShader(rect);

    if (showGlow) {
      final baseAlpha =
          (dark ? 0.10 : 0.13) + (dark ? 0.12 : 0.10) * glowIntensity;
      for (final (widthMul, alphaMul) in const [
        (2.55, 0.24),
        (1.95, 0.40),
        (1.45, 0.58),
      ]) {
        canvas.drawArc(
          rect,
          rotation,
          sweep,
          false,
          Paint()
            ..color = accent.withValues(alpha: baseAlpha * alphaMul)
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth * widthMul
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    canvas.drawArc(
      rect,
      rotation,
      sweep,
      false,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_DialArcPainter old) =>
      old.accent != accent ||
      old.track != track ||
      old.progress != progress ||
      old.rotation != rotation ||
      old.strokeWidth != strokeWidth ||
      old.showGlow != showGlow ||
      old.glowIntensity != glowIntensity ||
      old.dark != dark;
}

const _kSoftProbeGlide = Duration(milliseconds: 820);
const _kSoftProbePulse = Duration(milliseconds: 1080);
const _kSoftProbeCurve = Cubic(0.42, 0.0, 0.16, 1.0);
const kSoftProbeGlide = _kSoftProbeGlide;
const kSoftProbeCurve = _kSoftProbeCurve;

/// Bespoke Soft UI animated ping display: right-aligned odometer drum with smooth width interpolation
/// synchronized 1:1 with [SoftPacketScale] on every [probeSeq] tick + sonar pulse dot.
class SoftPingDisplay extends StatefulWidget {
  const SoftPingDisplay({
    super.key,
    required this.ping,
    required this.probeSeq,
    required this.active,
    required this.slow,
    required this.size,
    required this.color,
    required this.unitColor,
    required this.accent,
  });

  final int? ping;
  final int probeSeq;
  final bool active;
  final bool slow;
  final double size;
  final Color color;
  final Color unitColor;
  final Color accent;

  @override
  State<SoftPingDisplay> createState() => _SoftPingDisplayState();
}

class _SoftPingDisplayState extends State<SoftPingDisplay>
    with TickerProviderStateMixin {
  static const _glyphChars = [
    '0',
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    '—',
  ];

  int _dir = 1;
  late String _shownText;
  late String _fromText;
  late final AnimationController _roll;
  late final AnimationController _sonar;

  String? _styleKey;
  double _digitBase = 0;
  double _unitW = 0;
  double _unitH = 0;
  double _unitBase = 0;
  final Map<String, TextPainter> _glyphPainters = {};
  final Map<String, double> _glyphWidths = {};

  String _formatPing(int? p) => p == null ? '—' : '$p';

  @override
  void initState() {
    super.initState();
    _shownText = _formatPing(widget.ping);
    _fromText = _shownText;
    _roll = AnimationController(
      vsync: this,
      duration: _kSoftProbeGlide,
      value: 1.0,
    );
    _sonar = AnimationController(
      vsync: this,
      duration: _kSoftProbePulse,
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(SoftPingDisplay old) {
    super.didUpdateWidget(old);
    final nextText = _formatPing(widget.ping);
    if (!widget.active) {
      _roll.stop();
      _roll.value = 1.0;
      _sonar.stop();
      _sonar.value = 1.0;
      _shownText = nextText;
      _fromText = nextText;
      return;
    }

    final textChanged = nextText != _shownText;
    final probeArrived = widget.probeSeq != old.probeSeq;

    if (textChanged) {
      if (widget.ping != null && old.ping != null) {
        _dir = widget.ping! >= old.ping! ? 1 : -1;
      } else {
        _dir = 1;
      }
      _fromText = _shownText;
      _shownText = nextText;
      if (!reduceMotionNow && old.active) {
        _roll.forward(from: 0);
      } else {
        _roll.value = 1.0;
        _fromText = _shownText;
      }
    }

    if ((probeArrived || (textChanged && old.active)) && !reduceMotionNow) {
      _sonar.forward(from: 0);
    }
  }

  void _disposeGlyphs() {
    for (final tp in _glyphPainters.values) {
      tp.dispose();
    }
    _glyphPainters.clear();
    _glyphWidths.clear();
  }

  @override
  void dispose() {
    _disposeGlyphs();
    _roll.dispose();
    _sonar.dispose();
    super.dispose();
  }

  void _ensureGlyphCache(
    TextStyle digitStyle,
    TextStyle unitStyle,
    TextHeightBehavior behavior,
    double fontSize,
    double unitFontSize,
  ) {
    final key =
        '${fontSize.toStringAsFixed(2)}|${unitFontSize.toStringAsFixed(2)}|${widget.color.toARGB32()}';
    if (_styleKey == key) return;
    _disposeGlyphs();
    for (final ch in _glyphChars) {
      final tp = TextPainter(
        text: TextSpan(text: ch, style: digitStyle),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
        textHeightBehavior: behavior,
      )..layout();
      _glyphPainters[ch] = tp;
      _glyphWidths[ch] = math.max(8.0, tp.width);
      if (ch == '6') {
        _digitBase = tp.computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
      }
    }
    final tpUnit = TextPainter(
      text: TextSpan(text: 'мс', style: unitStyle),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      textHeightBehavior: behavior,
    )..layout();
    _unitW = tpUnit.width;
    _unitH = tpUnit.height;
    _unitBase = tpUnit.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    tpUnit.dispose();
    _styleKey = key;
  }

  double _textWidth(String s) {
    var sum = 0.0;
    for (var i = 0; i < s.length; i++) {
      sum += _glyphWidths[s[i]] ?? 24.0;
    }
    return sum;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, box) {
        final boxH = box.maxHeight.isFinite && box.maxHeight > 0
            ? box.maxHeight
            : math.max(24.0, widget.size);
        const topPad = 2.2;
        const botPad = 4.2;
        // Manrope-700.ttf exact glyf bounds: yMax = 0.735*fs, yMin = -0.015*fs -> total 0.750*fs.
        final targetInkSpan = math.max(16.0, boxH - topPad - botPad);
        final fontSize = targetInkSpan / 0.750;

        const digitHeightBehavior = TextHeightBehavior(
          applyHeightToFirstAscent: true,
          applyHeightToLastDescent: true,
        );
        final style = TextStyle(
          inherit: false,
          fontFamily: 'Manrope',
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.37,
          letterSpacing: -fontSize * 0.035,
          color: widget.color,
        );
        final unitFontSize = (boxH * 0.245).clamp(13.0, 17.5);
        final unitStyle = TextStyle(
          inherit: false,
          fontFamily: 'Manrope',
          fontSize: unitFontSize,
          fontWeight: FontWeight.w700,
          height: 1.30,
          letterSpacing: -0.2,
          color: widget.unitColor,
        );

        _ensureGlyphCache(
          style,
          unitStyle,
          digitHeightBehavior,
          fontSize,
          unitFontSize,
        );

        final digitInkTop = _digitBase - 0.735 * fontSize;
        final shiftY = topPad - digitInkTop;
        final baselineY = shiftY + _digitBase;

        final graphitePulse = SoftTokens.m3
            ? SoftTokens.muted(dark)
            : (dark ? const Color(0xFF98948E) : const Color(0xFF6E6B65));
        final pulseColor = widget.slow ? widget.accent : graphitePulse;

        final sideW = math.max(_unitW + 2.0, 14.0);
        const gapW = 5.5;
        final unitTopY = baselineY - _unitBase;
        final unitXTopY = baselineY - 0.54 * unitFontSize;
        final sonarTopY = math.max(1.0, unitXTopY - 19.0);

        return RepaintBoundary(
          child: AnimatedBuilder(
            animation: _roll,
            builder: (context, unitColumn) {
              final t = _roll.isAnimating
                  ? _kSoftProbeCurve.transform(_roll.value)
                  : 1.0;
              final fromW = _textWidth(_fromText);
              final toW = _textWidth(_shownText);
              final digitsW = t >= 0.999
                  ? toW
                  : ui.lerpDouble(fromW, toW, t)!;
              final natW = digitsW + gapW + sideW;

              final rowContent = Semantics(
                label: '$_shownText мс',
                child: SizedBox(
                  width: natW,
                  height: boxH,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: digitsW,
                        height: boxH,
                        child: CustomPaint(
                          painter: _PingDrumPainter(
                            fromText: _fromText,
                            toText: _shownText,
                            t: t,
                            dir: _dir,
                            shiftY: shiftY,
                            boxH: boxH,
                            painters: _glyphPainters,
                            widths: _glyphWidths,
                          ),
                        ),
                      ),
                      const SizedBox(width: gapW),
                      unitColumn!,
                    ],
                  ),
                ),
              );

              if (!box.maxWidth.isFinite ||
                  box.maxWidth <= 0 ||
                  natW <= box.maxWidth) {
                return Align(
                  alignment: Alignment.centerRight,
                  widthFactor: 1.0,
                  child: rowContent,
                );
              }
              final ratio = box.maxWidth / natW;
              if (ratio >= 0.74) {
                return SizedBox(
                  width: box.maxWidth,
                  height: boxH,
                  child: FittedBox(
                    fit: BoxFit.fill,
                    child: rowContent,
                  ),
                );
              }
              return SizedBox(
                width: box.maxWidth,
                height: boxH,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: natW * 0.74,
                    height: boxH,
                    child: FittedBox(fit: BoxFit.fill, child: rowContent),
                  ),
                ),
              );
            },
            child: SizedBox(
              width: sideW,
              height: boxH,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (widget.active)
                    Positioned(
                      left: 0,
                      top: sonarTopY,
                      width: 13,
                      height: 13,
                      child: RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _sonar,
                          builder: (context, _) {
                            final st = const Cubic(
                              0.22,
                              0.65,
                              0.20,
                              1.0,
                            ).transform(_sonar.value);
                            return CustomPaint(
                              painter: _SonarDotPainter(
                                color: pulseColor,
                                t: _sonar.isAnimating ? st : 1.0,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    top: unitTopY,
                    width: sideW + 4,
                    height: _unitH,
                    child: Text(
                      'мс',
                      maxLines: 1,
                      textScaler: TextScaler.noScaling,
                      textHeightBehavior: digitHeightBehavior,
                      style: unitStyle,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PingDrumPainter extends CustomPainter {
  const _PingDrumPainter({
    required this.fromText,
    required this.toText,
    required this.t,
    required this.dir,
    required this.shiftY,
    required this.boxH,
    required this.painters,
    required this.widths,
  });

  final String fromText;
  final String toText;
  final double t;
  final int dir;
  final double shiftY;
  final double boxH;
  final Map<String, TextPainter> painters;
  final Map<String, double> widths;

  void _paintGlyph(
    Canvas canvas,
    String ch,
    double x,
    double y,
    double slotW,
    double alpha,
  ) {
    if (alpha <= 0.01) return;
    final tp = painters[ch];
    if (tp == null) return;
    final gw = widths[ch] ?? tp.width;
    final gx = x + (slotW - gw) * 0.5;
    if (alpha >= 0.995) {
      tp.paint(canvas, Offset(gx, y));
      return;
    }
    canvas.saveLayer(
      Rect.fromLTWH(x - 4, -8, slotW + 8, boxH + 16),
      Paint()..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0)),
    );
    tp.paint(canvas, Offset(gx, y));
    canvas.restore();
  }

  void _paintRollingGlyph(
    Canvas canvas,
    String ch,
    double x,
    double y,
    double dy,
    double travel,
    double slotW,
    double alpha,
  ) {
    if (alpha <= 0.01) return;
    final scaleY = 0.86 + 0.14 * (1.0 - (dy.abs() / travel).clamp(0.0, 1.0));
    final cy = boxH * 0.5;
    canvas.save();
    canvas.translate(0, cy);
    canvas.scale(1.0, scaleY);
    canvas.translate(0, -cy);
    _paintGlyph(canvas, ch, x, y, slotW, alpha);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 0.999 || fromText == toText) {
      var x = 0.0;
      for (var i = 0; i < toText.length; i++) {
        final ch = toText[i];
        final w = widths[ch] ?? 24.0;
        final tp = painters[ch];
        tp?.paint(canvas, Offset(x, shiftY));
        x += w;
      }
      return;
    }

    // Align digits by place value from the RIGHT (ones, tens, hundreds) so 98 <-> 104
    // expands/collapses the hundreds digit smoothly on the left without shifting ones/tens!
    // Full drum pitch (boxH * 1.04 > glyph ink height) keeps outgoing & incoming digits cleanly separated with zero overlap,
    // and a soft vertical drum-aperture mask melts rolling edges smoothly with zero hard horizontal cut!
    final maxSlots = math.max(fromText.length, toText.length);
    final travel = boxH * 1.04;
    final layerBounds = Rect.fromLTRB(-6, -8, size.width + 6, boxH + 8);

    // 1) Paint stationary unchanged digits directly at 100% crisp contrast (no edge fade!)
    var x = 0.0;
    for (var k = 0; k < maxSlots; k++) {
      final place = maxSlots - 1 - k;
      final oldIdx = fromText.length - 1 - place;
      final newIdx = toText.length - 1 - place;
      final oldCh = oldIdx >= 0 ? fromText[oldIdx] : null;
      final newCh = newIdx >= 0 ? toText[newIdx] : null;
      final oldW = oldCh == null ? 0.0 : (widths[oldCh] ?? 24.0);
      final newW = newCh == null ? 0.0 : (widths[newCh] ?? 24.0);
      final slotW = ui.lerpDouble(oldW, newW, t)!;
      if (oldCh == newCh && newCh != null) {
        _paintGlyph(canvas, newCh, x, shiftY, slotW, 1.0);
      }
      x += slotW;
    }

    // 2) Paint rolling digits inside a soft vertical drum aperture (zero overlap + zero razor cut!)
    canvas.saveLayer(layerBounds, Paint());
    x = 0.0;
    for (var k = 0; k < maxSlots; k++) {
      final place = maxSlots - 1 - k;
      final oldIdx = fromText.length - 1 - place;
      final newIdx = toText.length - 1 - place;
      final oldCh = oldIdx >= 0 ? fromText[oldIdx] : null;
      final newCh = newIdx >= 0 ? toText[newIdx] : null;
      final oldW = oldCh == null ? 0.0 : (widths[oldCh] ?? 24.0);
      final newW = newCh == null ? 0.0 : (widths[newCh] ?? 24.0);
      final slotW = ui.lerpDouble(oldW, newW, t)!;

      if (oldCh != newCh) {
        if (oldCh != null) {
          final outAlpha = math
              .pow((1.0 - t * 1.25).clamp(0.0, 1.0), 1.6)
              .toDouble();
          final outDy = -dir * travel * t;
          _paintRollingGlyph(
            canvas,
            oldCh,
            x,
            shiftY + outDy,
            outDy,
            travel,
            slotW,
            outAlpha,
          );
        }
        if (newCh != null) {
          final inAlpha = Curves.easeInOutQuad.transform(
            ((t - 0.08) / 0.92).clamp(0.0, 1.0),
          );
          final inDy = dir * travel * (1.0 - t);
          _paintRollingGlyph(
            canvas,
            newCh,
            x,
            shiftY + inDy,
            inDy,
            travel,
            slotW,
            inAlpha,
          );
        }
      }
      x += slotW;
    }

    canvas.drawRect(
      layerBounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          Offset(0, layerBounds.top),
          Offset(0, layerBounds.bottom),
          const [
            Color(0x00FFFFFF),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x00FFFFFF),
          ],
          const [0.0, 0.30, 0.70, 1.0],
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PingDrumPainter old) =>
      old.fromText != fromText ||
      old.toText != toText ||
      old.t != t ||
      old.dir != dir ||
      old.shiftY != shiftY ||
      old.boxH != boxH;
}

/// Odometer drum-roll transition mirroring [SoftPingDisplay] (`820ms`,
/// `Cubic(0.42, 0.0, 0.16, 1.0)`, cylindrical `scaleY` foreshortening,
/// zero-overlap crossfade, and soft vertical aperture fade).
class SoftDrumRoll extends StatefulWidget {
  const SoftDrumRoll({
    super.key,
    required this.valueKey,
    required this.child,
    required this.height,
    this.dir = 1,
    this.duration = _kSoftProbeGlide,
  });

  final String valueKey;
  final Widget child;
  final double height;
  final int dir;
  final Duration duration;

  @override
  State<SoftDrumRoll> createState() => _SoftDrumRollState();
}

class _SoftDrumRollState extends State<SoftDrumRoll>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late String _shownKey;
  late Widget _shownChild;
  Widget? _fromChild;
  int _rollDir = 1;

  @override
  void initState() {
    super.initState();
    _shownKey = widget.valueKey;
    _shownChild = widget.child;
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(SoftDrumRoll old) {
    super.didUpdateWidget(old);
    if (widget.valueKey != _shownKey) {
      _fromChild = _shownChild;
      _shownKey = widget.valueKey;
      _shownChild = widget.child;
      _rollDir = widget.dir == 0 ? 1 : widget.dir;
      if (!reduceMotionNow) {
        _ctrl.forward(from: 0.0);
      } else {
        _ctrl.value = 1.0;
        _fromChild = null;
      }
    } else {
      _shownChild = widget.child;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _rollingItem(Widget child, double dy, double travel, double alpha) {
    final scaleY = 0.86 + 0.14 * (1.0 - (dy.abs() / travel).clamp(0.0, 1.0));
    return Transform.translate(
      offset: Offset(0, dy),
      child: Transform.scale(
        scaleX: 1.0,
        scaleY: scaleY,
        child: Opacity(opacity: alpha.clamp(0.0, 1.0), child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          if (!_ctrl.isAnimating || _fromChild == null || _ctrl.value >= 0.999) {
            return Center(child: _shownChild);
          }
          final t = _kSoftProbeCurve.transform(_ctrl.value);
          final travel = widget.height * 0.92;
          final outAlpha = math
              .pow((1.0 - t * 1.25).clamp(0.0, 1.0), 1.6)
              .toDouble();
          final outDy = -_rollDir * travel * t;
          final inAlpha = Curves.easeInOutQuad.transform(
            ((t - 0.08) / 0.92).clamp(0.0, 1.0),
          );
          final inDy = _rollDir * travel * (1.0 - t);

          return ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => ui.Gradient.linear(
              Offset.zero,
              Offset(0, bounds.height),
              const [
                Color(0x00FFFFFF),
                Color(0xFFFFFFFF),
                Color(0xFFFFFFFF),
                Color(0x00FFFFFF),
              ],
              const [0.0, 0.18, 0.82, 1.0],
            ),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.hardEdge,
              children: [
                if (outAlpha > 0.01)
                  _rollingItem(_fromChild!, outDy, travel, outAlpha),
                if (inAlpha > 0.01)
                  _rollingItem(_shownChild, inDy, travel, inAlpha),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SonarDotPainter extends CustomPainter {
  const _SonarDotPainter({required this.color, required this.t});

  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    if (t < 0.99) {
      canvas.drawCircle(
        c,
        2.5 + 7.2 * t,
        Paint()
          ..color = color.withValues(alpha: 0.48 * (1.0 - t))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
    canvas.drawCircle(c, 3.0, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SonarDotPainter old) =>
      old.color != color || old.t != t;
}

/// Sculpted Soft UI Packet-Loss & Ping-Quality Scale (24 recent probe capsules inside a recessed groove).
/// Moves in 1:1 synchronized conveyor rhythm with [SoftPingDisplay] on every [probeSeq] tick.
class SoftPacketScale extends StatefulWidget {
  const SoftPacketScale({
    super.key,
    required this.pings,
    required this.currentPing,
    required this.lossPercent,
    required this.slowAt,
    required this.active,
    required this.accent,
    this.probeSeq = 0,
    this.barHeight = 36,
  });

  final List<int?> pings;
  final int? currentPing;
  final double lossPercent;
  final int slowAt;
  final bool active;
  final Color accent;
  final int probeSeq;
  final double barHeight;

  @override
  State<SoftPacketScale> createState() => _SoftPacketScaleState();
}

class _SoftPacketScaleState extends State<SoftPacketScale>
    with SingleTickerProviderStateMixin {
  static const _slots = 24;
  late final AnimationController _anim;
  List<int?> _prevTail = const [];
  bool _sliding = false;

  List<int?> _tailOf(List<int?> list) =>
      list.length > _slots ? list.sublist(list.length - _slots) : list;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: _kSoftProbePulse,
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(SoftPacketScale old) {
    super.didUpdateWidget(old);
    final probeArrived = widget.probeSeq != old.probeSeq ||
        (widget.probeSeq == 0 &&
            (widget.pings.length != old.pings.length ||
                widget.currentPing != old.currentPing));
    if (!widget.active || reduceMotionNow) {
      if (_anim.isAnimating) _anim.stop();
      _anim.value = 1.0;
      _sliding = false;
    } else if (probeArrived) {
      final oldTail = _tailOf(old.pings);
      _prevTail = List<int?>.of(oldTail);
      _sliding = old.active && oldTail.isNotEmpty;
      _anim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = SoftTokens.muted(dark);
    final lossRounded = widget.lossPercent.round().clamp(0, 100);
    final tail = widget.pings.length > _slots
        ? widget.pings.sublist(widget.pings.length - _slots)
        : widget.pings;

    // Refined satin graphite when ping is OK, and theme accent when ping is high or packets drop
    final okGraphite = SoftTokens.m3
        ? (dark ? const Color(0xFF767676) : const Color(0xFF6A6A6A))
        : (dark ? const Color(0xFF787570) : const Color(0xFF6E6B65));
    final okGraphiteFresh = SoftTokens.m3
        ? (dark ? const Color(0xFFA0A0A0) : const Color(0xFF4A4A4A))
        : (dark ? const Color(0xFF9E9A94) : const Color(0xFF4F4C47));
    final okTextGraphite = SoftTokens.m3
        ? SoftTokens.muted(dark)
        : (dark ? const Color(0xFFBEBAB3) : const Color(0xFF524F4A));
    final highCol = widget.accent;
    final emptySlotCol = SoftTokens.m3
        ? SoftTokens.ink(dark).withValues(alpha: dark ? .14 : .11)
        : (dark
              ? const Color(0xFFF4F3F0).withValues(alpha: .15)
              : const Color(0xFF191816).withValues(alpha: .11));
    final grooveCol = SoftTokens.well(dark);

    final fastCut = math.min(125, (widget.slowAt * 0.42).round());
    final p = widget.currentPing ??
        (tail.isNotEmpty ? tail.whereType<int>().lastOrNull : null);

    String statusText;
    Color statusColor;
    if (!widget.active) {
      statusText = 'Ожидание';
      statusColor = muted;
    } else if (p == null && tail.isEmpty) {
      statusText = 'Замер связи…';
      statusColor = muted;
    } else if (lossRounded >= 15) {
      statusText = '$lossRounded% потерь · слабая связь';
      statusColor = highCol;
    } else if (p != null && p >= widget.slowAt) {
      statusText = lossRounded > 0
          ? '$lossRounded% потерь · высокий пинг'
          : '0% · высокий пинг';
      statusColor = highCol;
    } else if (p != null && p >= fastCut) {
      statusText = lossRounded > 0
          ? '$lossRounded% потерь · средний пинг'
          : '0% · средний пинг';
      statusColor = lossRounded > 0 ? highCol : okTextGraphite;
    } else {
      final quality = (p != null && p < 80) ? 'отличный пинг' : 'хороший пинг';
      statusText = lossRounded > 0
          ? '$lossRounded% потерь · $quality'
          : '0% · $quality';
      statusColor = lossRounded > 0 ? highCol : okTextGraphite;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: SizedBox(
            height: 18,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'ПОТЕРИ И СВЯЗЬ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textHeightBehavior: const TextHeightBehavior(
                        applyHeightToFirstAscent: false,
                        applyHeightToLastDescent: false,
                      ),
                      strutStyle: const StrutStyle(
                        fontFamily: 'Manrope',
                        fontSize: 10.5,
                        height: 1.1,
                        forceStrutHeight: true,
                      ),
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        height: 1.1,
                        color: muted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: AnimatedSwitcher(
                        duration: reduceMotionNow
                            ? Duration.zero
                            : const Duration(milliseconds: 420),
                        switchInCurve: Curves.easeInOutCubic,
                        switchOutCurve: Curves.easeInOutCubic,
                        layoutBuilder: (currentChild, previousChildren) =>
                            Stack(
                              alignment: Alignment.centerRight,
                              children: [
                                ...previousChildren,
                                ?currentChild,
                              ],
                            ),
                        child: KeyedSubtree(
                          key: ValueKey(
                            '$statusText|${statusColor.toARGB32()}',
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (widget.active) ...[
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5.5),
                              ],
                              Text(
                                statusText,
                                maxLines: 1,
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                strutStyle: const StrutStyle(
                                  fontFamily: 'Manrope',
                                  fontSize: 12,
                                  height: 1.15,
                                  forceStrutHeight: true,
                                ),
                                style: TextStyle(
                                  fontFamily: 'Manrope',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.1,
                                  height: 1.15,
                                  color: statusColor,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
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
              ],
            ),
          ),
        ),
        const SizedBox(height: 7),
        RepaintBoundary(
          child: SoftRecessed(
            height: widget.barHeight,
            radius: widget.barHeight / 2,
            color: grooveCol,
            depth: 1.0,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: AnimatedBuilder(
              animation: _anim,
              builder: (context, _) {
                final raw = _anim.value;
                // Exact 820ms _kSoftProbeCurve glide matching SoftPingDisplay._roll + 1080ms pulse matching _sonar!
                final slideRatio =
                    _kSoftProbePulse.inMilliseconds /
                    _kSoftProbeGlide.inMilliseconds;
                final slideT = _anim.isAnimating && _sliding
                    ? _kSoftProbeCurve.transform(
                        (raw * slideRatio).clamp(0.0, 1.0),
                      )
                    : 1.0;
                final flare = _anim.isAnimating && !reduceMotionNow
                    ? math.pow(math.sin(math.pi * raw), 1.35).toDouble()
                    : 0.0;
                return CustomPaint(
                  size: Size.infinite,
                  painter: _PacketScalePainter(
                    tail: tail,
                    prevTail: _prevTail,
                    sliding: _sliding && _anim.isAnimating,
                    slideT: slideT,
                    flare: flare,
                    active: widget.active,
                    slowAt: widget.slowAt,
                    fastCut: fastCut,
                    dark: dark,
                    okGraphite: okGraphite,
                    okGraphiteFresh: okGraphiteFresh,
                    highCol: highCol,
                    emptySlotCol: emptySlotCol,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _PacketScalePainter extends CustomPainter {
  const _PacketScalePainter({
    required this.tail,
    required this.prevTail,
    required this.sliding,
    required this.slideT,
    required this.flare,
    required this.active,
    required this.slowAt,
    required this.fastCut,
    required this.dark,
    required this.okGraphite,
    required this.okGraphiteFresh,
    required this.highCol,
    required this.emptySlotCol,
  });

  static const _slots = 24;

  final List<int?> tail;
  final List<int?> prevTail;
  final bool sliding;
  final double slideT;
  final double flare;
  final bool active;
  final int slowAt;
  final int fastCut;
  final bool dark;
  final Color okGraphite;
  final Color okGraphiteFresh;
  final Color highCol;
  final Color emptySlotCol;

  double _heightFactorOf(int? sample) {
    if (sample == null) return 1.0;
    if (sample >= slowAt) return 0.50;
    if (sample >= fastCut) return 0.68;
    return sample < 75 ? 0.94 : 0.84;
  }

  void _drawCapsule(
    Canvas canvas, {
    required double x,
    required double cy,
    required double barW,
    required double maxH,
    required double hFactor,
    required Color baseColor,
    required double alpha,
    double glowAlpha = 0.0,
    double glowSigma = 3.0,
  }) {
    if (alpha <= 0.01) return;
    final h = math.max(3.5, maxH * hFactor);
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, cy - h * 0.5, barW, h),
      const Radius.circular(4),
    );
    if (glowAlpha > 0.01) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = baseColor.withValues(alpha: glowAlpha.clamp(0.0, 1.0))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowSigma),
      );
    }
    canvas.drawRRect(
      rrect,
      Paint()..color = baseColor.withValues(alpha: alpha.clamp(0.0, 1.0)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 4 || size.height <= 2) return;
    final gap = size.width < 240 ? 2.5 : 4.0;
    final barW = (size.width - gap * (_slots - 1)) / _slots;
    final step = barW + gap;
    final cy = size.height * 0.5;
    final maxH = size.height;
    final padEmpty = _slots - tail.length;

    if (!active || tail.isEmpty) {
      for (var i = 0; i < _slots; i++) {
        _drawCapsule(
          canvas,
          x: i * step,
          cy: cy,
          barW: barW,
          maxH: maxH,
          hFactor: 0.44,
          baseColor: emptySlotCol,
          alpha: emptySlotCol.a,
        );
      }
      return;
    }

    final useEdgeFeather = sliding && slideT < 0.999;
    final layerBounds = Rect.fromLTRB(0, -3, size.width, size.height + 3);
    if (useEdgeFeather) {
      canvas.saveLayer(layerBounds, Paint());
    } else {
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(
          layerBounds,
          Radius.circular(math.min(size.height * 0.5, 14)),
        ),
      );
    }

    // 1) Empty waiting slots on the left
    for (var i = 0; i < padEmpty; i++) {
      _drawCapsule(
        canvas,
        x: i * step,
        cy: cy,
        barW: barW,
        maxH: maxH,
        hFactor: 0.44,
        baseColor: emptySlotCol,
        alpha: emptySlotCol.a,
      );
    }
    // Fade out the empty dot at [padEmpty] while the conveyor glides left into it
    if (sliding && slideT < 0.999 && prevTail.length < _slots && padEmpty < _slots) {
      _drawCapsule(
        canvas,
        x: padEmpty * step,
        cy: cy,
        barW: barW,
        maxH: maxH,
        hFactor: 0.44,
        baseColor: emptySlotCol,
        alpha: emptySlotCol.a * (1.0 - slideT),
      );
    }

    // 2) Outgoing oldest capsule gliding off slot 0 when all 24 slots were full
    if (sliding && slideT < 0.999 && prevTail.length == _slots) {
      final oldest = prevTail.first;
      final lostOrSlow = oldest == null || oldest >= slowAt;
      final col = lostOrSlow ? highCol : okGraphite;
      final baseA = lostOrSlow ? 0.95 : (dark ? 0.92 : 0.88);
      _drawCapsule(
        canvas,
        x: -step * slideT,
        cy: cy,
        barW: barW,
        maxH: maxH,
        hFactor: _heightFactorOf(oldest),
        baseColor: col,
        alpha: baseA * (1.0 - slideT * 1.2).clamp(0.0, 1.0),
      );
    }

    // 3) Historical capsules [padEmpty .. _slots - 2] physically gliding 1 slot left
    final shiftPx = (sliding ? (1.0 - slideT) : 0.0) * step;
    for (var i = padEmpty; i < _slots - 1; i++) {
      final sample = tail[i - padEmpty];
      final lostOrSlow = sample == null || sample >= slowAt;
      // Smoothly cool the previous newest capsule (now at _slots - 2) from fresh graphite to standard graphite
      final col = lostOrSlow
          ? highCol
          : (sliding && i == _slots - 2
                ? Color.lerp(okGraphiteFresh, okGraphite, slideT)!
                : okGraphite);
      final baseA = lostOrSlow ? 0.95 : (dark ? 0.92 : 0.88);
      _drawCapsule(
        canvas,
        x: i * step + shiftPx,
        cy: cy,
        barW: barW,
        maxH: maxH,
        hFactor: _heightFactorOf(sample),
        baseColor: col,
        alpha: baseA,
        glowAlpha: lostOrSlow ? (dark ? 0.36 : 0.24) : 0.0,
        glowSigma: 4.0,
      );
    }

    // 4) Newest 24th capsule gliding in from the right at the exact same conveyor step (constant 4dp gap!) + rising & pulsing in 1:1 sync with SoftPingDisplay!
    final newestSample = tail.last;
    final newestLostOrSlow = newestSample == null || newestSample >= slowAt;
    final newestCol = newestLostOrSlow ? highCol : okGraphiteFresh;
    final targetFactor = _heightFactorOf(newestSample);
    final growFactor = sliding
        ? targetFactor * (0.42 + 0.58 * slideT)
        : targetFactor;
    final entryAlpha = sliding ? (0.25 + 0.75 * slideT) : 1.0;
    final finalAlpha = (entryAlpha * (0.90 + 0.10 * flare)).clamp(0.0, 1.0);
    final glowA = newestLostOrSlow
        ? ((dark ? 0.44 : 0.30) + 0.18 * flare)
        : ((dark ? 0.18 : 0.12) + 0.22 * flare);

    _drawCapsule(
      canvas,
      x: (_slots - 1) * step + shiftPx,
      cy: cy,
      barW: barW,
      maxH: maxH,
      hFactor: growFactor,
      baseColor: newestCol,
      alpha: finalAlpha,
      glowAlpha: glowA * entryAlpha,
      glowSigma: newestLostOrSlow ? 5.0 : (3.0 + 2.0 * flare),
    );

    if (useEdgeFeather) {
      final stop = (math.min(7.0, size.width * 0.15) / size.width).clamp(
        0.001,
        0.49,
      );
      canvas.drawRect(
        layerBounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            Offset(layerBounds.left, 0),
            Offset(layerBounds.right, 0),
            const [
              Color(0x00FFFFFF),
              Color(0xFFFFFFFF),
              Color(0xFFFFFFFF),
              Color(0x00FFFFFF),
            ],
            [0.0, stop, 1.0 - stop, 1.0],
          ),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_PacketScalePainter old) =>
      old.slideT != slideT ||
      old.flare != flare ||
      old.sliding != sliding ||
      old.active != active ||
      old.dark != dark ||
      old.slowAt != slowAt ||
      old.highCol != highCol ||
      old.tail != tail;
}

/// Smooth curved ping sparkline with subtle pulsing live end-dot inside the oscilloscope window.
class SoftSparkline extends StatefulWidget {
  const SoftSparkline({
    super.key,
    required this.values,
    required this.accent,
    required this.active,
    required this.dotBorder,
    this.height = 38,
  });

  final List<int?> values;
  final Color accent;
  final bool active;
  final Color dotBorder;
  final double height;

  @override
  State<SoftSparkline> createState() => _SoftSparklineState();
}

class _SoftSparklineState extends State<SoftSparkline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    if (widget.active && !reduceMotionNow) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(SoftSparkline old) {
    super.didUpdateWidget(old);
    if (widget.active && !reduceMotionNow) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else if (_pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) => CustomPaint(
          painter: _SparkPainter(
            values: widget.values,
            accent: widget.accent,
            active: widget.active,
            dotBorder: widget.dotBorder,
            pulse: reduceMotionNow
                ? 0.0
                : Curves.easeInOut.transform(_pulse.value),
          ),
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter({
    required this.values,
    required this.accent,
    required this.active,
    required this.dotBorder,
    required this.pulse,
  });

  final List<int?> values;
  final Color accent;
  final bool active;
  final Color dotBorder;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final nums = values.whereType<int>().toList();
    if (!active || nums.length < 2) {
      final y = size.height * 0.72;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = accent.withValues(alpha: .28)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        Offset(size.width - 3, y),
        3.5,
        Paint()..color = accent.withValues(alpha: .42),
      );
      return;
    }

    final pts = nums.length > 22 ? nums.sublist(nums.length - 22) : nums;
    var mn = pts.reduce(math.min).toDouble();
    var mx = pts.reduce(math.max).toDouble();
    if (mx - mn < 20) {
      final mid = (mx + mn) / 2;
      mn = math.max(0, mid - 12);
      mx = mid + 12;
    } else {
      mn = math.max(0, mn - 6);
      mx += 8;
    }
    const padY = 5.0;
    final usableH = math.max(6.0, size.height - padY * 2);
    final usableW = math.max(6.0, size.width - 8);

    final coords = [
      for (final (i, v) in pts.indexed)
        Offset(
          i * usableW / (pts.length - 1),
          size.height - padY - ((v - mn) / (mx - mn)).clamp(0.0, 1.0) * usableH,
        ),
    ];

    final line = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (var i = 1; i < coords.length; i++) {
      final p0 = coords[i - 1];
      final p1 = coords[i];
      final cx = (p0.dx + p1.dx) / 2;
      line.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }

    final fill = Path.from(line)
      ..lineTo(coords.last.dx, size.height)
      ..lineTo(coords.first.dx, size.height)
      ..close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: .28),
            accent.withValues(alpha: .0),
          ],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      line,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final last = coords.last;
    if (pulse > 0.01) {
      canvas.drawCircle(
        last,
        5.5 + 4.5 * pulse,
        Paint()..color = accent.withValues(alpha: 0.28 * (1 - pulse)),
      );
    }
    canvas.drawCircle(last, 5.2, Paint()..color = dotBorder);
    canvas.drawCircle(last, 3.6, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.active != active ||
      old.accent != accent ||
      old.dotBorder != dotBorder ||
      old.values != values ||
      old.pulse != pulse;
}

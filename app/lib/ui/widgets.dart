import 'dart:async';
import 'dart:math' as math;

import 'package:avet/ui/backdrops.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/slow_clock.dart';
import 'package:avet/ui/soft_ui.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// Apple/macOS continuous-curvature squircle decoration (native GPU `RoundedSuperellipseBorder`).
ShapeDecoration squircleDeco({
  Color? color,
  Gradient? gradient,
  double radius = 22,
  BorderRadiusGeometry? borderRadius,
  BorderSide side = BorderSide.none,
  List<BoxShadow>? shadows,
}) => ShapeDecoration(
  color: color,
  gradient: gradient,
  shadows: shadows,
  shape: RoundedSuperellipseBorder(
    borderRadius: borderRadius ?? BorderRadius.circular(radius),
    side: side,
  ),
);

/// The Matrix look: dotted paper, plates with a thin line, monospaced capitals, one red.
abstract final class Palette {
  /// the accents the Themes setting offers: the reds down to the wine ones (garnet, burgundy, bordeaux, marsala) and five blues with the other hues in prettier shades between them,
  /// "no colour" last (six to a row of the grid)
  static const accents = [
    Color(0xFFE8231C),
    Color(0xFFFF3B3B),
    Color(0xFFC4153A),
    Color(0xFFA61B2B),
    Color(0xFF8E1B34),
    Color(0xFF7A2236),
    Color(0xFF964F4C),
    Color(0xFFFF8A3D),
    Color(0xFFFFAA8A),
    Color(0xFFE0B83C),
    Color(0xFFFFD93D),
    Color(0xFFB8E04A),
    Color(0xFF34C77B),
    Color(0xFF5FE3C0),
    Color(0xFF17BEBB),
    Color(0xFF8FD0FF),
    Color(0xFF3BB5FF),
    Color(0xFF6B93F0),
    Color(0xFF2F7BFF),
    Color(0xFF2253E8),
    Color(0xFF7B6CF6),
    Color(0xFFA66BFF),
    Color(0xFFB9A8FF),
    Color(0xFFF2F2EE),
    // the bright ones, the acid and the neon (added after the ink: the places of the older colours stay what they were)
    Color(0xFFCCFF00),
    Color(0xFF39FF14),
    Color(0xFFFFEA00),
    Color(0xFFFF6A00),
    Color(0xFFFF1F4B),
    Color(0xFFFF2BD6),
    Color(0xFF00E5FF),
    Color(0xFF2E5BFF),
    Color(0xFFB026FF),
    Color(0xFFFFB000),
    Color(0xFF00FFA3),
    Color(0xFFFF0A78),
    // black and white (the last place: the others keep theirs): white by day, dark by night, see [accentOn]
    Color(0xFFFFFFFF),
    // terminal green (the green of code on a dark screen)
    Color(0xFF18E05A),
    // ten more (the last places: the others keep theirs)
    Color(0xFFFFB7C5),
    Color(0xFFFF6F61),
    Color(0xFFC8702A),
    Color(0xFFD9B310),
    Color(0xFF8FA31E),
    Color(0xFF0FA968),
    Color(0xFF1F7A5A),
    Color(0xFF6C8EAD),
    Color(0xFF9B59B6),
    Color(0xFFE75480),
    // terracotta (default accent for the «Фарфор» look)
    Color(0xFFE25B3C),
  ];

  static const terracottaAccent = 48;

  /// the place of the black-and-white accent: by day the accent's blocks are white, by night dark; the plates that stand
  /// against the page (the tabs' pill, the topology's) keep their own colours
  static const monoAccent = 36;
  static const monoWhite = Color(0xFFFFFFFF);
  static const monoBlack = Color(0xFF000000);
  static bool get neutralMono => red == monoWhite || red == monoBlack;
  static Color get nightInk =>
      neutralMono ? monoWhite : const Color(0xFFF2F2EE);

  /// whether the black-and-white accent is the one in use (set where [red] is)
  static bool mono = false;

  /// the colour for a small mark that must be seen on the paper (an icon, a figure, a line): the accent, or the ink when the
  /// accent is the black-and-white one (white on a white page is nothing)
  static Color mark(bool dark) => mono ? ink(dark) : red;

  /// the place of the ink among the accents (white by night, black by day)
  static const inkAccent = 23;

  /// the places not offered any more: the garnet and the bordeaux (a red too many), the gold, the cornflower, the cobalt
  /// and the lavender
  static const hiddenAccents = {3, 5, 6, 9, 17, 19, 22, 23};

  /// the bright ones begin here (indices 24..35, plus 37 'Терминал')
  static const brightAccents = 24;
  static const _brightAccentsEnd = 36;
  static const _terminalAccent = 37;

  static bool _isNeonAccent(int i) =>
      (i >= brightAccents && i < _brightAccentsEnd) || i == _terminalAccent;

  /// Faithful daylight adaptation of a Night accent [c]:
  /// preserves the accent's exact hue and its own saturation character (so smoky 'Сталь' stays smoky gunmetal steel
  /// instead of turning into bright royal blue, and muted wines/olives keep their noble tone), while deepening
  /// lightness just enough to read crisply and richly on light porcelain/paper.
  static Color _faithfulDayColor(Color c, {bool softPorcelain = false}) {
    final hsl = HSLColor.fromColor(c);
    if (hsl.saturation < 0.04) return c;
    final hue = hsl.hue;

    // Gentle +15..20% relative saturation compensation for white-surface glare — never forcing high saturation on muted hues!
    final sat = (hsl.saturation * (softPorcelain ? 1.20 : 1.12))
        .clamp(0.0, 1.0)
        .toDouble();

    // Hue-aware target ceiling so light/pastel Night colors gain solid density on white without going muddy
    final maxL = (hue >= 24 && hue <= 78)
        ? 0.45 // warm oranges/ambers/yellows stay clean
        : (hue > 78 && hue <= 188)
        ? 0.38 // greens/teals/mints
        : 0.40; // steels/blues/violets/reds: e.g. 'Сталь' #6C8EAD (l=0.55, s=0.29) -> #42698B (l=0.40, s=0.35)

    final light = hsl.lightness > maxL ? maxL : hsl.lightness;
    return hsl.withSaturation(sat).withLightness(light).toColor();
  }

  /// An accent as it reads on the paper (by day a light one is darkened) or on the black; the last one is the ink itself.
  static Color accentOn(int index, bool dark) {
    final i = index.clamp(0, accents.length - 1);
    // (no accent: the ink itself, black by day and white by night; white blocks on a white page had no contour)
    if (i == monoAccent) return dark ? monoWhite : monoBlack;
    if (i == inkAccent) {
      return dark ? const Color(0xFFF2F2EE) : const Color(0xFF111111);
    }
    final c = accents[i];
    if (dark) return c;
    if (_isNeonAccent(i)) {
      final hsl = HSLColor.fromColor(c);
      return hsl.lightness > 0.48
          ? hsl.withLightness(0.43).toColor()
          : c;
    }
    return _faithfulDayColor(c);
  }

  /// The accent the settings ask for: [index] of the palette, or (-1) the style's own (red; blue in the flat looks).
  static Color accentFor(int index, int style, bool dark, {bool mobile = false}) {
    final i = index < 0
        ? (style == 4 ? monoAccent : (style >= 1 ? 18 : 0))
        : index;
    var c = accentOn(i, dark);
    if (!dark &&
        style == 4 &&
        i != inkAccent &&
        i != monoAccent &&
        !_isNeonAccent(i)) {
      c = _faithfulDayColor(
        accents[i.clamp(0, accents.length - 1)],
        softPorcelain: true,
      );
    }
    // (the softer shade is Atlas's; the ink and the black-and-white one stay as they are)
    if (softAccent && style == 3 && i != inkAccent && i != monoAccent) {
      c = soften(c);
    }
    if (!mobile || i == monoAccent || i == inkAccent) return c;
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withHue((hsl.hue - 8) % 360)
        .withSaturation(style == 4 && !dark ? (hsl.saturation * 1.15).clamp(0.0, 1.0) : 1)
        .withLightness((hsl.lightness + (dark ? .06 : .02)).clamp(0.0, dark ? .72 : .45))
        .toColor();
  }

  /// whether the accent is shown in its softer shade (the Themes setting; Atlas only)
  static bool softAccent = false;

  /// The softer shade of a colour: 85% of its saturation and 88% of its lightness (a little less glare, the colour still lively).
  static Color soften(Color c) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withSaturation(hsl.saturation * .85)
        .withLightness(hsl.lightness * .88)
        .toColor();
  }

  static const accentNames = [
    'Красный',
    'Алый',
    'Рубиновый',
    'Гранатовый',
    'Бургунди',
    'Бордо',
    'Марсала',
    'Апельсин',
    'Персик',
    'Золотой',
    'Жёлтый',
    'Лайм',
    'Зелёный',
    'Мятный',
    'Бирюзовый',
    'Ледяной',
    'Небесный',
    'Василёк',
    'Синий',
    'Кобальт',
    'Индиго',
    'Фиолет',
    'Лаванда',
    'Без цвета',
    'Кислота',
    'Неон',
    'Лимон',
    'Оранж',
    'Пламя',
    'Фуксия',
    'Электрик',
    'Ультра',
    'Пурпур',
    'Янтарь',
    'Ментол',
    'Малина',
    'Без акцента',
    'Терминал',
    'Сакура',
    'Коралл',
    'Медь',
    'Горчица',
    'Оливка',
    'Изумруд',
    'Хвоя',
    'Сталь',
    'Аметист',
    'Роза',
    'Терракота',
  ];

  /// the accent in use (the Themes setting changes it)
  static Color red = accents.first;

  /// The colour of a warning (a slow ping, a lost probe, an error): it stays red whatever the accent is.
  static const alert = Color(0xFFE8231C);

  /// What is written or drawn ON the accent (a lit switch, a chosen mode, the connect button): white on a dark or
  /// saturated accent, near-black on a light one ("no colour" by night is almost white, mint and peach are light).
  static Color get onAccent =>
      red.computeLuminance() > .5 ? const Color(0xFF151515) : Colors.white;

  /// how warm or cool the sheet is: 0 neutral, 1 warm, 2 cool
  static int tone = 0;

  /// the look: 0 Dot Matrix, 1 Mosaic (a flat near-black sheet)
  static int style = 0;

  /// Whether the VPN is running or starting: when it is not, the screen goes grey (see [GreyWhenOff]).
  static bool running = true;

  /// the volume of the blocks: 0 flat, 1 relief (a deep shadow, the accent's glow along the lower edge), 2 glass (translucent)
  static int depth = 0;

  /// Mosaic or Studio (the looks of tiles); Glass (0) and Atlas (3) are not
  static bool get bento => style == 1 || style == 2;

  /// the sheet behind the pages (the Background setting): 2 the look's own
  static int bg = 2;

  /// how heavy the text of the home screen and the tabs is (the Themes setting): 0 thinner, 1 as made, 2 heavier
  static int textWeight = 1;

  /// the faces the text of the home screen and the tabs can be in (the Themes setting): the family, whether its letters
  /// are all of one width, and how much larger it is drawn to look as large as the others
  static const textFonts = [
    ('JetBrains Mono', true, 1.0),
    ('IBM Plex Mono', true, 1.0),
    ('Roboto Mono', true, 1.0),
    ('Fira Code', true, 1.0),
    ('Source Code Pro', true, 1.02),
    ('Ubuntu Mono', true, 1.14),
    ('Manrope', false, 1.04),
    ('Golos Text', false, 1.04),
  ];

  /// the face chosen (a place in [textFonts])
  static int textFont = 7;

  /// How many pages of the settings are open: while there are any, all the text of the app (the pages, the sheets over
  /// them) is in one proportional face, the same on every page.
  static int settingsOpen = 0;

  /// The volume in force where [context] is: the pages of the settings are flat whatever the setting says.
  /// Whether the glass at [context] is the dense one: on every page but the home screen.
  static bool denseAt(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomeScope>() == null;

  static int depthAt(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FlatScope>() != null ? 0 : depth;

  /// A block with volume ([depth] 1 relief: a deeper shadow and the accent's glow along the lower edge; 2 glass:
  /// translucent, with bright edges). The plate and its foreground rim.
  static (Decoration, CustomPainter) volume(
    bool dark,
    double radius, {
    bool glow = false,
    bool dense = false,
    SheenKind? live,
  }) {
    final (deco, rim) = _volume(dark, radius, glow: glow, dense: dense);
    // the event rims (red, green, blue) are on every sheet: only the blocks that have them (the home screen's ping,
    // server and multi-servers) get the painter
    if (live == null) return (deco, rim);
    return (deco, Sheen(rim, radius, red, dark, kind: live));
  }

  static (Decoration, CustomPainter) _volume(
    bool dark,
    double radius, {
    bool glow = false,
    bool dense = false,
  }) {
    final r = BorderRadius.circular(radius);
    // the glow is the accent toned down: a bright, saturated one (red, raspberry) is dulled and dimmed so the light
    // along the edges is a hint, not a shout
    final hsl = HSLColor.fromColor(red);
    final tame = Curves.easeOut.transform(hsl.saturation.clamp(0.0, 1.0));
    final glowColour = hsl
        .withSaturation((hsl.saturation * (1 - .45 * tame)).clamp(0.0, 1.0))
        .withLightness((hsl.lightness * (1 - .12 * tame)).clamp(0.0, 1.0))
        .toColor();
    final glowAlpha = 1 - .4 * tame;
    if (depth == 3) {
      // the clear glass: next to no fill and no colour of its own: what shows through is what lies behind it; dark by night, light
      // by day. The block is told from the sheet by a soft shade just inside its top edge, a faint light along the bottom and a
      // thin rim.
      return (
        DropDecoration(radius: radius, dark: dark, dense: dense),
        DropRim(
          radius: radius,
          shadow: Colors.black.withValues(alpha: dark ? .38 : .09),
          glow: Colors.black.withValues(alpha: dark ? .22 : .05),
        ),
      );
    }
    if (depth == 2) {
      // glass: a translucent plate over the sheet's soft colour (no blur of what is behind: that costs a layer for every
      // block), a bright edge catching the light at the top and a dim one at the bottom, one soft shadow
      return (
        squircleDeco(
          borderRadius: r,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            // the glass: by night it is not white, a touch of the accent in a thin haze over a dark backing (a lighter one
            // on the home screen, a denser one on the other pages)
            colors: dark
                ? [
                    Color.alphaBlend(
                      Color.lerp(
                        Colors.white,
                        glowColour,
                        .4,
                      )!.withValues(alpha: .06),
                      const Color(0xFF15151A).withValues(alpha: .76),
                    ),
                    Color.alphaBlend(
                      Color.lerp(
                        Colors.white,
                        glowColour,
                        .4,
                      )!.withValues(alpha: .014),
                      const Color(0xFF15151A).withValues(alpha: .76),
                    ),
                  ]
                : [
                    Colors.white.withValues(alpha: .81),
                    Colors.white.withValues(alpha: .70),
                  ],
          ),
          side: BorderSide(
            color: (dark ? Colors.white : Colors.black).withValues(
              alpha: dark ? .04 : .05,
            ),
          ),
        ),
        GlassRim(
          radius: radius,
          top: Colors.white.withValues(alpha: dark ? .18 : .75),
          bottom: glowColour.withValues(alpha: .34 * glowAlpha),
          shadow: Colors.black.withValues(alpha: dark ? .34 : .09),
          glow: glowColour.withValues(alpha: (glow ? .34 : .20) * glowAlpha),
        ),
      );
    }
    return (
      squircleDeco(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF050505), Color(0xFF040404), Color(0xFF030303)]
              : const [Color(0xFFFFFFFF), Color(0xFFF3F4F6), Color(0xFFE4E7EA)],
        ),
        side: BorderSide(
          color: (dark ? Colors.white : Colors.black).withValues(
            alpha: dark ? .20 : .10,
          ),
        ),
      ),
      VolumeRim(
        radius,
        top: Colors.white.withValues(alpha: dark ? .33 : .9),
        bottom: glowColour.withValues(alpha: .5 * glowAlpha),
        shadows: [
          VolumeShadow(
            Colors.black.withValues(alpha: dark ? .70 : .13),
            blur: 18,
            spread: -6,
            dy: 8,
          ),
          VolumeShadow(
            glowColour.withValues(alpha: (glow ? .42 : .22) * glowAlpha),
            blur: 20,
            spread: -4,
            dy: 8,
          ),
        ],
      ),
    );
  }

  static Color paper(bool dark) => style == 4
      ? SoftTokens.bg(dark)
      : style == 3
      ? (dark ? const Color(0xFF0F1115) : const Color(0xFFF3F5FA))
      : style == 2
      ? (dark ? const Color(0xFF1D1D20) : const Color(0xFFEFEDE8))
      : style == 1
      ? (dark ? const Color(0xFF0E0E10) : const Color(0xFFF2F2F5))
      : switch (tone) {
          1 => dark ? const Color(0xFF171513) : const Color(0xFFE8E4DC),
          2 => dark ? const Color(0xFF131518) : const Color(0xFFDFE5EC),
          _ =>
            dark
                ? (depth == 1
                      ? const Color(0xFF0F0F11)
                      : const Color(0xFF151515))
                : const Color(0xFFE4E6E8),
        };

  /// Bento's blocks: white (graphite by night) with a tint of the accent in it; [strong] the small tiles lying in a
  /// block. The settings keep the plain plates.
  static Color tile(BuildContext context, {bool strong = false}) {
    final dark = isDark(context);
    if (style != 1 ||
        context.getInheritedWidgetOfExactType<FlatScope>() != null) {
      return dark ? const Color(0xFF2A2A2F) : Colors.white;
    }
    if (depth >= 2) {
      // (not light on light: a tile in a block of glass is a shade darker than it)
      return dark
          ? Colors.black.withValues(alpha: strong ? .26 : .16)
          : Colors.black.withValues(alpha: strong ? .08 : .05);
    }
    final base = dark
        ? (strong ? const Color(0xFF26262A) : const Color(0xFF1C1C1F))
        : (strong ? const Color(0xFFF4F5F6) : Colors.white);
    final a = dark ? (strong ? .06 : .03) : (strong ? .12 : .06);
    return Color.alphaBlend(red.withValues(alpha: a), base);
  }

  static Color plate(bool dark) => style == 4
      ? SoftTokens.slab(dark)
      : switch (tone) {
    1 => dark ? const Color(0xFF1D1A17) : const Color(0xFFFAF7F1),
    2 => dark ? const Color(0xFF181B20) : const Color(0xFFF3F7FB),
    _ => dark ? const Color(0xFF1B1B1B) : const Color(0xFFF7F9FA),
  };
  static Color ink(bool dark) => dark
      ? (style == 4 && !neutralMono ? SoftTokens.ink(true) : nightInk)
      : (neutralMono
            ? monoBlack
            : (style == 4 ? SoftTokens.ink(false) : const Color(0xFF111111)));
  static Color soft(bool dark) {
    if (neutralMono) {
      return depth >= 2
          ? (dark ? const Color(0xFFC6C6C6) : const Color(0xFF494949))
          : (dark ? const Color(0xFF9E9E9E) : const Color(0xFF686868));
    }
    if (style == 4) {
      return SoftTokens.muted(dark);
    }
    return depth >= 2
      // over glass the secondary text is clearer (grey on a translucent plate gets lost in what shows through)
      ? (dark ? const Color(0xFFC4C4BF) : const Color(0xFF4B4B46))
      : (dark ? const Color(0xFF9A9A95) : const Color(0xFF6B6B66));
  }
  static Color grid(bool dark) => ink(dark).withValues(alpha: .1);
}

bool isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// A weight of the home screen and the tabs as the Themes setting wants it: a step lighter, as made, or a step heavier.
FontWeight weighedText(FontWeight w) => switch (Palette.textWeight) {
  // thinner: the plain text in the regular face (400 where the face has it)
  0 => switch (w) {
    FontWeight.w500 || FontWeight.w600 => FontWeight.w400,
    FontWeight.w700 => FontWeight.w600,
    _ => w,
  },
  // as made (what was "thinner" before)
  1 => w == FontWeight.w600 ? FontWeight.w500 : w,
  // heavier (what was "as made" before)
  _ => w,
};

TextStyle mono(
  BuildContext context,
  double size, {
  Color? colour,
  FontWeight weight = FontWeight.w500,
  double spacing = 1,
}) {
  // the settings have one concept for all their text: Manrope (the titles of the pages stay in the brand's face)
  // (by the place of the text, not by a global: the page under a page of the settings keeps its own face while it slides away,
  // a text that changed its face in the middle of the slide was a flash)
  final page = context.getInheritedWidgetOfExactType<FlatScope>() != null;
  final proportional = Palette.bento || Palette.style == 4 || page;
  // (the face of the home screen and the tabs is the one chosen in Themes)
  final (face, even, grow) = Palette
      .textFonts[Palette.textFont.clamp(0, Palette.textFonts.length - 1)];
  // (the pages of the settings are in the chosen face too; Mosaic, Studio and Фарфор keep Manrope)
  final family = Palette.style == 4
      ? 'Manrope'
      : (page ? face : (proportional ? 'Manrope' : face));
  // (a computer's screen is read from farther off than a phone: the small lines are made larger there)
  if (defaultTargetPlatform == TargetPlatform.windows && size < 14) size += 1.5;
  return TextStyle(
    fontFamily: family,
    fontSize: Palette.style == 4
        ? size * 1.04
        : (page
              ? size * (even ? grow : 1.04)
              : (proportional ? size * 1.04 : size * grow)),
    fontWeight: page
        // the pages of the settings: a step heavier all through (Manrope goes up to 800)
        ? switch (weight) {
            FontWeight.w500 => FontWeight.w700,
            FontWeight.w600 => FontWeight.w700,
            FontWeight.w700 => FontWeight.w800,
            _ => weight,
          }
        : weighedText(
            (proportional || Palette.depth >= 2) && weight == FontWeight.w500
                ? FontWeight.w600
                : weight,
          ),
    letterSpacing: (proportional && !(page && even)) || !even
        ? spacing * .25
        : spacing,
    color: colour ?? Palette.ink(isDark(context)),
    height: 1.25,
  );
}

/// The page's dotted paper.
/// Whether the sheet has its pattern of dots (the Themes setting).
bool dotsNow = true;

class DotBackdrop extends StatelessWidget {
  const DotBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    if (Palette.style == 4) {
      Sheen.run(false);
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Palette.paper(dark)),
          child,
        ],
      );
    }
    // 2 is the theme's own sheet (below); the others are the Background setting's (ui/backdrops.dart)
    // (6, the sheen: the theme's own sheet stands still, the blocks shimmer, see [Sheen])
    Sheen.run(Palette.running && !reduceMotionNow);
    if (Palette.bg != 2) {
      return Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: GreyWhenOff(
              off: !Palette.running,
              child: Backdrops.build(
                Palette.bg,
                Palette.paper(dark),
                Palette.red,
                dark,
              ),
            ),
          ),
          child,
        ],
      );
    }
    // the standard sheet: the plain paper, as under Fallen's meteors (no dots, no lines)
    return Stack(
      fit: StackFit.expand,
      children: [
        GreyWhenOff(
          off: !Palette.running,
          child: ColoredBox(color: Palette.paper(dark)),
        ),
        child,
      ],
    );
  }
}

/// Draws its child in colour, or, when [off] (the VPN is not running), nearly grey, fading between the two: the screen looks
/// switched off, apart from what is left out of it (the power switch).
class GreyWhenOff extends StatelessWidget {
  const GreyWhenOff({
    super.key,
    required this.off,
    required this.child,
    this.fade = 0,
  });

  final bool off;
  final Widget child;

  /// how much of the child's strength is lost when it is off (0: none, .5: half): it is washed out into what is behind it
  final double fade;

  static ColorFilter _grey(double s) => ColorFilter.matrix([
    .2126 + .7874 * s, .7152 - .7152 * s, .0722 - .0722 * s, 0, 0, //
    .2126 - .2126 * s, .7152 + .2848 * s, .0722 - .0722 * s, 0, 0, //
    .2126 - .2126 * s, .7152 - .7152 * s, .0722 + .9278 * s, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: off ? .08 : 1.0),
    duration: reduceMotionNow
        ? Duration.zero
        : const Duration(milliseconds: 420),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (context, colour, child) {
      if (colour >= .999) return child!;
      final grey = ColorFiltered(colorFilter: _grey(colour), child: child);
      if (fade <= 0) return grey;
      final gone = ((1 - colour) / .92).clamp(0.0, 1.0);
      return Opacity(opacity: 1 - fade * gone, child: grey);
    },
  );
}

/// Marks the home screen: its glass is the most transparent (the sheet shows through); the other pages have denser glass,
/// for they carry lists and charts that must read.
class HomeScope extends InheritedWidget {
  const HomeScope({super.key, required super.child});

  @override
  bool updateShouldNotify(HomeScope old) => false;
}

/// Marks the part of the app (the pages of the settings) where blocks are not given volume.
class FlatScope extends InheritedWidget {
  const FlatScope({super.key, required super.child});

  @override
  bool updateShouldNotify(FlatScope old) => false;
}

/// A block of the page: a plate with a thin line.
class Paper extends StatelessWidget {
  const Paper({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 11, 16, 11),
    this.radius = 6,
    this.highlight = false,
    this.fill,
    this.onTap,
    this.glow = false,
    this.strong = false,
  });

  /// a small tile lying in a block (Bento tints it stronger)
  final bool strong;

  /// the accent's glow under a block of glass volume (the main block)
  final bool glow;

  /// a plate of its own colour (a notice: the ink on the paper, inverted)
  final Color? fill;
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final bool highlight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    // with volume on: the block is raised (a notice keeps its own plate, a chosen one its frame)
    // Фарфор: identical SoftRaised card across every page of the app
    if (Palette.style == 4 && fill == null) {
      final r = math.max(radius, 24.0);
      return SoftRaised(
        radius: r,
        padding: padding,
        color: highlight
            ? Color.alphaBlend(
                Palette.red.withValues(alpha: .08),
                Palette.plate(dark),
              )
            : Palette.plate(dark),
        borderColor: highlight ? Palette.red : null,
        borderWidth: 1.5,
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, c) =>
              c.hasTightHeight ? Center(child: child) : child,
        ),
      );
    }
    // Atlas: the blocks as its own cards (white by day, a graphite by night), round, a soft shadow, no edge
    if (Palette.style == 3 && fill == null) {
      final card = Container(
        padding: padding,
        decoration: squircleDeco(
          color: highlight
              ? Color.alphaBlend(
                  Palette.red.withValues(alpha: .08),
                  dark ? const Color(0xFF1B1E24) : Colors.white,
                )
              : (dark ? const Color(0xFF1B1E24) : Colors.white),
          radius: math.max(radius, 22.0),
          side: highlight
              ? BorderSide(color: Palette.red, width: 1.5)
              : BorderSide.none,
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .25 : .05),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, c) =>
              c.hasTightHeight ? Center(child: child) : child,
        ),
      );
      return onTap == null
          ? card
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: card,
            );
    }
    final volume = Palette.depthAt(context) > 0 && fill == null && !highlight
        ? Palette.volume(
            dark,
            Palette.bento ? math.max(radius, 22.0) : math.max(radius, 18.0),
            glow: glow,
            dense: Palette.denseAt(context),
            live: SheenLive.of(context),
          )
        : null;
    final box = Container(
      padding: padding,
      decoration:
          volume?.$1 ??
          squircleDeco(
            color:
                fill ??
                (highlight
                    ? Color.alphaBlend(
                        Palette.red.withValues(alpha: .1),
                        Palette.plate(dark),
                      )
                    : (Palette.style == 2
                          ? (dark
                                ? const Color(0xFF1E1E22).withValues(alpha: .86)
                                : Colors.white.withValues(alpha: .9))
                          : Palette.style == 1
                          ? Palette.tile(context, strong: strong)
                          : Palette.plate(dark))),
            radius: Palette.bento ? math.max(radius, 22.0) : radius,
            // the same width of edge as the other plates, so a notice is exactly the size of the block it replaces
            side: fill != null
                ? BorderSide(color: fill!, width: 1)
                : Palette.style == 1 && !highlight
                ? BorderSide.none
                : Palette.style == 2 && !highlight
                ? BorderSide(color: Palette.ink(dark).withValues(alpha: .1))
                : BorderSide(
                    color: highlight
                        ? Palette.red
                        : Palette.ink(dark).withValues(alpha: .28),
                    width: highlight ? 2 : 1,
                  ),
          ),
      // given a height to fill (a block that grows on a tall screen): its content stays in the middle
      child: LayoutBuilder(
        builder: (context, c) =>
            c.hasTightHeight ? Center(child: child) : child,
      ),
    );
    final shown = volume == null ? box : withRim(volume.$2, box);
    return onTap == null
        ? shown
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: shown,
          );
  }
}

/// "12,4 МБ/с", "640 КБ", the size of bytes in Russian units.
String bytesText(num bytes, {bool perSecond = false}) {
  const units = ['Б', 'КБ', 'МБ', 'ГБ', 'ТБ'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  final text = i == 0 || v >= 100
      ? v.toStringAsFixed(0)
      : v.toStringAsFixed(1).replaceFirst('.', ',');
  return '$text ${units[i]}${perSecond ? '/с' : ''}';
}

/// Builds its child anew at every turn of the second (on the second itself): the time online went by the polls before,
/// two or three seconds apart and not even, and the clock limped and jumped.
class SecondTick extends StatefulWidget {
  const SecondTick({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  State<SecondTick> createState() => _SecondTickState();
}

class _SecondTickState extends State<SecondTick> {
  Timer? _timer;

  void _next() {
    final now = DateTime.now();
    _timer = Timer(Duration(milliseconds: 1000 - now.millisecond + 5), () {
      if (!mounted) return;
      setState(() {});
      _next();
    });
  }

  @override
  void initState() {
    super.initState();
    _next();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

String clockText(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return d.inHours > 0
      ? '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}'
      : '${two(d.inMinutes)}:${two(d.inSeconds % 60)}';
}

/// The animation of the sheets and the dialogs: quick magnetic settle respecting [reduceMotionNow].
AnimationStyle get sheetMotion => reduceMotionNow
    ? const AnimationStyle(
        duration: Duration.zero,
        reverseDuration: Duration.zero,
      )
    : const AnimationStyle(
        duration: Duration(milliseconds: 340),
        reverseDuration: Duration(milliseconds: 260),
        curve: Cubic(0.22, 1.0, 0.36, 1.0),
        reverseCurve: Cubic(0.4, 0, 1, 1),
      );

/// A sheet from the bottom, with the app's one motion.
Future<T?> showSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useRootNavigator = false,
  Color? backgroundColor,
  Color? barrierColor,
}) => showModalBottomSheet<T>(
  context: context,
  // a sheet opened from a page of the settings has their one face of text too
  builder: Palette.settingsOpen > 0
      ? (c) => FlatScope(child: builder(c))
      : builder,
  isScrollControlled: isScrollControlled,
  useRootNavigator: useRootNavigator,
  backgroundColor: backgroundColor,
  barrierColor: barrierColor,
  shape: const RoundedSuperellipseBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  sheetAnimationStyle: sheetMotion,
);

/// A page opened over the whole screen (settings, the servers). It comes in depth, as the tabs change: what was under it
/// fades away and shrinks a little, then the page comes up in its place; going back is the same the other way. The panel
/// stays where it is, under the pages. Every page has the same time and curve.
Future<void> openPage(
  BuildContext context,
  Widget page, {
  bool fromTop = false,
}) {
  Palette.settingsOpen++;
  Sheen._syncHome();
  if (fromTop) pageFromTop = true;
  return Navigator.of(context, rootNavigator: true)
      .push(
        PageRouteBuilder<void>(
          opaque: true,
          // (a little longer than the tabs' change: a page is built anew and needs the time to come up whole)
          transitionDuration: reduceMotionNow
              ? const Duration(milliseconds: 160)
              : const Duration(milliseconds: 450),
          reverseTransitionDuration: reduceMotionNow
              ? const Duration(milliseconds: 140)
              : const Duration(milliseconds: 360),
          // the page comes in depth, as the tabs change: its sheet first covers what was under it (the old page fades out
          // into it), then its content comes up from a little smaller; a page opened over this one sends it back the same
          // way. Going back runs it the other way.
          pageBuilder: (context, animation, secondaryAnimation) => FlatScope(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: DotBackdrop(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.viewPaddingOf(context).bottom,
                  ),
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      animation,
                      secondaryAnimation,
                    ]),
                    builder: (context, page) {
                      final v = Curves.easeInOut.transform(animation.value);
                      final s = Curves.easeInOut.transform(
                        secondaryAnimation.value,
                      );
                      final shown = (2 * v - 1).clamp(0.0, 1.0);
                      final scale = (1 - .06 * (1 - shown)) * (1 - .06 * s);
                      // (always the same wrapping: a page let out of it at the end of the motion was built anew,
                      // and it jumped)
                      // (while it moves the page is a picture of itself)
                      return Opacity(
                        opacity: shown,
                        child: Transform.scale(
                          scale: scale,
                          child: Frozen(
                            frozen: (v > 0 && v < 1) || (s > 0 && s < 1),
                            child: page!,
                          ),
                        ),
                      );
                    },
                    child: RepaintBoundary(child: page),
                  ),
                ),
              ),
            ),
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            // (the sheets behind stand still while a page changes)
            if (animation.isAnimating || secondaryAnimation.isAnimating) {
              SlowClock.hold();
            }
            return FadeTransition(
              opacity: animation.drive(
                CurveTween(
                  curve: const Interval(0, .5, curve: Curves.easeInOut),
                ),
              ),
              // (the route is not pictured as a whole: its page fades inside it, and a picture of the route taken at the
              // start kept the page unseen until the end)
              child: child,
            );
          },
        ),
      )
      .whenComplete(() {
        Palette.settingsOpen--;
        Sheen._syncHome();
        if (fromTop) pageFromTop = false;
      });
}

/// The title of a page: its name in the page's own case, at the top of the sheet.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 3),
        child: Palette.style == 4
            ? Text(
                text,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontWeight: FontWeight.w800,
                  fontSize: 24,
                  letterSpacing: -.6,
                  color: Palette.ink(isDark(context)),
                ),
              )
            : Palette.bento
            ? Text(
                text,
                style: TextStyle(
                  fontFamily: 'Unbounded',
                  fontWeight: FontWeight.w800,
                  fontSize: 24,
                  letterSpacing: -.8,
                  color: Palette.ink(isDark(context)),
                ),
              )
            : Text(text, style: mono(context, 19, weight: FontWeight.w700)),
      ),
    ),
  );
}

/// Two choices in one frame, the chosen half filled.
/// A list in its frame. (Its last pixels used to fade out into the page through a mask over the whole list: drawing the
/// list into a layer of its own at every frame of a scroll cost 7 ms a frame, and scrolling a long list stuttered.
/// The fade is gone; the wrapping stays, so the places that use it need not change.)
class EdgeFade extends StatelessWidget {
  const EdgeFade({super.key, required this.child, this.height = 28});

  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) => child;
}

/// Directional vertical odometer ticker (inspired by Habitastic): slides up on increase, down on decrease,
/// zero active tickers at rest, instant swap under [reduceMotionNow].
class RollTicker extends StatefulWidget {
  const RollTicker({
    super.key,
    required this.text,
    required this.style,
    this.numericValue,
    this.alignment = Alignment.centerLeft,
  });

  final String text;
  final TextStyle style;
  final double? numericValue;
  final Alignment alignment;

  @override
  State<RollTicker> createState() => _RollTickerState();
}

class _RollTickerState extends State<RollTicker> {
  int _dir = 1;

  @override
  void didUpdateWidget(covariant RollTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.numericValue;
    final prev = oldWidget.numericValue;
    if (next != null && prev != null && next != prev) {
      _dir = next > prev ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = ValueKey<String>(widget.text);
    final textWidget = Text(
      widget.text,
      key: key,
      maxLines: 1,
      style: widget.style,
    );
    return ClipRect(
      child: AnimatedSwitcher(
        duration: reduceMotionNow
            ? Duration.zero
            : const Duration(milliseconds: 170),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeOutCubic,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: widget.alignment,
          children: [...previousChildren, ?currentChild],
        ),
        transitionBuilder: (child, animation) {
          if (reduceMotionNow) return child;
          final isIncoming = child.key == key;
          final offsetTween = isIncoming
              ? Tween<Offset>(
                  begin: Offset(0, _dir * 0.34),
                  end: Offset.zero,
                )
              : Tween<Offset>(
                  begin: Offset(0, -_dir * 0.30),
                  end: Offset.zero,
                );
          return SlideTransition(
            position: offsetTween.animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: textWidget,
      ),
    );
  }
}

class SegmentedChoice extends StatefulWidget {
  const SegmentedChoice({
    super.key,
    this.height = 40,
    this.compact = false,
    required this.labels,
    required this.icons,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final List<IconData> icons;
  final int selected;
  final ValueChanged<int> onChanged;
  final double height;

  /// no icon beside the name, a smaller type (a narrow control)
  final bool compact;

  @override
  State<SegmentedChoice> createState() => _SegmentedChoiceState();
}

class _SegmentedChoiceState extends State<SegmentedChoice>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pos;
  bool _dragging = false;
  int _lastTickIdx = -1;
  double _target = 0;

  int get _count => widget.labels.length;

  double _clampedIdx(int idx) =>
      _count <= 0 ? 0.0 : idx.clamp(0, _count - 1).toDouble();

  @override
  void initState() {
    super.initState();
    final initial = _clampedIdx(widget.selected);
    _target = initial;
    _pos = AnimationController.unbounded(vsync: this, value: initial);
    _lastTickIdx = initial.round();
  }

  @override
  void didUpdateWidget(covariant SegmentedChoice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragging) return;
    final target = _clampedIdx(widget.selected);
    if ((target - _target).abs() > 1e-3 ||
        (!_pos.isAnimating && (_pos.value - target).abs() > 1e-3)) {
      _lastTickIdx = target.round();
      _animateTo(target, velocity: 0.0);
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  void _animateTo(double target, {double velocity = 0.0}) {
    _target = target;
    if (reduceMotionNow || _count < 2) {
      _pos.stop();
      _pos.value = target;
      return;
    }
    final sim = SpringSimulation(
      fluidSpring(damping: 0.92, response: 0.28),
      _pos.value,
      target,
      velocity,
      tolerance: const Tolerance(distance: 1e-3, velocity: 1e-3),
    );
    _pos.animateWith(sim);
  }

  void _tickIfChanged(int idx) {
    if (idx != _lastTickIdx) {
      _lastTickIdx = idx;
      if (hapticsNow && !reduceMotionNow) {
        unawaited(HapticFeedback.selectionClick());
      }
    }
  }

  void _onDragStart(DragStartDetails d, double trackWidth) {
    if (_count < 2 || trackWidth <= 1) return;
    _dragging = true;
    _pos.stop();
    final slotW = trackWidth / _count;
    final next = ((d.localPosition.dx - slotW / 2) / math.max(1.0, trackWidth - slotW))
        .clamp(0.0, 1.0) *
        (_count - 1);
    _pos.value = next;
    _tickIfChanged(next.round().clamp(0, _count - 1));
  }

  void _onDragUpdate(DragUpdateDetails d, double trackWidth) {
    if (!_dragging || _count < 2 || trackWidth <= 1) return;
    final slotW = trackWidth / _count;
    final next = ((d.localPosition.dx - slotW / 2) / math.max(1.0, trackWidth - slotW))
        .clamp(0.0, 1.0) *
        (_count - 1);
    _pos.value = next;
    _tickIfChanged(next.round().clamp(0, _count - 1));
  }

  void _onDragEnd(DragEndDetails d, double trackWidth) {
    if (!_dragging) return;
    _dragging = false;
    final maxIdx = math.max(0, _count - 1);
    final slotW = trackWidth / math.max(1, _count);
    final travel = math.max(1.0, trackWidth - slotW);
    final vPx = d.velocity.pixelsPerSecond.dx;
    final vIdx = (vPx / travel) * maxIdx;
    final projected = (_pos.value + vIdx * 0.08).clamp(0.0, maxIdx.toDouble());
    final target = projected.round().clamp(0, maxIdx);
    _animateTo(target.toDouble(), velocity: vIdx.clamp(-12.0, 12.0));
    if (target != widget.selected) {
      widget.onChanged(target);
    }
  }

  void _onDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _animateTo(_clampedIdx(widget.selected), velocity: 0.0);
  }

  void _onTap(int i) {
    if (i == widget.selected) {
      _animateTo(i.toDouble(), velocity: 0.0);
      return;
    }
    if (hapticsNow && !reduceMotionNow) {
      unawaited(HapticFeedback.selectionClick());
    }
    _lastTickIdx = i;
    _animateTo(i.toDouble(), velocity: 0.0);
    widget.onChanged(i);
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final count = _count;
    const inset = 3.0;
    final total = math.max(widget.height, 48.0);
    final compact = widget.compact;

    return LayoutBuilder(
      builder: (context, box) {
        final trackWidth = math.max(1.0, box.maxWidth - 8.0);
        if (Palette.style == 4) {
          final trackH = math.max(widget.height, 44.0);
          final muted = SoftTokens.muted(dark);
          final activeAccent = SoftTokens.m3
              ? SoftTokens.accentTint(dark, Palette.mark(dark))
              : Palette.mark(dark);
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (d) => _onDragStart(d, trackWidth),
            onHorizontalDragUpdate: (d) => _onDragUpdate(d, trackWidth),
            onHorizontalDragEnd: (d) => _onDragEnd(d, trackWidth),
            onHorizontalDragCancel: _onDragCancel,
            child: SizedBox(
              height: math.max(total, trackH),
              child: AnimatedBuilder(
                animation: _pos,
                builder: (context, _) {
                  final pos = _pos.value.clamp(
                    0.0,
                    math.max(0, count - 1).toDouble(),
                  );
                  final alignX = count < 2 ? 0.0 : -1.0 + 2.0 * pos / (count - 1);
                  return Stack(
                    children: [
                      Center(
                        child: SoftRecessed(
                          height: trackH,
                          radius: trackH / 2,
                          color: SoftTokens.well(dark),
                          padding: const EdgeInsets.all(4),
                          child: Align(
                            alignment: Alignment(alignX, 0),
                            child: FractionallySizedBox(
                              widthFactor: 1 / math.max(1, count),
                              heightFactor: 1,
                              child: SoftPill(
                                radius: (trackH - 8) / 2,
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            children: [
                              for (var i = 0; i < count; i++)
                                Expanded(
                                  child: SoftPress(
                                    pressedScale: 0.96,
                                    haptic: false,
                                    onTap: () => _onTap(i),
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        child: Builder(
                                          builder: (context) {
                                            final t = (1.0 - (pos - i).abs())
                                                .clamp(0.0, 1.0);
                                            final iconCol = Color.lerp(
                                              muted,
                                              activeAccent,
                                              t,
                                            )!;
                                            final textCol = Color.lerp(
                                              muted,
                                              ink,
                                              t,
                                            )!;
                                            return Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (!compact) ...[
                                                  Icon(
                                                    widget.icons[i],
                                                    size: 18,
                                                    color: iconCol,
                                                  ),
                                                  const SizedBox(width: 7),
                                                ],
                                                Flexible(
                                                  child: Text(
                                                    widget.labels[i],
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontFamily: 'Manrope',
                                                      fontSize: compact
                                                          ? 12.5
                                                          : 13.5,
                                                      fontWeight: t >= 0.5
                                                          ? FontWeight.w700
                                                          : FontWeight.w600,
                                                      letterSpacing: -0.15,
                                                      color: textCol,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        }

        // Non-Sand styles: sliding accent pill with direct scrub & spring settle
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (d) => _onDragStart(d, trackWidth),
          onHorizontalDragUpdate: (d) => _onDragUpdate(d, trackWidth),
          onHorizontalDragEnd: (d) => _onDragEnd(d, trackWidth),
          onHorizontalDragCancel: _onDragCancel,
          child: SizedBox(
            height: total,
            child: AnimatedBuilder(
              animation: _pos,
              builder: (context, _) {
                final pos = _pos.value.clamp(
                  0.0,
                  math.max(0, count - 1).toDouble(),
                );
                final alignX = count < 2 ? 0.0 : -1.0 + 2.0 * pos / (count - 1);
                return Stack(
                  children: [
                    Center(
                      child: Container(
                        height: widget.height,
                        padding: const EdgeInsets.all(inset),
                        decoration: BoxDecoration(
                          color: ink.withValues(alpha: dark ? .07 : .06),
                          borderRadius: BorderRadius.circular(widget.height / 2),
                          border: Border.all(
                            color: ink.withValues(alpha: dark ? .10 : .09),
                          ),
                        ),
                        child: Align(
                          alignment: Alignment(alignX, 0),
                          child: FractionallySizedBox(
                            widthFactor: 1 / math.max(1, count),
                            heightFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Palette.red,
                                borderRadius: BorderRadius.circular(
                                  widget.height / 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Palette.red.withValues(
                                      alpha: dark ? .38 : .30,
                                    ),
                                    blurRadius: 12,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: inset),
                        child: Row(
                          children: [
                            for (var i = 0; i < count; i++)
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _onTap(i),
                                  child: Center(
                                    child: Builder(
                                      builder: (context) {
                                        final t = (1.0 - (pos - i).abs()).clamp(
                                          0.0,
                                          1.0,
                                        );
                                        final col = Color.lerp(
                                          ink,
                                          Palette.onAccent,
                                          t,
                                        )!;
                                        return Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (!compact) ...[
                                              Icon(
                                                widget.icons[i],
                                                size: 20,
                                                color: col,
                                              ),
                                              const SizedBox(width: 8),
                                            ],
                                            Flexible(
                                              child: Text(
                                                widget.labels[i],
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: mono(
                                                  context,
                                                  compact ? 12 : 13,
                                                  weight: FontWeight.w700,
                                                  colour: col,
                                                ),
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// A row of a page: simply there (it used to rise one after another; that costs a layer for every row and made the
/// pages heavy to open and to scroll).
class Rise extends StatelessWidget {
  const Rise({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// A soft shadow under a block: how dark, how blurred, how much smaller or larger than the block, how far down.
class VolumeShadow {
  const VolumeShadow(
    this.colour, {
    required this.blur,
    required this.spread,
    required this.dy,
  });

  final Color colour;
  final double blur;
  final double spread;
  final double dy;
}

/// The shadows and the rim of a block with volume. The shadows are drawn here, as a few rounded shapes of growing size
/// laid one over another (not as a blur: the blur of a box shadow came out with hard, straight edges on the phone), and
/// only outside the block, so that nothing is painted over it. Painted over the block (a foreground painter), and it
/// reaches out past the block's own size.
/// The rim and the shadows of a block of glass; the shadows follow the block's size (a big block is thicker than a small chip:
/// a deeper, wider shadow), which the painter learns when it is drawn.
class GlassRim extends CustomPainter {
  const GlassRim({
    required this.radius,
    required this.top,
    required this.bottom,
    required this.shadow,
    required this.glow,
  });

  final double radius;
  final Color top;
  final Color bottom;
  final Color shadow;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    // 1 at a block of 220 points high, less for a chip, more for a tall block
    final k = (size.height / 220).clamp(.55, 1.3);
    VolumeRim(
      radius,
      top: top,
      bottom: bottom,
      shadows: [
        VolumeShadow(shadow, blur: 22 * k, spread: -8 * k, dy: 10 * k),
        VolumeShadow(glow, blur: 22 * k, spread: -5 * k, dy: 9 * k),
      ],
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(GlassRim old) =>
      old.radius != radius ||
      old.top != top ||
      old.bottom != bottom ||
      old.shadow != shadow ||
      old.glow != glow;
}

/// The clear glass (the volume Жидкое): drawn below the content of the block. Next to no fill, so the sheet shows through; a soft
/// shade just inside the top edge (the dark of a convex surface), a faint light just inside the bottom edge, a thin rim. Dark by
/// night, light by day. All of it gradients: no blur of what is behind.
class DropDecoration extends Decoration {
  const DropDecoration({
    required this.radius,
    required this.dark,
    required this.dense,
  });

  final double radius;
  final bool dark;
  final bool dense;

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) => Path()
    ..addRSuperellipse(
      RSuperellipse.fromRectAndRadius(rect, Radius.circular(radius)),
    );

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _DropPainter(this);

  @override
  bool operator ==(Object other) =>
      other is DropDecoration &&
      other.radius == radius &&
      other.dark == dark &&
      other.dense == dense;

  @override
  int get hashCode => Object.hash(radius, dark, dense);
}

class _DropPainter extends BoxPainter {
  _DropPainter(this.d);

  final DropDecoration d;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final dark = d.dark;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    final rect = Offset.zero & size;
    final rr = RSuperellipse.fromRectAndRadius(
      rect,
      Radius.circular(d.radius),
    );
    canvas.clipRSuperellipse(rr);
    // the body: next to no fill (the sheet shows through); the pages that are not the home screen have a little more, for the text
    canvas.drawRSuperellipse(
      rr,
      Paint()
        ..color = dark
            ? Colors.black.withValues(alpha: .63)
            : Colors.white.withValues(alpha: .72),
    );
    // inside, along the top edge: the shade of a convex surface
    final top = (size.height * .14).clamp(10.0, 22.0);
    final shade = Rect.fromLTWH(0, 0, size.width, top);
    canvas.drawRect(
      shade,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: dark ? .30 : .07),
            Colors.black.withValues(alpha: 0),
          ],
        ).createShader(shade),
    );
    // inside, along the bottom edge: a faint light, the glass gathering what is behind it
    final bottom = (size.height * .16).clamp(12.0, 26.0);
    final gathered = Rect.fromLTWH(0, size.height - bottom, size.width, bottom);
    final light = dark ? const Color(0xFFC8C8D0) : Colors.white;
    canvas.drawRect(
      gathered,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            light.withValues(alpha: dark ? .045 : .45),
            light.withValues(alpha: 0),
          ],
        ).createShader(gathered),
    );
    canvas.restore();
    // the rim
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        (offset & size).deflate(.5),
        Radius.circular(d.radius),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = dark
            ? const Color(0xFFC8C8D0).withValues(alpha: .09)
            : Colors.black.withValues(alpha: .10),
    );
  }
}

/// What is drawn over the clear glass: only its shadows, outside the block.
class DropRim extends CustomPainter {
  const DropRim({
    required this.radius,
    required this.shadow,
    required this.glow,
  });

  final double radius;
  final Color shadow;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    final k = (size.height / 220).clamp(.55, 1.3);
    VolumeRim(
      radius,
      top: Colors.transparent,
      shadows: [
        VolumeShadow(shadow, blur: 22 * k, spread: -8 * k, dy: 10 * k),
        VolumeShadow(glow, blur: 22 * k, spread: -5 * k, dy: 9 * k),
      ],
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(DropRim old) =>
      old.radius != radius || old.shadow != shadow || old.glow != glow;
}

class VolumeRim extends CustomPainter {
  const VolumeRim(
    this.radius, {
    required this.top,
    this.bottom,
    this.shadows = const [],
  });

  final double radius;
  final Color top;
  final Color? bottom;
  final List<VolumeShadow> shadows;

  static const _layers = 12;

  void _shadow(Canvas canvas, Rect rect, VolumeShadow shadow) {
    final sigma = shadow.blur / 2;
    final base = rect.shift(Offset(0, shadow.dy)).inflate(shadow.spread);
    // each layer's share of the colour: bell-shaped over the ramp, so that the shadow fades in and out smoothly
    final weights = [
      for (var i = 0; i < _layers; i++)
        () {
          final t = (i + .5) / _layers;
          return 6 * t * (1 - t);
        }(),
    ];
    final total = weights.fold<double>(0, (a, b) => a + b);
    for (var i = 0; i < _layers; i++) {
      final grow = -1.5 * sigma + 3 * sigma * i / (_layers - 1);
      final alpha = (shadow.colour.a * 1.1 * weights[i] / total).clamp(
        0.0,
        1.0,
      );
      // the corners keep the block's own rounding (larger as the layer grows), so the shadow has the block's shape
      final r = radius + math.max(grow + shadow.spread, 0.0);
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(base.inflate(grow), Radius.circular(r)),
        Paint()..color = shadow.colour.withValues(alpha: alpha),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (shadows.isNotEmpty) {
      var reach = 0.0;
      for (final sh in shadows) {
        reach = math.max(reach, sh.blur * 1.5 + sh.dy.abs() + sh.spread.abs());
      }
      // only outside the block
      final outside = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect.inflate(reach + 4))
        ..addRSuperellipse(
          RSuperellipse.fromRectAndRadius(rect, Radius.circular(radius)),
        );
      canvas.save();
      canvas.clipPath(outside);
      for (final sh in shadows) {
        _shadow(canvas, rect, sh);
      }
      canvas.restore();
    }
    final rr = RSuperellipse.fromRectAndRadius(
      rect.deflate(.7),
      Radius.circular(radius),
    );
    canvas.drawRSuperellipse(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            top,
            top.withValues(alpha: 0),
            top.withValues(alpha: 0),
            bottom ?? top.withValues(alpha: 0),
          ],
          stops: const [0, .22, .72, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(VolumeRim old) =>
      old.radius != radius ||
      old.top != top ||
      old.bottom != bottom ||
      old.shadows.length != shadows.length ||
      (shadows.isNotEmpty &&
          (old.shadows.first.colour != shadows.first.colour));
}

/// The sheen of the "Перелив" background: a soft band of the accent goes slowly across every block (each a little later
/// than the one before, by its size), over its rim. One slow clock for all of them (20 beats a second).
class Sheen extends CustomPainter {
  Sheen(this.rim, this.radius, this.accent, this.dark, {this.kind})
    : super(repaint: kind != null ? clock : null);

  /// the block this is: the ping's and the multi-servers' turn their light and go red when things are slow; the
  /// server's stands still and flashes green when the country changes; null: a block like the others
  final SheenKind? kind;

  bool get live => kind != null;

  final CustomPainter rim;
  final double radius;
  final Color accent;
  final bool dark;

  /// one turn of the light flowing round the edge of a block
  static final clock = SlowClock(const Duration(seconds: 6));

  static void run(bool on) => on ? clock.start() : clock.stop();

  /// whether the home screen is in front (the moving sheets move only then): the home tab is shown and no page is open
  /// over it (the settings open on the root navigator: they are counted apart)
  static final home = ValueNotifier<bool>(true);
  static bool _homeTab = true;

  static void homeTab(bool on) {
    _homeTab = on;
    _syncHome();
  }

  static void _syncHome() {
    final v = _homeTab && Palette.settingsOpen == 0;
    if (home.value != v) home.value = v;
  }

  /// the ping is slow (the ping's block goes red)
  static bool alarm = false;

  /// the country of the server in use changed then: the server's block flashes green for a moment
  static DateTime greenAt = DateTime(2000);

  /// the server of one of the multi-servers changed then: their block flashes lime for a moment
  static DateTime multiGreenAt = DateTime(2000);

  /// the phone moved to another network then: the ping's block flashes blue (Wi-Fi) or light blue (mobile data)
  static DateTime netAt = DateTime(2000);
  static bool netMobile = false;

  static const _flash = Duration(milliseconds: 3500);

  /// how far each block's light is lit (it follows what is wanted a little at every beat: it comes and goes smoothly),
  /// and the colour it was last lit in (kept while it fades out)
  static final _tint = <SheenKind, double>{};
  static final _colour = <SheenKind, Color>{};

  /// The colour of what is happening now: a slow ping (red) first, then a new network, a new country, slow
  /// multi-servers; null: nothing.
  static Color? eventColour() =>
      _wanted(SheenKind.ping) ??
      _wanted(SheenKind.server) ??
      _wanted(SheenKind.multi);

  /// What the block of [kind] should show now: a colour, or null (nothing: no rim at all).
  static Color? _wanted(SheenKind kind, {bool dark = true}) {
    final now = DateTime.now();
    // the phone moved to another network: for that moment only its colour is shown, on the ping's block (a slow ping
    // or a new country, which often come with the move, wait until it has gone)
    if (now.difference(netAt) < _flash) {
      return kind == SheenKind.ping
          ? (netMobile ? const Color(0xFF8FD8FF) : const Color(0xFF2F7BFF))
          : null;
    }
    switch (kind) {
      case SheenKind.ping:
        return alarm ? Palette.alert : null;
      case SheenKind.multi:
        // (white: a server of theirs changed; nothing else lights them)
        return now.difference(multiGreenAt) < _flash
            // (white: by night the paper's white, by day the ink, so it shows on the light glass too)
            ? (dark ? const Color(0xFFF2F2EE) : const Color(0xFF2B2B2B))
            : null;
      case SheenKind.server:
        return now.difference(greenAt) < _flash
            ? const Color(0xFF34D27B)
            : null;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    rim.paint(canvas, size);
    if (size.isEmpty || !live) return;
    // no rim of its own at rest: the light comes only while something happens (a slow ping, a new country, another
    // network), flows round the edge and goes again
    final want = _wanted(kind!, dark: dark);
    if (want != null) _colour[kind!] = want;
    final lit =
        (_tint[kind] ?? 0) +
        ((want != null ? 1.0 : 0.0) - (_tint[kind] ?? 0)) * .08;
    _tint[kind!] = lit;
    final colour = _colour[kind];
    if (lit <= .01 || colour == null) return;
    final rect = Offset.zero & size;
    final rr = RSuperellipse.fromRectAndRadius(
      rect.deflate(.5),
      Radius.circular(radius),
    );
    // a soft glow inward from the edge, inside the block only (nothing round it lights up)
    canvas.save();
    canvas.clipRSuperellipse(rr);
    canvas.drawRSuperellipse(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..color = colour.withValues(alpha: lit * (dark ? .30 : .22))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    canvas.restore();
    const lo = .12, hi = .85;
    canvas.drawRSuperellipse(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..shader = SweepGradient(
          transform: GradientRotation(2 * math.pi * clock.value),
          colors: [
            for (var i = 0; i <= 24; i++)
              colour.withValues(
                alpha:
                    lit *
                    (lo +
                        (hi - lo) *
                            math.pow(
                              (1 + math.cos(4 * math.pi * i / 24)) / 2,
                              2.2,
                            )),
              ),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(Sheen old) =>
      old.accent != accent ||
      old.dark != dark ||
      old.kind != kind ||
      rim.shouldRepaint(old.rim);
}

enum SheenKind { ping, multi, server }

/// The blocks under it are of [kind] (see [Sheen]).
class SheenLive extends InheritedWidget {
  const SheenLive({
    super.key,
    this.kind = SheenKind.ping,
    required super.child,
  });

  final SheenKind kind;

  static SheenKind? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SheenLive>()?.kind;

  @override
  bool updateShouldNotify(SheenLive old) => old.kind != kind;
}

/// What the ping says when the phone has no network at all: quiet, in grey, with the sign of a lost network.
class NoNetwork extends StatelessWidget {
  const NoNetwork({super.key, this.size = 18, this.colour});

  final double size;

  /// the colour (the soft grey of the page if none)
  final Color? colour;

  @override
  Widget build(BuildContext context) {
    final soft = colour ?? Palette.soft(isDark(context));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.wifi_off_rounded, size: size * 1.15, color: soft),
        SizedBox(width: size * .45),
        Text(
          'нет сети',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontWeight: FontWeight.w600,
            fontSize: size,
            letterSpacing: size * .02,
            color: soft,
          ),
        ),
      ],
    );
  }
}

/// A block with its rim painted over it. A rim that moves (the "Перелив" light on the ping's and the multi-servers'
/// blocks) is a layer of its own over the block's own layer: a beat of the light redraws the thin rim alone, not the
/// block and the page under it (that doubled the work of the screen).
Widget withRim(CustomPainter rim, Widget box) {
  if (rim is Sheen && rim.live) {
    return Stack(
      clipBehavior: Clip.none,
      // (the block keeps the size it is given: with a loose fit a block that grows to fill its slot stayed at its
      // content's height, and the rim drawn round the whole slot showed a second edge under it)
      fit: StackFit.passthrough,
      children: [
        RepaintBoundary(child: box),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(child: CustomPaint(painter: rim)),
          ),
        ),
      ],
    );
  }
  return CustomPaint(foregroundPainter: rim, child: box);
}

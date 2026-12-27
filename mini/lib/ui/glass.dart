import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Glass without its cost: a sheet of soft colours that stands still, and see-through blocks on it. No blur, no
/// motion: both are paid for at every frame on a modest phone.
///
/// The looks: each has its own accent and its own sheet (drawn once, standing still).
class MiniLook {
  const MiniLook(
    this.name,
    this.accent,
    this.light,
    this.dark,
    this.glows,
    this.kind,
  );

  final String name;
  final Color accent;
  final Color light;
  final Color dark;

  /// (colour, x, y, radius) of the soft lights, x and y from -1 to 1
  final List<(Color, double, double, double)> glows;
  final String kind;

  static const all = [
    MiniLook(
      'Стекло',
      Color(0xFF2F7BFF),
      Color(0xFFECECEE),
      Color(0xFF111113),
      [(Color(0xFF9AA0AD), 1, -1, 1), (Color(0xFF6B7280), -1, 1, .9)],
      'dots',
    ),
    MiniLook('Лес', Color(0xFF1FA463), Color(0xFFE7F2EA), Color(0xFF0B1510), [
      (Color(0xFF2FBF71), .8, -.9, 1),
      (Color(0xFF9BD14B), -1, -.3, .8),
    ], 'hills'),
    MiniLook('Океан', Color(0xFF0FA3C4), Color(0xFFE4F2F7), Color(0xFF08141A), [
      (Color(0xFF1BA8D6), 0, -1, 1.1),
      (Color(0xFF4B5BE0), 1, .6, .8),
    ], 'waves'),
    MiniLook(
      'Графит',
      Color(0xFF8D93A0),
      Color(0xFFECECEE),
      Color(0xFF111113),
      [(Color(0xFF9AA0AD), 1, -1, 1), (Color(0xFF6B7280), -1, 1, .9)],
      'dots',
    ),
    MiniLook('Рубин', Color(0xFFE23A44), Color(0xFFFCEBEC), Color(0xFF190D0F), [
      (Color(0xFFE23A44), -1, -.8, 1),
      (Color(0xFFFF7A59), 1, .5, .9),
    ], 'rings'),
    // Main AVET themes (lightweight, zero blur / zero animation overhead)
    MiniLook(
      'Mosaic',
      Color(0xFF2F7BFF),
      Color(0xFFF2F2F5),
      Color(0xFF0E0E10),
      [],
      'mosaic',
    ),
    MiniLook(
      'Studio',
      Color(0xFFE23A44),
      Color(0xFFF1EFEA),
      Color(0xFF1A1A1D),
      [],
      'studio',
    ),
    MiniLook(
      'Atlas',
      Color(0xFF2D6BFF),
      Color(0xFFEEF1F7),
      Color(0xFF0D1016),
      [(Color(0xFF2D6BFF), 0.0, -1.0, 1.05)],
      'atlas',
    ),
    MiniLook(
      'Sand',
      Color(0xFFE25B3C),
      Color(0xFFDBD8D3),
      Color(0xFF171615),
      [],
      'sand',
    ),
    MiniLook(
      'Material 3',
      Color(0xFF8D93A0),
      Color(0xFFEEEEEE),
      Color(0xFF131313),
      [],
      'm3',
    ),
  ];

  /// the look in use (set where the app is built)
  static int index = 0;
  static MiniLook get now => all[index.clamp(0, all.length - 1)];
}

/// The accent of the look in use.
Color get accent => MiniLook.now.accent;

/// Contrast-safe accent color for small icons, checkmarks, radio dots, and labels.
Color accentInk(BuildContext c) {
  final dark = _dark(c);
  final look = MiniLook.now;
  if (look.kind == 'm3') return Theme.of(c).colorScheme.primary;
  if (look.kind == 'sand' && !dark) return const Color(0xFFC44123);
  if (look.name == 'Графит' && !dark) return const Color(0xFF3E4450);
  return accent;
}

bool _dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

/// The second line's colour: clearer than the usual grey, which is lost on a see-through block.
Color soft(BuildContext c) {
  final dark = _dark(c);
  final k = MiniLook.now.kind;
  if (k == 'sand' || k == 'm3' || k == 'studio') {
    return dark ? const Color(0xFFA29F9A) : const Color(0xFF5E5B56);
  }
  return dark ? const Color(0xFFC4C8D0) : const Color(0xFF4A515C);
}

class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(painter: _Sheet(_dark(context), MiniLook.now)),
      ),
      child,
    ],
  );
}

class _Sheet extends CustomPainter {
  const _Sheet(this.dark, this.look);

  final bool dark;
  final MiniLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final w = size.width, h = size.height;
    canvas.drawRect(all, Paint()..color = dark ? look.dark : look.light);
    for (final (colour, x, y, r) in look.glows) {
      final c = colour.withValues(alpha: dark ? .28 : .22);
      canvas.drawRect(
        all,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(x, y),
            radius: r,
            colors: [c, c.withValues(alpha: 0)],
          ).createShader(all),
      );
    }
    switch (look.kind) {
      case 'sand':
        canvas.drawRect(
          all,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: dark
                  ? const [
                      Color(0xFF1C1B1A),
                      Color(0xFF171615),
                      Color(0xFF131211),
                    ]
                  : const [
                      Color(0xFFDFDCD7),
                      Color(0xFFDBD8D3),
                      Color(0xFFD6D3CE),
                    ],
            ).createShader(all),
        );
      case 'mosaic':
        const step = 28.0;
        final line = Paint()
          ..strokeWidth = 1
          ..color = (dark ? Colors.white : Colors.black).withValues(
            alpha: dark ? .04 : .045,
          );
        final tile = Paint()
          ..color = (dark ? Colors.white : Colors.black).withValues(
            alpha: .025,
          );
        for (var x = 0.0; x < w; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, h), line);
        }
        for (var y = 0.0; y < h; y += step) {
          canvas.drawLine(Offset(0, y), Offset(w, y), line);
        }
        for (var row = 0; row * step < h; row++) {
          for (var col = 0; col * step < w; col++) {
            if ((row * 3 + col * 5) % 7 == 0) {
              canvas.drawRect(
                Rect.fromLTWH(col * step, row * step, step, step),
                tile,
              );
            }
          }
        }
      case 'hills':
        for (final (i, hill) in const [
          (.66, .16),
          (.76, .22),
          (.87, .3),
        ].indexed) {
          final path = Path()..moveTo(0, h);
          for (var x = 0.0; x <= w; x += 6) {
            path.lineTo(x, h * hill.$1 + math.sin(x / w * 5 + i * 1.7) * 16);
          }
          path
            ..lineTo(w, h)
            ..close();
          canvas.drawPath(
            path,
            Paint()
              ..color =
                  (i == 1 ? const Color(0xFF1FA463) : const Color(0xFF2FBF71))
                      .withValues(alpha: dark ? hill.$2 * .8 : hill.$2),
          );
        }
      case 'waves':
        for (var i = 0; i < 8; i++) {
          final path = Path();
          for (var x = 0.0; x <= w; x += 6) {
            final y = h * .62 + i * 22 + math.sin(x / w * 6 + i * .6) * 10;
            x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
          }
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = const Color(
                0xFF1BA8D6,
              ).withValues(alpha: ((dark ? .3 : .32) - i * .03).clamp(0.02, 1)),
          );
        }
      case 'dots':
        final p = Paint();
        for (var a = 8.0; a < w; a += 14) {
          for (var b = 8.0; b < h; b += 14) {
            final d = math.sqrt(math.pow(a - w, 2) + b * b) / (w * 1.6);
            final al = .45 * (1 - d);
            if (al <= 0.02) continue;
            canvas.drawRect(
              Rect.fromLTWH(a, b, 2, 2),
              p..color = const Color(0xFF9AA0AD).withValues(alpha: al),
            );
          }
        }
      case 'rings':
        for (var i = 1; i <= 6; i++) {
          canvas.drawCircle(
            Offset(w * 1.05, h * .98),
            w * .28 * i,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..color = const Color(
                0xFFE23A44,
              ).withValues(alpha: (dark ? .3 : .26) - i * .03),
          );
        }
      case 'studio':
        final p = Paint()
          ..strokeWidth = 1
          ..color = (dark ? Colors.white : Colors.black).withValues(
            alpha: dark ? .05 : .06,
          );
        for (var x = -h; x < w + h; x += 18) {
          canvas.drawLine(Offset(x, 0), Offset(x + h, h), p);
        }
        final guide = Paint()
          ..strokeWidth = 1
          ..color = (dark ? Colors.white : Colors.black).withValues(alpha: .05);
        canvas.drawLine(const Offset(16, 0), Offset(16, h), guide);
        canvas.drawLine(Offset(w - 16, 0), Offset(w - 16, h), guide);
    }
  }

  @override
  bool shouldRepaint(_Sheet old) => old.dark != dark || old.look != look;
}

class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = _dark(context);
    final kind = MiniLook.now.kind;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0)
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: soft(context).withValues(alpha: .16),
            ),
          c,
        ],
      ],
    );

    if (kind == 'sand') {
      return Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF242322) : const Color(0xFFEAE7E2),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: Colors.white.withValues(alpha: dark ? .06 : .72),
            width: 1,
          ),
          boxShadow: dark
              ? [
                  BoxShadow(
                    color: const Color(0xFF030303).withValues(alpha: .48),
                    offset: const Offset(0, 3),
                    blurRadius: 18,
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: .72),
                    offset: const Offset(0, -3),
                    blurRadius: 10,
                  ),
                  BoxShadow(
                    color: const Color(0xFF706B63).withValues(alpha: .28),
                    offset: const Offset(0, 5),
                    blurRadius: 16,
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(23),
          child: Material(type: MaterialType.transparency, child: body),
        ),
      );
    }
    if (kind == 'm3') {
      return Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1F1F1F) : Colors.white,
          borderRadius: BorderRadius.circular(26),
          boxShadow: dark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .05),
                    offset: const Offset(0, 2),
                    blurRadius: 10,
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Material(type: MaterialType.transparency, child: body),
        ),
      );
    }
    if (kind == 'atlas') {
      return Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF161A22) : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: .10)
                : const Color(0xFF1A2438).withValues(alpha: .08),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .32 : .06),
              offset: const Offset(0, 4),
              blurRadius: 16,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: Material(type: MaterialType.transparency, child: body),
        ),
      );
    }
    if (kind == 'studio') {
      return Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF222226) : const Color(0xFFFAF9F6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: (dark ? Colors.white : Colors.black).withValues(alpha: .22),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .28 : .06),
              offset: const Offset(0, 2),
              blurRadius: 8,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Material(type: MaterialType.transparency, child: body),
        ),
      );
    }
    if (kind == 'mosaic') {
      return Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF16161A) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: (dark ? Colors.white : Colors.black).withValues(
              alpha: dark ? .13 : .10,
            ),
            width: 1.2,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Material(type: MaterialType.transparency, child: body),
        ),
      );
    }

    return Material(
      color: Colors.white.withValues(alpha: dark ? .07 : .55),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: Colors.white.withValues(alpha: dark ? .12 : .8)),
      ),
      clipBehavior: Clip.antiAlias,
      child: body,
    );
  }
}

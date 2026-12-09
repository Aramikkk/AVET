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
  ];

  /// the look in use (set where the app is built)
  static int index = 0;
  static MiniLook get now => all[index.clamp(0, all.length - 1)];
}

/// The accent of the look in use.
Color get accent => MiniLook.now.accent;

bool _dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

/// The second line's colour: clearer than the usual grey, which is lost on a see-through block.
Color soft(BuildContext c) =>
    _dark(c) ? const Color(0xFFC4C8D0) : const Color(0xFF4A515C);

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
    final line = Colors.white.withValues(alpha: dark ? .12 : .8);
    return Material(
      color: Colors.white.withValues(alpha: dark ? .07 : .55),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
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
      ),
    );
  }
}

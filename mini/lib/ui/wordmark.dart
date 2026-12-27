import 'package:avet/ui/glass.dart';
import 'package:flutter/material.dart';

/// AVET's name as its icon draws it (the same shapes, painted here: no SVG library), with a "mini" pill after it.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.height = 30});

  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final isM3 = MiniLook.now.kind == 'm3';
    final isGraphite = MiniLook.now.name == 'Графит';
    final aColor = isM3
        ? (dark ? Colors.white : const Color(0xFF141414))
        : (isGraphite && !dark ? const Color(0xFF4E5460) : accent);
    final badgeFill = isM3
        ? (dark ? const Color(0xFFE2E2E2) : const Color(0xFF2B2B2B))
        : (isGraphite
              ? (dark ? const Color(0xFF8D93A0) : const Color(0xFF4E5460))
              : accent);
    final badgeText = isM3
        ? (dark ? const Color(0xFF141414) : Colors.white)
        : (isGraphite && dark ? const Color(0xFF141414) : Colors.white);
    return Semantics(
      label: 'AVET Mini',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        // the pill sits low, a little under the letters' bottom line, close after the T (the painting's own right margin
        // is the gap)
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          CustomPaint(
            size: Size(height * 103.23 / 28, height),
            painter: _Name(dark ? Colors.white : const Color(0xFF111111), aColor),
          ),
          Container(
            margin: EdgeInsets.only(bottom: height / 28),
            decoration: BoxDecoration(
              color: badgeFill,
              borderRadius: BorderRadius.circular(height),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: height * .18),
              child: Text(
                'mini',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: badgeText,
                  fontSize: height * .34,
                  height: 1.35,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Name extends CustomPainter {
  const _Name(this.ink, this.accentColor);

  final Color ink;
  final Color accentColor;

  // E and T, slanted: corners as x, y
  static const _letters = <List<double>>[
    [50.43, 0, 58.06, 0, 45.06, 20, 37.43, 20],
    [50.43, 0, 69.43, 0, 65.27, 6.4, 46.27, 6.4],
    [45.69, 7.3, 60.89, 7.3, 57.38, 12.7, 42.18, 12.7],
    [41.59, 13.6, 60.59, 13.6, 56.43, 20, 37.43, 20],
    [73.23, 0, 95.23, 0, 91.07, 6.4, 69.07, 6.4],
    [80.42, 0, 88.05, 0, 75.05, 20, 67.42, 20],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / 28);
    canvas.translate(4, 4);
    // A and V as one stroke, cut flat at the top and the bottom
    final stroke = Path()
      ..moveTo(-3.16, 30.73)
      ..lineTo(16.82, 0)
      ..lineTo(29.82, 20)
      ..lineTo(49.79, -10.73);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.4
      ..strokeMiterLimit = 20
      ..color = ink;
    canvas.save();
    canvas.clipRect(const Rect.fromLTRB(-50, 0, 350, 20));
    canvas.drawPath(stroke, line);
    // the A's left leg and its point in the accent
    canvas.clipRect(const Rect.fromLTRB(-50, 0, 16.82, 20));
    canvas.drawPath(stroke, line..color = accentColor);
    canvas.restore();
    canvas.drawCircle(
      const Offset(16.82, 14),
      1.5,
      Paint()..color = accentColor,
    );
    final fill = Paint()..color = ink;
    for (final p in _letters) {
      canvas.drawPath(
        Path()..addPolygon([
          for (var i = 0; i < p.length; i += 2) Offset(p[i], p[i + 1]),
        ], true),
        fill,
      );
    }
  }

  @override
  bool shouldRepaint(_Name old) =>
      old.ink != ink || old.accentColor != accentColor;
}

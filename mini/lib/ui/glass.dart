import 'package:flutter/material.dart';

/// Glass without its cost: a sheet of soft colours that stands still, and see-through blocks on it. No blur, no
/// motion: both are paid for at every frame on a modest phone.
const accent = Color(0xFF2F7BFF);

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
      RepaintBoundary(child: CustomPaint(painter: _Sheet(_dark(context)))),
      child,
    ],
  );
}

class _Sheet extends CustomPainter {
  const _Sheet(this.dark);

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()..color = dark ? const Color(0xFF0E1116) : const Color(0xFFE9EFF8),
    );
    void glow(Alignment at, Color colour, double radius) => canvas.drawRect(
      all,
      Paint()
        ..shader = RadialGradient(
          center: at,
          radius: radius,
          colors: [colour, colour.withValues(alpha: 0)],
        ).createShader(all),
    );
    glow(
      const Alignment(-1, -.8),
      accent.withValues(alpha: dark ? .30 : .22),
      1,
    );
    glow(
      const Alignment(1.1, .2),
      const Color(0xFF8A5CFF).withValues(alpha: dark ? .18 : .14),
      .9,
    );
    glow(
      const Alignment(-.6, 1),
      const Color(0xFF22C7B8).withValues(alpha: dark ? .16 : .14),
      .9,
    );
  }

  @override
  bool shouldRepaint(_Sheet old) => old.dark != dark;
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

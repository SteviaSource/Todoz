import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The shopping-bag illustration of frames 10 (all done, [done] = true)
/// and 11 (first use, plus sign). Drawn with ColorScheme roles so it
/// follows dynamic colour; only the amber sparkle is [AppColors.accent].
class ShoppingIllustration extends StatelessWidget {
  const ShoppingIllustration({super.key, this.done = false, this.size = 180});

  final bool done;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BagPainter(Theme.of(context).colorScheme, done: done),
      ),
    );
  }
}

class _BagPainter extends CustomPainter {
  _BagPainter(this.scheme, {required this.done});

  final ColorScheme scheme;
  final bool done;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 180;
    canvas.scale(s);

    // Backdrop disc.
    canvas.drawCircle(
      const Offset(90, 90),
      88,
      Paint()..color = scheme.primaryContainer.withValues(alpha: 0.45),
    );

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Baguette behind the bag (tertiary).
    final bread = RRect.fromRectAndRadius(
      const Rect.fromLTWH(44, 26, 14, 52),
      const Radius.circular(7),
    );
    canvas.save();
    canvas.translate(51, 52);
    canvas.rotate(-0.28);
    canvas.translate(-51, -52);
    canvas.drawRRect(bread, Paint()..color = scheme.surfaceContainerHigh);
    canvas.drawRRect(bread, stroke..color = scheme.tertiary);
    for (final y in [40.0, 50.0]) {
      canvas.drawLine(Offset(47, y), Offset(55, y - 4), stroke..color = scheme.tertiary);
    }
    canvas.restore();

    // Handle.
    canvas.drawArc(
      const Rect.fromLTWH(66, 30, 46, 46),
      math.pi,
      math.pi,
      false,
      stroke..color = scheme.primary,
    );

    // Apple (secondary).
    canvas.drawCircle(
      const Offset(124, 52),
      15,
      Paint()..color = scheme.secondaryContainer,
    );
    canvas.drawCircle(const Offset(124, 52), 15, stroke..color = scheme.secondary);
    final leaf = Path()
      ..moveTo(126, 37)
      ..quadraticBezierTo(132, 28, 142, 30)
      ..quadraticBezierTo(136, 38, 126, 37);
    canvas.drawPath(leaf, Paint()..color = scheme.secondary);

    // Bag body.
    final bag = Path()
      ..moveTo(52, 62)
      ..lineTo(128, 62)
      ..lineTo(134, 148)
      ..quadraticBezierTo(134, 152, 130, 152)
      ..lineTo(50, 152)
      ..quadraticBezierTo(46, 152, 46, 148)
      ..close();
    canvas.drawPath(bag, Paint()..color = scheme.surfaceContainerHigh);
    canvas.drawPath(bag, stroke..color = scheme.primary);
    canvas.drawCircle(const Offset(68, 68), 3, Paint()..color = scheme.primary);
    canvas.drawCircle(const Offset(110, 68), 3, Paint()..color = scheme.primary);

    // Centre mark.
    const c = Offset(90, 108);
    if (done) {
      canvas.drawCircle(c, 22, Paint()..color = scheme.primary);
      final check = Path()
        ..moveTo(80, 108)
        ..lineTo(87, 115)
        ..lineTo(101, 100);
      canvas.drawPath(
        check,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = scheme.onPrimary,
      );
    } else {
      final plus = Paint()
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = scheme.primary;
      canvas.drawLine(const Offset(90, 94), const Offset(90, 122), plus);
      canvas.drawLine(const Offset(76, 108), const Offset(104, 108), plus);
    }

    // Sparkles.
    _sparkle(canvas, const Offset(156, 28), 7, AppColors.accent);
    _sparkle(canvas, const Offset(22, 62), 5, scheme.primary);
    _sparkle(canvas, const Offset(152, 112), 4, scheme.tertiary);
    _sparkle(canvas, const Offset(30, 128), 3.5, AppColors.accent);
  }

  void _sparkle(Canvas canvas, Offset c, double r, Color color) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BagPainter old) =>
      old.scheme != scheme || old.done != done;
}

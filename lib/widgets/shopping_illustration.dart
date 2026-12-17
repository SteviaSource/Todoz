import 'package:flutter/material.dart';

import 'stv.dart';

/// Square shopping bag drawn on the 2 px line grid: an outlined bag with a
/// handle; empty it shows a `+` made of cells, [done] shows the Todoz
/// check. Used for a list that has never had items.
class ShoppingIllustration extends StatelessWidget {
  const ShoppingIllustration({super.key, this.done = false, this.size = 128});

  final bool done;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _BagPainter(done: done)),
    );
  }
}

class _BagPainter extends CustomPainter {
  _BagPainter({required this.done});

  final bool done;

  static const _plusCells = [(3, 1), (3, 2), (1, 3), (2, 3), (3, 3), (4, 3), (5, 3), (3, 4), (3, 5)];

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 16; // 16-unit grid
    final line = Paint()
      ..color = Stv.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    // Handle.
    canvas.drawRect(Rect.fromLTWH(5 * u, 1 * u, 6 * u, 4 * u), line);
    // Bag body (covers the handle's lower half).
    final body = Rect.fromLTWH(2 * u, 4 * u, 12 * u, 11 * u);
    canvas.drawRect(body, Paint()..color = Stv.ink);
    canvas.drawRect(body, line);

    final cell = Paint()..color = Stv.paper;
    if (done) {
      // The Todoz check (8×8 grid), centred in the body.
      const cells = [(0, 4), (1, 4), (1, 5), (2, 5), (2, 6), (3, 6), (3, 5), (4, 5), (4, 4), (5, 4), (5, 3), (6, 3),
        (6, 2), (7, 2), (7, 1)];
      final c = u * 0.9;
      final ox = body.center.dx - 4 * c, oy = body.center.dy - 4.5 * c;
      for (final (x, y) in cells) {
        canvas.drawRect(Rect.fromLTWH(ox + x * c + 1, oy + y * c + 1, c - 2, c - 2), cell);
      }
    } else {
      final c = u * 0.9;
      final ox = body.center.dx - 3.5 * c, oy = body.center.dy - 3.5 * c;
      for (final (x, y) in _plusCells) {
        canvas.drawRect(Rect.fromLTWH(ox + x * c + 1, oy + y * c + 1, c - 2, c - 2), cell..color = Stv.grey500);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BagPainter old) => old.done != done;
}

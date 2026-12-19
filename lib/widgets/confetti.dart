import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/stv.dart';

/// A one-shot confetti burst for a task that was just completed: square
/// pieces (the design is square everywhere) in the priority colours and
/// paper fly up and out of [Confetti.burst]'s origin, tumble and fall, and
/// fade out after [duration]. It lives in the root overlay, so it keeps
/// playing when the completed row moves down the list. Reduced motion: none.
abstract final class Confetti {
  static const duration = Duration(milliseconds: 1100);
  static const pieces = 32;

  static const colors = [Stv.paper, AppColors.blue, AppColors.accent, AppColors.orange, Stv.signal, Color(0xFF64FFDA)];

  /// Off in widget tests that don't want an extra overlay (default on).
  static bool enabled = true;

  /// Bursts at [origin] (global coordinates). Returns the overlay entry, or
  /// null when nothing was shown (disabled, reduced motion, no overlay).
  static OverlayEntry? burst(BuildContext context, Offset origin, {int? seed}) {
    if (!enabled || Motion.reduced(context)) return null;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return null;
    final box = overlay.context.findRenderObject() as RenderBox?;
    final local = box == null ? origin : box.globalToLocal(origin);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: ConfettiBurst(
          key: const ValueKey('confetti'),
          origin: local,
          seed: seed,
          onDone: () {
            if (entry.mounted) entry.remove();
          },
        ),
      ),
    );
    overlay.insert(entry);
    return entry;
  }
}

/// The burst itself (also usable inline); calls [onDone] when finished.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key, required this.origin, this.onDone, this.seed});

  final Offset origin;
  final VoidCallback? onDone;
  final int? seed;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: Confetti.duration)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone?.call();
    })
    ..forward();
  late final List<_Piece> _pieces = _Piece.spray(math.Random(widget.seed));

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.infinite, painter: _ConfettiPainter(_t, widget.origin, _pieces));
}

class _Piece {
  _Piece(this.velocity, this.spin, this.angle, this.size, this.color, this.flutter);

  final Offset velocity; // px / s
  final double spin; // rad / s
  final double angle;
  final double size;
  final Color color;
  final double flutter; // phase of the sideways wobble

  /// Mostly upward, fanned out (−160° … −20°), varied speed and size.
  static List<_Piece> spray(math.Random r) => [
    for (var i = 0; i < Confetti.pieces; i++)
      () {
        final a = -math.pi * (0.11 + 0.78 * r.nextDouble());
        final speed = 260 + 320 * r.nextDouble();
        return _Piece(
          Offset(math.cos(a), math.sin(a)) * speed,
          (r.nextDouble() - 0.5) * 18,
          r.nextDouble() * math.pi,
          4 + 4 * r.nextDouble(),
          Confetti.colors[i % Confetti.colors.length],
          r.nextDouble() * math.pi * 2,
        );
      }(),
  ];
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.origin, this.pieces) : super(repaint: t);

  final Animation<double> t;
  final Offset origin;
  final List<_Piece> pieces;

  static const gravity = 900.0; // px / s²
  static const drag = 1.6; // air: the burst slows quickly, then pieces drift

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v >= 1) return;
    final s = v * Confetti.duration.inMilliseconds / 1000; // seconds
    // Velocity decays with e^(-drag·s); gravity pulls throughout.
    final decay = (1 - math.exp(-drag * s)) / drag;
    final opacity = v < 0.7 ? 1.0 : 1 - (v - 0.7) / 0.3;
    final paint = Paint();
    for (final p in pieces) {
      final pos = origin + p.velocity * decay + Offset(math.sin(p.flutter + s * 9) * 6, 0.5 * gravity * s * s * 0.55);
      paint.color = p.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.angle + p.spin * s);
      // Tumbling: the square flattens and opens like a turning card.
      canvas.scale(1, math.cos(p.flutter + s * 7).abs() * 0.8 + 0.2);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.origin != origin || old.pieces != pieces;
}

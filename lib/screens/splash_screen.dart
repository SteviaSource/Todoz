import 'package:flutter/material.dart';

import '../widgets/stv.dart';

/// Splash (design frame 01): the cell mark, the TODOZ wordmark, a caption
/// and a thin load bar.
///
/// With [beat] the mark plays the heartbeat: per 1200 ms cycle it scales
/// 1 → 1.08 → 1 twice (lub-dub, ease-out up, ease-in down) while two square
/// rings grow out of it and fade. The haptic heartbeat is fired by the
/// caller on the same cycle. Reduced motion: still mark, static rings.
/// [progress] (0–1) drives the load bar; null = static stub.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, this.beat, this.progress, this.caption = 'Opening vault'});

  /// 0–1 phase of the current heartbeat cycle, or null for a still mark.
  final Animation<double>? beat;
  final Animation<double>? progress;
  final String caption;

  static const markSize = 128.0;

  /// Mark scale over one cycle: two beats (1.08, then 1.05).
  static double scaleAt(double t) {
    double bump(double t, double start, double amp) {
      const up = 0.07, down = 0.12;
      if (t < start || t > start + up + down) return 0;
      if (t < start + up) return amp * Motion.easeOut.transform((t - start) / up);
      return amp * (1 - Curves.easeInOut.transform((t - start - up) / down));
    }

    return 1 + bump(t, 0, 0.08) + bump(t, 0.2, 0.05);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    final b = reduced ? null : beat;
    Widget mark = const TodozMark(size: markSize);
    if (b != null) {
      mark = AnimatedBuilder(
        animation: b,
        builder: (context, child) => Transform.scale(scale: scaleAt(b.value), child: child),
        child: mark,
      );
    }
    Widget ring(int i, double op) {
      final base = markSize + (i + 1) * 28.0;
      if (b == null) {
        return _Ring(size: base, opacity: op);
      }
      return AnimatedBuilder(
        animation: b,
        builder: (context, _) {
          // Each ring travels outward and fades over the cycle.
          final t = ((b.value + i * 0.12) % 1.0);
          final grow = Motion.easeOut.transform(t);
          return _Ring(size: markSize + grow * 70, opacity: op * (1 - t));
        },
      );
    }

    return Scaffold(
      backgroundColor: Stv.ink,
      body: Semantics(
        label: 'Todoz. $caption',
        child: Stack(
          children: [
            Align(
              alignment: const Alignment(0, -0.1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [ring(1, 0.15), ring(0, 0.35), mark],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('TODOZ', style: Stv.monoStyle(34, color: Stv.paper, weight: FontWeight.w700, ls: 12)),
                  const SizedBox(height: 10),
                  Text('// your vault is the app', style: Stv.monoStyle(13, color: Stv.grey500)),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 70 + MediaQuery.viewPaddingOf(context).bottom,
              child: Column(
                children: [
                  Text(Stv.caps(caption), style: Stv.monoStyle(11, color: Stv.grey500, ls: 8)),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 120,
                    height: 2,
                    child: progress == null
                        ? const ColoredBox(color: Stv.line)
                        : AnimatedBuilder(
                            animation: progress!,
                            builder: (context, _) => LinearProgressIndicator(
                              value: progress!.value,
                              minHeight: 2,
                              color: Stv.paper,
                              backgroundColor: Stv.line,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.opacity});
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          border: Border.all(color: Stv.paper.withValues(alpha: opacity.clamp(0, 1)), width: 1.5),
        ),
      );
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../services/vault_repository.dart';
import 'stv.dart';

/// "Deleted “…”" snackbar with UNDO (3 s). Undo restores the task in the
/// background while a second snackbar shows the mark beating in time with
/// the heartbeat haptic (lub-dub every 1200 ms, stopped after 5 s).
void showUndoDelete(ScaffoldMessengerState messenger, VaultRepository repo, Todo t) {
  messenger.hideCurrentSnackBar();
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? ctrl;
  ctrl = messenger.showSnackBar(
    stvSnackBar(
      'Deleted “${t.title}”',
      action: 'Undo',
      onAction: () {
        ctrl?.close();
        AppFeedback.heartbeat();
        final heartbeat = Timer.periodic(const Duration(milliseconds: 1200), (_) => AppFeedback.heartbeat());
        messenger.showSnackBar(
          stvSnackBar(
            'Restoring task…',
            leading: const HeartbeatMark(),
            duration: const Duration(seconds: 5),
          ),
        );
        Future.delayed(const Duration(seconds: 5), heartbeat.cancel);
        unawaited(Future.microtask(() async {
          await repo.save(t);
          await repo.reload();
        }));
      },
    ),
  );
  // The undo window is time-limited.
  Future.delayed(const Duration(seconds: 3), () => ctrl?.close());
}

/// The 16 dp mark doing the lub-dub (1200 ms cycle). Reduced motion: still.
class HeartbeatMark extends StatefulWidget {
  const HeartbeatMark({super.key, this.size = 16});
  final double size;

  @override
  State<HeartbeatMark> createState() => _HeartbeatMarkState();
}

class _HeartbeatMarkState extends State<HeartbeatMark> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static double _scale(double t) {
    if (t < 0.08) return 1 + 0.3 * Motion.easeOut.transform(t / 0.08);
    if (t < 0.18) return 1.3 - 0.3 * Curves.easeInOut.transform((t - 0.08) / 0.1);
    if (t < 0.24) return 1 + 0.18 * Motion.easeOut.transform((t - 0.18) / 0.06);
    if (t < 0.34) return 1.18 - 0.18 * Curves.easeInOut.transform((t - 0.24) / 0.1);
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final mark = TodozMark(size: widget.size);
    if (Motion.reduced(context)) return mark;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.scale(scale: _scale(_c.value), child: child),
      child: mark,
    );
  }
}

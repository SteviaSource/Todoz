import 'package:flutter/material.dart';

import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../services/vault_backend.dart';
import 'confetti.dart';
import 'link_preview.dart';
import 'stv.dart';
import 'task_badges.dart';

/// Returns the set of attachment badge types present for a todo.
Set<AttachmentBadgeType> getAttachmentBadgeTypes(
  Todo todo,
  List<String> attachmentFiles,
) {
  final types = <AttachmentBadgeType>{};
  if (extractUrls(todo.body).isNotEmpty) {
    types.add(AttachmentBadgeType.link);
  }
  for (final file in attachmentFiles) {
    final ext = file.split('.').last.toLowerCase();
    if (ext == 'pdf') {
      types.add(AttachmentBadgeType.pdf);
    } else if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg'].contains(ext)) {
      types.add(AttachmentBadgeType.image);
    }
  }
  return types;
}

/// One task row (design frame 05, "Task row" states on the Components page):
/// square checkbox · Fira title · Hack meta (+ reminder bell) · pill tags,
/// priority as cells on the right, a 1 px hairline below.
///
/// * Overdue: signal-tint fill, 3 px red left edge, red meta, and a red
///   glare that sweeps across the row every few seconds ([OverdueGlare]).
/// * Completing (checkbox or swipe): a confetti burst from the checkbox
///   ([Confetti]).
/// * Done: accent checkbox, grey struck-through title, grey meta.
/// * Multi-select: a round selection mark replaces the checkbox, selected
///   rows fill with [Stv.selected], swipes are off.
/// * Swipe right = done (paper behind, ink check, "DONE"), swipe left =
///   delete (red behind, "DELETE"); 20 % thresholds with a haptic tick.
class TaskCard extends StatefulWidget {
  const TaskCard({
    super.key,
    required this.todo,
    required this.onToggle,
    required this.onDelete,
    required this.onTap,
    this.backend,
    this.multiSelectMode = false,
    this.isSelected = false,
    this.onLongPress,
    this.onToggleSelection,
  });

  final Todo todo;
  final VoidCallback onToggle;
  final Future<bool> Function(Todo todo) onDelete;
  final VoidCallback onTap;
  final VaultBackend? backend;
  final bool multiSelectMode;
  final bool isSelected;
  final VoidCallback? onLongPress;
  final VoidCallback? onToggleSelection;

  @override
  State<TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<TaskCard> {
  Set<AttachmentBadgeType> _badgeTypes = const {};
  bool _deleteHapticFired = false;

  /// Calls [TaskCard.onToggle]; completing an open task throws confetti
  /// from the checkbox (the row's checkbox centre, unshifted by a swipe).
  void _toggle() {
    if (!widget.todo.completed) {
      final box = context.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        Confetti.burst(context, box.localToGlobal(const Offset(Stv.x - 13 + 24, 3 + 24)));
      }
    }
    widget.onToggle();
  }

  @override
  void initState() {
    super.initState();
    _loadAttachmentTypes();
  }

  Future<void> _loadAttachmentTypes() async {
    final backend = widget.backend;
    final linkOnly = getAttachmentBadgeTypes(widget.todo, const []);
    if (backend == null) {
      if (linkOnly.isNotEmpty) setState(() => _badgeTypes = linkOnly);
      return;
    }
    try {
      final files = await backend.listAttachments(widget.todo.id);
      if (mounted) {
        setState(() => _badgeTypes = getAttachmentBadgeTypes(widget.todo, files));
      }
    } catch (_) {
      // Badges are optional.
      if (mounted) setState(() => _badgeTypes = linkOnly);
    }
  }

  @override
  void didUpdateWidget(TaskCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.todo.id != widget.todo.id || oldWidget.todo.body != widget.todo.body) {
      _badgeTypes = const {};
      _loadAttachmentTypes();
    }
  }

  @override
  Widget build(BuildContext context) {
    final todo = widget.todo;
    final row = _TaskRow(
      todo: todo,
      badges: _badgeTypes,
      multiSelectMode: widget.multiSelectMode,
      isSelected: widget.isSelected,
      onTap: widget.multiSelectMode ? widget.onToggleSelection : widget.onTap,
      onLongPress: widget.multiSelectMode ? null : widget.onLongPress,
      onToggle: () {
        AppFeedback.medium();
        _toggle();
      },
    );
    final card = todo.isOverdue && !widget.multiSelectMode
        ? Stack(
            children: [
              row,
              const Positioned.fill(child: OverdueGlare()),
            ],
          )
        : row;
    if (widget.multiSelectMode) return card;

    return Dismissible(
      key: ValueKey('todo-${todo.id}'),
      direction: DismissDirection.horizontal,
      dismissThresholds: const {DismissDirection.startToEnd: 0.2, DismissDirection.endToStart: 0.2},
      onUpdate: (details) {
        if (details.reached && !details.previousReached) {
          if (details.direction == DismissDirection.endToStart && !_deleteHapticFired) {
            _deleteHapticFired = true;
            AppFeedback.heavy();
          } else if (details.direction == DismissDirection.startToEnd) {
            AppFeedback.medium();
          }
        }
      },
      confirmDismiss: (direction) async {
        _deleteHapticFired = false;
        if (direction == DismissDirection.startToEnd) {
          _toggle();
          return false; // toggled, the row stays
        }
        return await widget.onDelete(todo);
      },
      background: _SwipeBackground(done: true, label: todo.completed ? 'Reopen' : 'Done'),
      secondaryBackground: const _SwipeBackground(done: false, label: 'Delete'),
      child: ColoredBox(color: Stv.ink, child: card),
    );
  }
}

/// The glare on an overdue row: a soft red band of light that sweeps across
/// left to right ([sweep]), then rests ([period] in total), so the row
/// catches the eye without flickering. Reduced motion: none.
class OverdueGlare extends StatefulWidget {
  const OverdueGlare({super.key});

  static const period = Duration(milliseconds: 3200);
  static const sweep = 0.4; // share of the period the band is moving

  /// Off in widget tests (an endless animation never settles); the glare
  /// test turns it on.
  static bool enabled = true;

  @override
  State<OverdueGlare> createState() => _OverdueGlareState();
}

class _OverdueGlareState extends State<OverdueGlare> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: OverdueGlare.period);

  bool get _on => OverdueGlare.enabled && !Motion.reduced(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_on) {
      if (!_t.isAnimating) _t.repeat();
    } else {
      _t.stop();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(key: const ValueKey('overdue-glare'), painter: _GlarePainter(_t)),
      ),
    );
  }
}

class _GlarePainter extends CustomPainter {
  _GlarePainter(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final p = t.value / OverdueGlare.sweep;
    if (p >= 1) return; // resting
    final x = Motion.easeOut.transform(p) * (size.width + 240) - 120;
    final band = Rect.fromLTWH(x - 120, 0, 240, size.height);
    final shader = LinearGradient(
      begin: const Alignment(-1, -0.3),
      end: const Alignment(1, 0.3),
      colors: [
        Stv.signal.withValues(alpha: 0),
        Stv.signal.withValues(alpha: 0.10),
        Colors.white.withValues(alpha: 0.10),
        Stv.signal.withValues(alpha: 0.10),
        Stv.signal.withValues(alpha: 0),
      ],
      stops: const [0, 0.38, 0.5, 0.62, 1],
    ).createShader(band);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_GlarePainter old) => false;
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({required this.done, required this.label});
  final bool done;
  final String label;

  @override
  Widget build(BuildContext context) {
    final children = [
      StvIcon(done ? StvGlyph.check : StvGlyph.trash, size: 22, color: Stv.ink, strokeWidth: done ? 2.2 : 2),
      const SizedBox(width: 10),
      Caps(label, size: 13, color: Stv.ink),
    ];
    return Container(
      color: done ? Stv.paper : Stv.signal,
      padding: const EdgeInsets.symmetric(horizontal: Stv.x),
      alignment: done ? Alignment.centerLeft : Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: done ? children : children.reversed.toList(),
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.todo,
    required this.badges,
    required this.multiSelectMode,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
    required this.onToggle,
  });

  final Todo todo;
  final Set<AttachmentBadgeType> badges;
  final bool multiSelectMode;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final overdue = todo.isOverdue;
    final done = todo.completed;
    final metaColor = overdue ? Stv.signal : (done ? Stv.grey500 : Stv.grey300);
    // Only reminders the user set (the implicit at-due one stays quiet).
    final reminders = todo.completed || todo.due == null ? 0 : todo.reminders.length;
    final fill = multiSelectMode && isSelected ? Stv.selected : (overdue ? Stv.signalTint : Colors.transparent);

    final body = Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            todo.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Stv.sansStyle(
              16,
              color: done ? Stv.grey500 : Stv.paper,
              decoration: done ? TextDecoration.lineThrough : null,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            children: [
              Text(taskMetaLine(todo, now), style: Stv.monoStyle(12, color: metaColor, ls: 4)),
              if (reminders > 0) TaskReminderBadge(count: reminders, color: metaColor),
            ],
          ),
          if (badges.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in AttachmentBadgeType.values)
                  if (badges.contains(t)) TaskAttachmentBadge(type: t, dim: done),
              ],
            ),
          ],
        ],
      ),
    );

    return Semantics(
      selected: multiSelectMode ? isSelected : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress == null
            ? null
            : () {
                AppFeedback.medium();
                onLongPress!();
              },
        child: PressFeedback(
          enabled: onTap != null,
          child: AnimatedContainer(
            duration: Motion.press,
            curve: Motion.easeOut,
            color: fill,
            child: Stack(
              children: [
                if (overdue)
                  const Positioned(left: 0, top: 0, bottom: 0, width: 3, child: ColoredBox(color: Stv.signal)),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(width: Stv.x - 13),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: multiSelectMode
                          ? SizedBox.square(dimension: 48, child: Center(child: SelectMark(selected: isSelected)))
                          : StvCheckbox(
                              done: done,
                              onTap: onToggle,
                              tooltip: done ? 'Mark as not done' : 'Mark as done',
                            ),
                    ),
                    const SizedBox(width: 3),
                    Expanded(child: body),
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: SizedBox(
                        height: 20,
                        child: Align(
                          alignment: Alignment.topRight,
                          child: TaskPriorityBadge(priority: todo.priority, isOverdue: overdue),
                        ),
                      ),
                    ),
                    const SizedBox(width: Stv.x),
                  ],
                ),
                const Positioned(left: 0, right: 0, bottom: 0, child: Hairline()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

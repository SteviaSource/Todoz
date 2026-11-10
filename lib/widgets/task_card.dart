import 'package:flutter/material.dart';

import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../services/vault_backend.dart';
import 'link_preview.dart';
import 'task_badges.dart';

/// Returns the set of attachment badge types present for a todo.
Set<AttachmentBadgeType> getAttachmentBadgeTypes(
  Todo todo,
  List<String> attachmentFiles,
) {
  final types = <AttachmentBadgeType>{};
  // Check for links in the body text
  if (extractUrls(todo.body).isNotEmpty) {
    types.add(AttachmentBadgeType.link);
  }
  // Check attachment file types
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

/// One task row, styled after the design's task_list cards.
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
  // Multi-select
  final bool multiSelectMode;
  final bool isSelected;
  final VoidCallback? onLongPress;
  final VoidCallback? onToggleSelection;

  @override
  State<TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<TaskCard> with TickerProviderStateMixin {
  Set<AttachmentBadgeType> _badgeTypes = const {};
  bool _deleteHapticFired = false;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    // Shimmer sweep: moves a red glow across the card every 2 seconds
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _pulseAnim = Tween<double>(begin: -2.0, end: 4.0).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
    if (widget.todo.isOverdue) {
      _pulseCtrl.repeat();
    }
    _loadAttachmentTypes();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAttachmentTypes() async {
    final backend = widget.backend;
    if (backend == null) return;
    try {
      final files = await backend.listAttachments(widget.todo.id);
      if (mounted) {
        setState(() {
          _badgeTypes = getAttachmentBadgeTypes(widget.todo, files);
        });
      }
    } catch (_) {
      // Ignore errors — badges are optional
    }
  }

  @override
  void didUpdateWidget(TaskCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasOverdue = oldWidget.todo.isOverdue;
    final isOverdue = widget.todo.isOverdue;
    if (isOverdue && !wasOverdue) {
      _pulseCtrl.repeat();
    } else if (!isOverdue && wasOverdue) {
      _pulseCtrl.stop();
    }
    if (oldWidget.todo.id != widget.todo.id) {
      _badgeTypes = const {};
      _loadAttachmentTypes();
    }
  }

  /// Card layout for multi-select mode (no swipe actions).
  Widget _buildMultiSelectCard(
    Todo todo,
    bool isToday,
    ColorScheme scheme,
    BuildContext context,
  ) {
    final overdue = todo.isOverdue;
    final card = _buildMultiSelectCardContent(todo, isToday, scheme, context);
    final bg = todo.completed
        ? scheme.surfaceContainerHighest
        : overdue
            ? const Color(0xFFFF8A80).withValues(alpha: 0.15)
            : scheme.primaryContainer.withValues(alpha: 0.15);
    if (overdue) {
      return AnimatedBuilder(
        animation: _pulseAnim,
        builder: (context, child) {
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: child,
              ),
              // Shimmer overlay (ignorePointer so taps reach the InkWell below)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          const Color(0x00FF8A80),
                          const Color(0x00FF8A80),
                          const Color(0x1AFF8A80),
                          const Color(0x33FF8A80),
                          const Color(0x1AFF8A80),
                          const Color(0x00FF8A80),
                          const Color(0x00FF8A80),
                        ],
                        stops: const [0.0, 0.35, 0.45, 0.5, 0.55, 0.65, 1.0],
                        transform: _SlidingGradientTransform(offset: _pulseAnim.value),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
        child: card,
      );
    }
    // Non-overdue: same container, no shimmer
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: card,
    );
  }

  /// Inner content of multi-select card (without decoration wrapper).
  Widget _buildMultiSelectCardContent(
    Todo todo,
    bool isToday,
    ColorScheme scheme,
    BuildContext context,
  ) {
    return InkWell(
      onTap: widget.onToggleSelection,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: EdgeInsets.zero,
        padding: EdgeInsets.zero,
        decoration: BoxDecoration(
          color: widget.isSelected
              ? scheme.primaryContainer.withValues(alpha: 0.3)
              : todo.completed
                  ? scheme.surfaceContainerHighest
                  : scheme.primaryContainer.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            // Selection checkbox
            IconButton(
              onPressed: widget.onToggleSelection,
              icon: widget.isSelected
                  ? Icon(Icons.check_circle, color: scheme.primary, size: 28)
                  : Icon(
                      Icons.radio_button_unchecked,
                      color: scheme.outline,
                      size: 28,
                    ),
              visualDensity: VisualDensity.compact,
              tooltip: widget.isSelected ? 'Deselect' : 'Select',
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (todo.reminders.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: TaskReminderBadge(count: todo.reminders.length),
                        ),
                      Text(
                        todo.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: todo.completed ? scheme.outline : scheme.onSurface,
                          decoration:
                              todo.completed ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ],
                  ),
                  if (todo.body.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      todo.body.trim().split('\n').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (todo.due != null)
                        TaskDueChip(
                          todo: todo,
                          now: DateTime.now(),
                          hot: isToday ||
                              (todo.due!.isBefore(
                                      DateTime(
                                          DateTime.now().year,
                                          DateTime.now().month,
                                          DateTime.now().day)) &&
                                  !todo.completed),
                        ),
                      if (todo.category.isNotEmpty)
                        TaskInfoChip(label: todo.category),
                      TaskPriorityBadge(priority: todo.priority, isOverdue: todo.isOverdue),
                      ..._badgeTypes.map((type) => TaskAttachmentBadge(type: type)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todo = widget.todo;
    final isToday = todo.due != null &&
        DateTime(now.year, now.month, now.day) ==
            DateTime(todo.due!.year, todo.due!.month, todo.due!.day);
    final scheme = Theme.of(context).colorScheme;

    // In multi-select mode, skip Dismissible (swipe actions disabled)
    if (widget.multiSelectMode) {
      return _buildMultiSelectCard(todo, isToday, scheme, context);
    }

    return Dismissible(
      key: ValueKey('todo-${todo.id}'),
      direction: DismissDirection.horizontal,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.2,
        DismissDirection.endToStart: 0.2,
      },
      onUpdate: (details) {
        // Trigger haptics when dismiss threshold is reached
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
          widget.onToggle();
          return false; // Don't remove from tree, just toggle completed
        } else {
          // Delete: show confirmation and delete before removing from tree
          return await widget.onDelete(todo);
        }
      },
      onDismissed: (direction) {
        // Called after confirmDismiss returns true — the item is already deleted
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(
          todo.completed ? Icons.radio_button_unchecked : Icons.check_circle,
          color: Colors.white,
          size: 24,
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: const Color(0x33FF5959),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.redAccent),
      ),
      child: _buildNormalCardChild(todo, scheme, context),
    );
  }

  /// Builds the normal card InkWell, wrapped in AnimatedBuilder when overdue.
  Widget _buildNormalCardChild(Todo todo, ColorScheme scheme, BuildContext context) {
    final overdue = todo.isOverdue;
    final child = _buildNormalCardInner(todo, scheme, context);
    final bg = todo.completed
        ? scheme.surfaceContainerHighest
        : overdue
            ? const Color(0xFFFF8A80).withValues(alpha: 0.15)
            : scheme.primaryContainer.withValues(alpha: 0.15);
    if (overdue) {
      return AnimatedBuilder(
        animation: _pulseAnim,
        builder: (context, _) {
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: child,
              ),
              // Shimmer overlay (ignorePointer so taps reach the InkWell below)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          const Color(0x00FF8A80),
                          const Color(0x00FF8A80),
                          const Color(0x1AFF8A80),
                          const Color(0x33FF8A80),
                          const Color(0x1AFF8A80),
                          const Color(0x00FF8A80),
                          const Color(0x00FF8A80),
                        ],
                        stops: const [0.0, 0.35, 0.45, 0.5, 0.55, 0.65, 1.0],
                        transform: _SlidingGradientTransform(offset: _pulseAnim.value),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    }
    // Non-overdue: same container, no shimmer
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }

  /// Inner content of normal card (InkWell with zero-margin Container).
  Widget _buildNormalCardInner(Todo todo, ColorScheme scheme, BuildContext context) {
    final now = DateTime.now();
    final isToday = todo.due != null &&
        DateTime(now.year, now.month, now.day) ==
            DateTime(todo.due!.year, todo.due!.month, todo.due!.day);
    return InkWell(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: EdgeInsets.zero,
        padding: EdgeInsets.zero,
        child: Row(
          children: [
            IconButton(
              onPressed: () {
                AppFeedback.medium();
                widget.onToggle();
              },
              icon: todo.completed
                  ? Icon(Icons.check_circle, color: scheme.primary, size: 28)
                  : Icon(Icons.radio_button_unchecked, color: scheme.outline, size: 28),
              visualDensity: VisualDensity.compact,
              tooltip: todo.completed ? 'Mark as not done' : 'Mark as done',
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (todo.reminders.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: TaskReminderBadge(count: todo.reminders.length),
                        ),
                      Text(
                        todo.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: todo.completed ? scheme.outline : scheme.onSurface,
                          decoration: todo.completed ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ],
                  ),
                  if (todo.body.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      todo.body.trim().split('\n').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (todo.due != null)
                        TaskDueChip(
                          todo: todo,
                          now: now,
                          hot: isToday ||
                              (todo.due!.isBefore(
                                      DateTime(now.year, now.month, now.day)) &&
                                  !todo.completed),
                        ),
                      if (todo.category.isNotEmpty)
                        TaskInfoChip(label: todo.category),
                      TaskPriorityBadge(priority: todo.priority, isOverdue: todo.isOverdue),
                      ..._badgeTypes.map((type) => TaskAttachmentBadge(type: type)),
                    ],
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

/// Gradient transform that slides a linear gradient horizontally.
class _SlidingGradientTransform extends GradientTransform {
  final double offset;

  const _SlidingGradientTransform({required this.offset});

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(offset * (bounds.width + 200), 0, 0);
  }
}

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
  final VoidCallback onDelete;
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

class _TaskCardState extends State<TaskCard> {
  Set<AttachmentBadgeType> _badgeTypes = const {};
  bool _deleteHapticFired = false;

  @override
  void initState() {
    super.initState();
    _loadAttachmentTypes();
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
    return InkWell(
      onTap: widget.onToggleSelection,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: widget.isSelected
              ? scheme.primaryContainer.withValues(alpha: 0.3)
              : todo.completed
                  ? scheme.surfaceContainerHighest
                  : scheme.primaryContainer.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
          border: widget.isSelected
              ? Border.all(color: scheme.primary, width: 1.5)
              : null,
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
                      TaskPriorityBadge(priority: todo.priority),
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
        if (direction == DismissDirection.startToEnd) {
          widget.onToggle();
          return false; // Don't remove from tree, just toggle completed
        } else {
          return true; // Let onDelete handle confirmation / removal
        }
      },
      onDismissed: (direction) {
        _deleteHapticFired = false;
        if (direction == DismissDirection.endToStart) {
          widget.onDelete();
        }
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
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: todo.completed ? scheme.surfaceContainerHighest : scheme.primaryContainer.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: () {
                  AppFeedback.medium();
                  widget.onToggle();
                },
                icon: todo.completed
                    ? Icon(Icons.check_circle,
                        color: scheme.primary, size: 28)
                    : Icon(Icons.radio_button_unchecked,
                        color: scheme.outline, size: 28),
                visualDensity: VisualDensity.compact,
                tooltip: todo.completed ? 'Mark as not done' : 'Mark as done',
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                        TaskPriorityBadge(priority: todo.priority),
                        ..._badgeTypes.map((type) => TaskAttachmentBadge(type: type)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

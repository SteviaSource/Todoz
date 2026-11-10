import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/todo.dart';

/// Attachment badge types that appear on task cards.
enum AttachmentBadgeType {
  link(Icons.link, Colors.amber, 'Link'),
  pdf(Icons.picture_as_pdf, Colors.redAccent, 'PDF'),
  image(Icons.image, Colors.tealAccent, 'Image');

  const AttachmentBadgeType(this.icon, this.color, this.label);
  final IconData icon;
  final Color color;
  final String label;
}

/// Colored badge pill for a task's priority level.
class TaskPriorityBadge extends StatelessWidget {
  const TaskPriorityBadge({super.key, required this.priority});

  final TodoPriority priority;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: priority.badgeColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        priority.label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: priority.badgeTextColor,
        ),
      ),
    );
  }
}

/// Neutral small chip used for legacy free-text categories.
class TaskInfoChip extends StatelessWidget {
  const TaskInfoChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Small icon badge for an attachment type on a task card.
class TaskAttachmentBadge extends StatelessWidget {
  const TaskAttachmentBadge({super.key, required this.type});

  final AttachmentBadgeType type;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: type.color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: type.color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(type.icon, size: 12, color: type.color),
          const SizedBox(width: 3),
          Text(
            type.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: type.color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Due-date chip; shows a time-of-day suffix when the due date has one.
class TaskDueChip extends StatelessWidget {
  const TaskDueChip({
    super.key,
    required this.todo,
    required this.now,
    required this.hot,
  });

  final Todo todo;
  final DateTime now;
  final bool hot;

  static String dueLabel(DateTime d, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(d.year, d.month, d.day);
    final diff = due.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    if (diff < 0) return '${-diff}d overdue';
    return DateFormat('MMM d').format(d);
  }

  String get label {
    final d = todo.due!;
    final isDateOnly = d.hour == 0 && d.minute == 0 && d.second == 0 && d.millisecond == 0;
    if (isDateOnly) return dueLabel(d, now);
    return '${dueLabel(d, now)} · ${DateFormat('h:mm a').format(d)}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: hot ? scheme.secondary : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: hot ? scheme.secondary : scheme.outlineVariant),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: hot ? scheme.onSecondary : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

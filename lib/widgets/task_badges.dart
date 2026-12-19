import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/todo.dart';
import 'stv.dart';

/// Attachment badge types that appear on task rows (outlined pill tags,
/// each in its own colour: link amber, PDF red, image teal).
enum AttachmentBadgeType {
  link(StvGlyph.link, 'Link', Color(0xFFFFC107)),
  pdf(StvGlyph.doc, 'PDF', Color(0xFFFF5252)),
  image(StvGlyph.image, 'Img', Color(0xFF64FFDA));

  const AttachmentBadgeType(this.glyph, this.label, this.color);
  final StvGlyph glyph;
  final String label;
  final Color color;
}

/// Priority as data, in the priority's colour: TODAY = filled red tag,
/// high/medium/low = 3/2/1 filled cells in orange/amber/blue, none =
/// nothing. Overdue is told by the meta line and the red row, not by the
/// priority mark.
class TaskPriorityBadge extends StatelessWidget {
  const TaskPriorityBadge({super.key, required this.priority, this.isOverdue = false});

  final TodoPriority priority;
  final bool isOverdue;

  @override
  Widget build(BuildContext context) => PriorityCells(priority: priority, colored: true);
}

/// Neutral pill tag for legacy free-text categories.
class TaskInfoChip extends StatelessWidget {
  const TaskInfoChip({super.key, required this.label, this.glyph});

  final String label;
  final StvGlyph? glyph;

  @override
  Widget build(BuildContext context) => StvTag(label, glyph: glyph);
}

/// Pill tag for an attachment type (LINK · PDF · IMG) in the type's colour;
/// a done task's tags are grey.
class TaskAttachmentBadge extends StatelessWidget {
  const TaskAttachmentBadge({super.key, required this.type, this.dim = false});

  final AttachmentBadgeType type;
  final bool dim;

  @override
  Widget build(BuildContext context) => dim
      ? StvTag(type.label, glyph: type.glyph, color: Stv.grey500, height: 20)
      : StvTag(
          type.label,
          glyph: type.glyph,
          color: type.color,
          stroke: type.color.withValues(alpha: 0.55),
          fill: type.color.withValues(alpha: 0.08),
          height: 20,
        );
}

/// Bell + reminder count, in the meta colour.
class TaskReminderBadge extends StatelessWidget {
  const TaskReminderBadge({super.key, required this.count, this.color = Stv.grey300});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$count reminder${count == 1 ? '' : 's'}',
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StvIcon(StvGlyph.bell, size: 13, color: color, strokeWidth: 1.5),
            const SizedBox(width: 4),
            Text('$count', style: Stv.monoStyle(12, color: color)),
          ],
        ),
      );
}

/// Due date in Hack caps ("TODAY · 9:30 AM"). Overdue = signal red.
class TaskDueChip extends StatelessWidget {
  const TaskDueChip({super.key, required this.todo, required this.now, required this.hot});

  final Todo todo;
  final DateTime now;
  final bool hot;

  /// Today / Tomorrow / Yesterday, else `MMM d`.
  static String dueLabel(DateTime d, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(d.year, d.month, d.day);
    final diff = due.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    return DateFormat('MMM d').format(d);
  }

  static bool hasTime(DateTime d) => !(d.hour == 0 && d.minute == 0 && d.second == 0 && d.millisecond == 0);

  String get label {
    final d = todo.due!;
    if (!hasTime(d)) return dueLabel(d, now);
    return '${dueLabel(d, now)} · ${DateFormat('h:mm a').format(d)}';
  }

  bool get isOverdue => todo.isOverdue;

  @override
  Widget build(BuildContext context) => Text(
        Stv.caps(label),
        style: Stv.monoStyle(12, color: isOverdue ? Stv.signal : (hot ? Stv.paper : Stv.grey300), ls: 4),
      );
}

/// The Hack meta line under a task title (design frame 05):
/// `OVERDUE · YESTERDAY 6:00 PM`, `TODAY · 10:00 AM`, `FRI, DEC 19`,
/// `NO DUE DATE`, `DEC 12 · DONE`; a legacy free-text category is appended.
String taskMetaLine(Todo todo, DateTime now) {
  final parts = <String>[];
  final d = todo.due;
  if (todo.completed) {
    if (d != null) parts.add(DateFormat('MMM d').format(d));
    parts.add('Done');
  } else if (d == null) {
    parts.add('No due date');
  } else {
    final today = DateTime(now.year, now.month, now.day);
    final diff = DateTime(d.year, d.month, d.day).difference(today).inDays;
    final day = diff.abs() <= 1 ? TaskDueChip.dueLabel(d, now) : DateFormat('EEE, MMM d').format(d);
    final time = TaskDueChip.hasTime(d) ? DateFormat('h:mm a').format(d) : null;
    if (todo.isOverdue) {
      parts.add('Overdue');
      parts.add(time == null ? day : '$day $time');
    } else {
      parts.add(day);
      if (time != null) parts.add(time);
    }
  }
  if (todo.category.isNotEmpty) parts.add(todo.category);
  return Stv.caps(parts.join(' · '));
}

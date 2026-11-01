import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../dialogs/create_task_sheet.dart';
import '../models/todo.dart';
import '../services/vault_repository.dart';
import '../theme/app_theme.dart';
import 'task_badges.dart';

/// Full task detail bottom sheet: badges, due date/time, notes and quick
/// actions (edit / complete / delete).
Future<void> showTaskDetailSheet(
  BuildContext context,
  VaultRepository repo,
  Todo todo,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => TaskDetailSheet(repo: repo, todo: todo),
  );
}

class TaskDetailSheet extends StatefulWidget {
  const TaskDetailSheet({super.key, required this.repo, required this.todo});

  final VaultRepository repo;
  final Todo todo;

  @override
  State<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends State<TaskDetailSheet> {
  String get _dueText {
    final todo = widget.todo;
    final d = todo.due;
    if (d == null) return 'No due date';
    final isDateOnly =
        d.hour == 0 && d.minute == 0 && d.second == 0 && d.millisecond == 0;
    final label = TaskDueChip.dueLabel(d, DateTime.now());
    final time = isDateOnly ? null : DateFormat('h:mm a').format(d);
    if (time == null) return 'Due: $label';
    return 'Due: $label · $time';
  }

  Future<void> _toggle() async {
    await widget.repo.toggle(widget.todo);
  }

  Future<void> _delete() async {
    await widget.repo.delete(widget.todo);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _edit() async {
    if (!mounted) return;
    await showCreateTaskSheet(context, widget.repo, todo: widget.todo);
  }

  @override
  Widget build(BuildContext context) {
    final todo = widget.todo;
    final now = DateTime.now();
    final hot = todo.due != null &&
        !todo.completed &&
        (todo.due!.isBefore(DateTime(now.year, now.month, now.day)) ||
            todo.due!.isAtSameMomentAs(DateTime(now.year, now.month, now.day)));

    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              todo.title,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: todo.completed ? AppColors.muted : AppColors.text,
                decoration:
                    todo.completed ? TextDecoration.lineThrough : null,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                TaskPriorityBadge(priority: todo.priority),
                if (todo.category.isNotEmpty) TaskInfoChip(label: todo.category),
                if (todo.due != null) TaskDueChip(todo: todo, now: now, hot: hot),
              ],
            ),
            const SizedBox(height: 16),
            if (todo.due != null) ...[
              Row(
                children: [
                  const Icon(Icons.schedule, size: 18, color: AppColors.accent),
                  const SizedBox(width: 8),
                  Text(
                    _dueText,
                    style: const TextStyle(fontSize: 14, color: AppColors.text),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            if (todo.body.trim().isNotEmpty) ...[
              Text(
                'Notes',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSoft,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                todo.body,
                style: const TextStyle(fontSize: 14, color: AppColors.text),
              ),
              const SizedBox(height: 16),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  onPressed: _edit,
                  icon: const Icon(Icons.edit_outlined, size: 22, color: AppColors.textSoft),
                  tooltip: 'Edit task',
                ),
                IconButton(
                  onPressed: _toggle,
                  icon: Icon(
                    todo.completed
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 26,
                    color: AppColors.primary,
                  ),
                  tooltip: todo.completed ? 'Mark as not done' : 'Mark as done',
                ),
                IconButton(
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline, size: 22, color: Colors.redAccent),
                  tooltip: 'Delete task',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

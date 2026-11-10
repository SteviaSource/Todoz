import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../dialogs/create_task_sheet.dart';
import '../dialogs/notes_editor_dialog.dart';
import '../models/todo.dart';
import '../services/vault_repository.dart';
import 'attachment_widget.dart';
import 'link_preview.dart';
import 'markdown_body.dart';
import 'task_badges.dart';

/// Shows the task detail in a fullscreen dialog for easier reading and
/// interaction, especially on small screens.
Future<void> showTaskDetailFullscreen(
  BuildContext context,
  VaultRepository repo,
  Todo todo,
) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    fullscreenDialog: true,
    builder: (ctx) => _TaskDetailFullscreenDialog(repo: repo, todo: todo),
  );
}

class _TaskDetailFullscreenDialog extends StatefulWidget {
  const _TaskDetailFullscreenDialog({required this.repo, required this.todo});

  final VaultRepository repo;
  final Todo todo;

  @override
  State<_TaskDetailFullscreenDialog> createState() =>
      _TaskDetailFullscreenDialogState();
}

class _TaskDetailFullscreenDialogState
    extends State<_TaskDetailFullscreenDialog> {
  String get _dueText {
    final d = widget.todo.due;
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
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  Future<void> _edit() async {
    if (!mounted) return;
    await showCreateTaskSheet(context, widget.repo, todo: widget.todo);
  }

  Future<void> _notes() async {
    if (!mounted) return;
    await showNotesEditor(
      context,
      initialText: widget.todo.body,
      todo: widget.todo,
      repo: widget.repo,
      onSave: (text) async {
        if (mounted) {
          await widget.repo.save(widget.todo.copyWith(body: text));
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final todo = widget.todo;
    final now = DateTime.now();
    final hot = todo.due != null &&
        !todo.completed &&
        (todo.due!.isBefore(DateTime(now.year, now.month, now.day)) ||
            todo.due!.isAtSameMomentAs(DateTime(now.year, now.month, now.day)));

    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      backgroundColor: scheme.surface,
      insetPadding: const EdgeInsets.all(0),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header bar with close button
            Row(
              children: [
                Text(
                  'Task Details',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.outline,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, size: 20),
                  label: const Text('Close'),
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            const SizedBox(height: 12),
            // Title
            Text(
              todo.title,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: todo.completed ? scheme.outline : scheme.onSurface,
                decoration:
                    todo.completed ? TextDecoration.lineThrough : null,
              ),
            ),
            const SizedBox(height: 10),
            // Badges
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
            // Due date detail
            if (todo.due != null) ...[
              Row(
                children: [
                  Icon(Icons.schedule, size: 18, color: scheme.secondary),
                  const SizedBox(width: 8),
                  Text(
                    _dueText,
                    style: TextStyle(fontSize: 14, color: scheme.onSurface),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            // Links extracted from notes
            LinkPreviews(text: todo.body),
            if (todo.body.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Notes',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    onPressed: _notes,
                    icon: Icon(Icons.edit, size: 18, color: scheme.onSurfaceVariant),
                    tooltip: 'Edit notes',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              MarkdownBody(text: todo.body),
              const SizedBox(height: 16),
            ],
            // Attachments
            AttachmentsList(todoId: todo.id, backend: widget.repo.backend),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  onPressed: _edit,
                  icon: Icon(Icons.edit_outlined, size: 22, color: scheme.onSurfaceVariant),
                  tooltip: 'Edit task',
                ),
                IconButton(
                  onPressed: _toggle,
                  icon: Icon(
                    todo.completed
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 26,
                    color: scheme.primary,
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
    backgroundColor: Theme.of(context).colorScheme.surface,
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

  Future<void> _notes() async {
    if (!mounted) return;
    await showNotesEditor(
      context,
      initialText: widget.todo.body,
      todo: widget.todo,
      repo: widget.repo,
      onSave: (text) async {
        if (mounted) {
          await widget.repo.save(widget.todo.copyWith(body: text));
        }
      },
    );
  }

  void _onDragEnd(DragEndDetails details) {
    // If the user swiped up fast enough, expand to fullscreen
    if (details.velocity.pixelsPerSecond.dy < -300) {
      if (!mounted) return;
      Navigator.of(context).pop();
      showTaskDetailFullscreen(context, widget.repo, widget.todo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final todo = widget.todo;
    final now = DateTime.now();
    final hot = todo.due != null &&
        !todo.completed &&
        (todo.due!.isBefore(DateTime(now.year, now.month, now.day)) ||
            todo.due!.isAtSameMomentAs(DateTime(now.year, now.month, now.day)));

    return GestureDetector(
      onVerticalDragEnd: _onDragEnd,
      child: Padding(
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
                    color: scheme.outlineVariant,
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
                  color: todo.completed ? scheme.outline : scheme.onSurface,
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
                    Icon(Icons.schedule, size: 18, color: scheme.secondary),
                    const SizedBox(width: 8),
                    Text(
                      _dueText,
                      style: TextStyle(fontSize: 14, color: scheme.onSurface),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              // Links extracted from notes
              LinkPreviews(text: todo.body),
              if (todo.body.trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Notes',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    IconButton(
                      onPressed: _notes,
                      icon: Icon(Icons.edit, size: 18, color: scheme.onSurfaceVariant),
                      tooltip: 'Edit notes',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                MarkdownBody(text: todo.body),
                const SizedBox(height: 16),
              ],
              // Attachments
              AttachmentsList(todoId: todo.id, backend: widget.repo.backend),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: _edit,
                    icon: Icon(Icons.edit_outlined, size: 22, color: scheme.onSurfaceVariant),
                    tooltip: 'Edit task',
                  ),
                  IconButton(
                    onPressed: _toggle,
                    icon: Icon(
                      todo.completed
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 26,
                      color: scheme.primary,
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
      ),
    );
  }
}

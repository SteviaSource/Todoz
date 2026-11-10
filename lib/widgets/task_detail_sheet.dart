import 'package:file_picker/file_picker.dart';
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
    useRootNavigator: true,
    builder: (ctx) => _TaskDetailFullscreenWrapper(
      child: _TaskDetailFullscreenDialog(repo: repo, todo: todo),
    ),
  );
}

/// Rounds the top corners and adds swipe-down-to-close.
class _TaskDetailFullscreenWrapper extends StatefulWidget {
  const _TaskDetailFullscreenWrapper({required this.child});
  final Widget child;

  @override
  State<_TaskDetailFullscreenWrapper> createState() => _TaskDetailFullscreenWrapperState();
}

class _TaskDetailFullscreenWrapperState extends State<_TaskDetailFullscreenWrapper> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        top: true,
        child: GestureDetector(
          onVerticalDragEnd: (details) {
            if (details.primaryVelocity != null && details.primaryVelocity! > 300) {
              Navigator.of(context).pop();
            }
          },
          child: Container(
            alignment: Alignment.bottomCenter,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              child: Container(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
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

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task'),
        content: Text('Delete "${widget.todo.title}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Delete', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (confirmed != true) return;
    final t = widget.todo;
    // Capture ScaffoldMessenger before async gap — it's a stable instance, not a BuildContext
    // ignore: use_build_context_synchronously
    final homeMessenger = ScaffoldMessenger.of(Navigator.of(context, rootNavigator: true).context);
    await widget.repo.delete(t);
    if (!mounted) return;
    Navigator.of(context).pop();
    if (!mounted) return;
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? snackbarCtrl;
    snackbarCtrl = homeMessenger.showSnackBar(
      SnackBar(
        content: Text('Deleted "${t.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            snackbarCtrl?.close();
            homeMessenger.showSnackBar(
              const SnackBar(
                content: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Text('Restoring task...'),
                  ],
                ),
                duration: Duration(seconds: 5),
              ),
            );
            await widget.repo.save(t);
            await widget.repo.reload();
          },
        ),
      ),
    );
    Future.delayed(const Duration(seconds: 3), () {
      snackbarCtrl?.close();
    });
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

  Future<void> _attachFile() async {
    final todo = widget.todo;
    final repo = widget.repo;

    try {
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;

      for (final file in files) {
        final bytes = await file.readAsBytes();
        final fileName = file.name;
        await repo.backend.writeAttachment(
          id: todo.id,
          fileName: fileName,
          bytes: bytes,
        );
      }

      if (mounted) {
        await repo.reload();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${files.length} file${files.length > 1 ? 's' : ''} attached'),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to attach file: $e'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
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
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + viewInsets),
      child: Column(
        mainAxisSize: MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.center,
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Task Details',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                ],
              ),
            ),
          ),
          // Fixed action bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  onPressed: _attachFile,
                  icon: Icon(Icons.attach_file, size: 22, color: scheme.onSurfaceVariant),
                  tooltip: 'Attach file',
                ),
                IconButton(
                  onPressed: _edit,
                  icon: Icon(Icons.edit_outlined, size: 22, color: scheme.onSurfaceVariant),
                  tooltip: 'Edit task',
                ),
                IconButton(
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline, size: 22, color: Colors.redAccent),
                  tooltip: 'Delete task',
                ),
              ],
            ),
          ),
        ],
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
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    useRootNavigator: true,
    builder: (ctx) => _TaskDetailSheetWrapper(
      child: TaskDetailSheetAsPage(repo: repo, todo: todo),
    ),
  );
}

/// Rounds the top corners and adds swipe-down-to-close.
class _TaskDetailSheetWrapper extends StatefulWidget {
  const _TaskDetailSheetWrapper({required this.child});
  final Widget child;

  @override
  State<_TaskDetailSheetWrapper> createState() => _TaskDetailSheetWrapperState();
}

class _TaskDetailSheetWrapperState extends State<_TaskDetailSheetWrapper> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        top: true,
        child: GestureDetector(
          onVerticalDragEnd: (details) {
            if (details.primaryVelocity != null && details.primaryVelocity! > 300) {
              Navigator.of(context).pop();
            }
          },
          child: Container(
            alignment: Alignment.bottomCenter,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              child: Container(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TaskDetailSheetAsPage extends StatefulWidget {
  const TaskDetailSheetAsPage({super.key, required this.repo, required this.todo});

  final VaultRepository repo;
  final Todo todo;

  @override
  State<TaskDetailSheetAsPage> createState() => _TaskDetailSheetAsPageState();
}

class _TaskDetailSheetAsPageState extends State<TaskDetailSheetAsPage> {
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

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task'),
        content: Text('Delete "${widget.todo.title}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Delete', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (confirmed != true) return;
    final t = widget.todo;
    // Capture ScaffoldMessenger before async gap — it's a stable instance, not a BuildContext
    // ignore: use_build_context_synchronously
    final homeMessenger = ScaffoldMessenger.of(Navigator.of(context, rootNavigator: true).context);
    await widget.repo.delete(t);
    if (!mounted) return;
    Navigator.of(context).pop();
    if (!mounted) return;
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? snackbarCtrl;
    snackbarCtrl = homeMessenger.showSnackBar(
      SnackBar(
        content: Text('Deleted "${t.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            snackbarCtrl?.close();
            homeMessenger.showSnackBar(
              const SnackBar(
                content: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Text('Restoring task...'),
                  ],
                ),
                duration: Duration(seconds: 5),
              ),
            );
            await widget.repo.save(t);
            await widget.repo.reload();
          },
        ),
      ),
    );
    Future.delayed(const Duration(seconds: 3), () {
      snackbarCtrl?.close();
    });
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
    if (details.velocity.pixelsPerSecond.dy < -300) {
      if (!mounted) return;
      Navigator.of(context).pop();
      showTaskDetailFullscreen(context, widget.repo, widget.todo);
    }
  }

  Future<void> _attachFile() async {
    final todo = widget.todo;
    final repo = widget.repo;

    try {
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;

      for (final file in files) {
        final bytes = await file.readAsBytes();
        final fileName = file.name;
        await repo.backend.writeAttachment(
          id: todo.id,
          fileName: fileName,
          bytes: bytes,
        );
      }

      if (mounted) {
        await repo.reload();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${files.length} file${files.length > 1 ? 's' : ''} attached'),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to attach file: $e'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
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

    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    return GestureDetector(
      onVerticalDragEnd: _onDragEnd,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + viewInsets),
        child: Column(
          mainAxisSize: MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.center,
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Task Details',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                  ],
                ),
              ),
            ),
            // Fixed action bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: _attachFile,
                    icon: Icon(Icons.attach_file, size: 22, color: scheme.onSurfaceVariant),
                    tooltip: 'Attach file',
                  ),
                  IconButton(
                    onPressed: _edit,
                    icon: Icon(Icons.edit_outlined, size: 22, color: scheme.onSurfaceVariant),
                    tooltip: 'Edit task',
                  ),
                  IconButton(
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline, size: 22, color: Colors.redAccent),
                    tooltip: 'Delete task',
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

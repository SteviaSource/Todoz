import 'dart:async';
import 'dart:developer' as dev;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../dialogs/create_task_sheet.dart';
import '../services/app_feedback.dart';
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

  String _formatReminders(List<int> reminders) {
    if (reminders.isEmpty) return '';
    final labels = reminders.map((m) {
      if (m == 60) return '1h';
      if (m >= 60) return '${m ~/ 60}h';
      return '${m}m';
    }).toList();
    return 'Reminders: ${labels.join(', ')} before';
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
          onPressed: () {
            snackbarCtrl?.close();
            final heartbeatTimer = _startHeartbeatPulse();
            homeMessenger.showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    _HeartPulseAnimation(),
                    const SizedBox(width: 12),
                    const Text('Restoring task...'),
                  ],
                ),
                duration: const Duration(seconds: 5),
              ),
            );
            // Cancel heartbeat after the SnackBar duration so vibration matches the animation
            Future.delayed(const Duration(seconds: 5), () => heartbeatTimer?.cancel());
            // Run restore in the background so the UI stays responsive
            unawaited(
              Future.microtask(() async {
                await widget.repo.save(t);
                await widget.repo.reload();
              }),
            );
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

  Future<void> _copyNotes() async {
    await Clipboard.setData(ClipboardData(text: widget.todo.body));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Notes copied to clipboard'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _attachFile() async {
    final todo = widget.todo;
    final repo = widget.repo;

    try {
      dev.log('AttachFile: opening picker', name: 'AttachFile');
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;

      for (final file in files) {
        dev.log('AttachFile: reading ${file.name}', name: 'AttachFile');
        final bytes = await file.readAsBytes();
        final fileName = file.name;
        dev.log('AttachFile: writing to vault (id=${todo.id}, name=$fileName, bytes=${bytes.length})', name: 'AttachFile');
        await repo.backend.writeAttachment(
          id: todo.id,
          fileName: fileName,
          bytes: bytes,
        );
        dev.log('AttachFile: writeAttachment completed for $fileName', name: 'AttachFile');
      }

      dev.log('AttachFile: reloading repo', name: 'AttachFile');
      if (mounted) {
        await repo.reload();
        if (mounted) {
          dev.log('AttachFile: showing success toast', name: 'AttachFile');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${files.length} file${files.length > 1 ? 's' : ''} attached'),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e, st) {
      dev.log('AttachFile: error $e\n$st', name: 'AttachFile');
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

  /// Starts a repeating heartbeat vibration pattern synced to the
  /// [_HeartPulseAnimation] 1200ms cycle.
  Timer? _startHeartbeatPulse() {
    AppFeedback.heartbeat();
    return Timer.periodic(const Duration(milliseconds: 1200), (_) {
      AppFeedback.heartbeat();
    });
  }

  /// Look up the current todo from the repo by ID, falling back to the
  /// original widget.todo if not found.
  Todo get _currentTodo {
    return widget.repo.todos.where((t) => t.id == widget.todo.id).firstOrNull
        ?? widget.todo;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.repo,
      builder: (context, _) {
        final todo = _currentTodo;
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
                        // Reminders
                        if (todo.reminders.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(Icons.notifications_active_rounded, size: 18, color: scheme.secondary),
                              const SizedBox(width: 8),
                              Text(
                                _formatReminders(todo.reminders),
                                style: TextStyle(fontSize: 14, color: scheme.onSurface),
                              ),
                            ],
                          ),
                        ],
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
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: _copyNotes,
                                  icon: Icon(Icons.copy, size: 18, color: scheme.onSurfaceVariant),
                                  tooltip: 'Copy notes',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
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
                          ],
                        ),
                        const SizedBox(height: 6),
                        MarkdownBody(text: todo.body),
                        const SizedBox(height: 16),
                      ],
                      // Attachments
                      AttachmentsList(todoId: todo.id, backend: widget.repo.backend, repo: widget.repo),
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
      },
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
  /// Look up the current todo from the repo by ID, falling back to the
  /// original widget.todo if not found.
  Todo get _currentTodo {
    return widget.repo.todos.where((t) => t.id == widget.todo.id).firstOrNull
        ?? widget.todo;
  }

  String get _dueText {
    final todo = _currentTodo;
    final d = todo.due;
    if (d == null) return 'No due date';
    final isDateOnly =
        d.hour == 0 && d.minute == 0 && d.second == 0 && d.millisecond == 0;
    final label = TaskDueChip.dueLabel(d, DateTime.now());
    final time = isDateOnly ? null : DateFormat('h:mm a').format(d);
    if (time == null) return 'Due: $label';
    return 'Due: $label · $time';
  }

  String _formatReminders(List<int> reminders) {
    if (reminders.isEmpty) return '';
    final labels = reminders.map((m) {
      if (m == 60) return '1h';
      if (m >= 60) return '${m ~/ 60}h';
      return '${m}m';
    }).toList();
    return 'Reminders: ${labels.join(', ')} before';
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
          onPressed: () {
            snackbarCtrl?.close();
            final heartbeatTimer = _startHeartbeatPulse();
            homeMessenger.showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    _HeartPulseAnimation(),
                    const SizedBox(width: 12),
                    const Text('Restoring task...'),
                  ],
                ),
                duration: const Duration(seconds: 5),
              ),
            );
            // Cancel heartbeat after the SnackBar duration so vibration matches the animation
            Future.delayed(const Duration(seconds: 5), () => heartbeatTimer?.cancel());
            // Run restore in the background so the UI stays responsive
            unawaited(
              Future.microtask(() async {
                await widget.repo.save(t);
                await widget.repo.reload();
              }),
            );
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

  Future<void> _copyNotes() async {
    await Clipboard.setData(ClipboardData(text: widget.todo.body));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Notes copied to clipboard'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  /// Starts a repeating heartbeat vibration pattern synced to the
  /// [_HeartPulseAnimation] 1200ms cycle.
  Timer? _startHeartbeatPulse() {
    AppFeedback.heartbeat();
    return Timer.periodic(const Duration(milliseconds: 1200), (_) {
      AppFeedback.heartbeat();
    });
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
      dev.log('AttachFile: opening picker', name: 'AttachFile');
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;

      for (final file in files) {
        dev.log('AttachFile: reading ${file.name}', name: 'AttachFile');
        final bytes = await file.readAsBytes();
        final fileName = file.name;
        dev.log('AttachFile: writing to vault (id=${todo.id}, name=$fileName, bytes=${bytes.length})', name: 'AttachFile');
        await repo.backend.writeAttachment(
          id: todo.id,
          fileName: fileName,
          bytes: bytes,
        );
        dev.log('AttachFile: writeAttachment completed for $fileName', name: 'AttachFile');
      }

      dev.log('AttachFile: reloading repo', name: 'AttachFile');
      if (mounted) {
        await repo.reload();
        if (mounted) {
          dev.log('AttachFile: showing success toast', name: 'AttachFile');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${files.length} file${files.length > 1 ? 's' : ''} attached'),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e, st) {
      dev.log('AttachFile: error $e\n$st', name: 'AttachFile');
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
    return ListenableBuilder(
      listenable: widget.repo,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final todo = _currentTodo;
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
                          // Reminders
                          if (todo.reminders.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(Icons.notifications_active_rounded, size: 18, color: scheme.secondary),
                                const SizedBox(width: 8),
                                Text(
                                  _formatReminders(todo.reminders),
                                  style: TextStyle(fontSize: 14, color: scheme.onSurface),
                                ),
                              ],
                            ),
                          ],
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
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: _copyNotes,
                                    icon: Icon(Icons.copy, size: 18, color: scheme.onSurfaceVariant),
                                    tooltip: 'Copy notes',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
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
                            ],
                          ),
                          const SizedBox(height: 6),
                          MarkdownBody(text: todo.body),
                          const SizedBox(height: 16),
                        ],
                        // Attachments
                        AttachmentsList(todoId: todo.id, backend: widget.repo.backend, repo: widget.repo),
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
      },
    );
  }
}

/// A heart icon that pulses like a heartbeat while a task is being restored.
class _HeartPulseAnimation extends StatefulWidget {
  const _HeartPulseAnimation();

  @override
  State<_HeartPulseAnimation> createState() => _HeartPulseAnimationState();
}

class _HeartPulseAnimationState extends State<_HeartPulseAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        double scale;
        if (t < 0.15) {
          scale = 1.0 + 0.35 * _easeOutBack((t / 0.15).clamp(0, 1));
        } else if (t < 0.3) {
          scale = 1.0 + 0.2 * _easeOutBack(((t - 0.15) / 0.15).clamp(0, 1));
        } else {
          scale = 1.0;
        }
        return Transform.scale(
          scale: scale,
          child: Icon(
            Icons.favorite,
            color: scheme.primary,
            size: 22,
          ),
        );
      },
    );
  }

  double _easeOutBack(double t) {
    const c1 = 1.70158;
    const c3 = c1 + 1;
    return 1 + c3 * (t - 1) * (t - 1) * (t - 1) + c1 * (t - 1) * (t - 1);
  }
}

import 'dart:async';
import 'dart:developer' as dev;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../dialogs/create_task_sheet.dart';
import '../dialogs/notes_editor_dialog.dart';
import '../models/todo.dart';
import '../services/vault_repository.dart';
import 'attachment_widget.dart';
import 'link_preview.dart';
import 'markdown_body.dart';
import 'stv.dart';
import 'task_badges.dart';
import 'undo_delete.dart';

/// Task details as a sheet (design frame 08). A flick up opens the same
/// content fullscreen ([showTaskDetailFullscreen]).
Future<void> showTaskDetailSheet(BuildContext context, VaultRepository repo, Todo todo) {
  final nav = Navigator.of(context, rootNavigator: true);
  return showStvSheet<void>(
    context,
    fullHeight: true,
    topGap: 52,
    onFlingUp: () {
      nav.pop();
      showTaskDetailFullscreen(nav.context, repo, todo);
    },
    builder: (_) => TaskDetailSheetAsPage(repo: repo, todo: todo),
  );
}

/// Task details filling the whole screen below the status bar.
Future<void> showTaskDetailFullscreen(BuildContext context, VaultRepository repo, Todo todo) {
  return showStvSheet<void>(
    context,
    fullHeight: true,
    topGap: 0,
    builder: (_) => TaskDetailSheetAsPage(repo: repo, todo: todo),
  );
}

/// The details content: tags, title, due/reminders, links, notes,
/// attachments and the ATTACH · EDIT · DELETE bar.
class TaskDetailSheetAsPage extends StatefulWidget {
  const TaskDetailSheetAsPage({super.key, required this.repo, required this.todo});

  final VaultRepository repo;
  final Todo todo;

  @override
  State<TaskDetailSheetAsPage> createState() => _TaskDetailSheetAsPageState();
}

class _TaskDetailSheetAsPageState extends State<TaskDetailSheetAsPage> {
  /// The live todo from the repo (falls back to the one we were opened with).
  Todo get _currentTodo => widget.repo.todos.where((t) => t.id == widget.todo.id).firstOrNull ?? widget.todo;

  static String formatReminder(int m) {
    if (m == 0) return 'at due time';
    if (m < 60) return '${m}m';
    if (m % 60 == 0) return '${m ~/ 60}h';
    return '${m ~/ 60}h ${m % 60}m';
  }

  String _dueText(Todo todo) {
    final d = todo.due!;
    final label = TaskDueChip.dueLabel(d, DateTime.now());
    if (!TaskDueChip.hasTime(d)) return 'Due: $label';
    return 'Due: $label · ${DateFormat('h:mm a').format(d)}';
  }

  Future<void> _delete() async {
    final t = _currentTodo;
    final ok = await confirmDestructive(
      context,
      title: 'Delete task?',
      body: '“${t.title}” will be removed from your vault.',
    );
    if (!ok || !mounted) return;
    // Capture the messenger before the async gap — the sheet's context is
    // detached after pop.
    // ignore: use_build_context_synchronously
    final messenger = ScaffoldMessenger.of(Navigator.of(context, rootNavigator: true).context);
    await widget.repo.delete(t);
    if (!mounted) return;
    Navigator.of(context).pop();
    showUndoDelete(messenger, widget.repo, t);
  }

  Future<void> _edit() async {
    await showCreateTaskSheet(context, widget.repo, todo: _currentTodo);
  }

  Future<void> _notes() async {
    final todo = _currentTodo;
    await showNotesEditor(
      context,
      initialText: todo.body,
      todo: todo,
      repo: widget.repo,
      onSave: (text) async {
        if (mounted) await widget.repo.save(_currentTodo.copyWith(body: text));
      },
    );
  }

  Future<void> _copyNotes() async {
    await Clipboard.setData(ClipboardData(text: _currentTodo.body));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(stvSnackBar('Notes copied', duration: const Duration(seconds: 2)));
  }

  Future<void> _attachFile() async {
    final todo = _currentTodo;
    final repo = widget.repo;
    try {
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;
      for (final file in files) {
        final bytes = await file.readAsBytes();
        await repo.backend.writeAttachment(id: todo.id, fileName: file.name, bytes: bytes);
      }
      if (!mounted) return;
      await repo.reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        stvSnackBar('${files.length} file${files.length > 1 ? 's' : ''} attached', duration: const Duration(seconds: 2)),
      );
    } catch (e, st) {
      dev.log('AttachFile: error $e\n$st', name: 'AttachFile');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(stvSnackBar('Failed to attach file: $e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.repo,
      builder: (context, _) {
        final todo = _currentTodo;
        return StvSheetFrame(
          title: 'Task details',
          expand: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _head(todo),
                      const Seam(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Stv.x, 20, Stv.x, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (extractUrls(todo.body).isNotEmpty) ...[
                              LinkPreviews(text: todo.body),
                              const SizedBox(height: 14),
                            ],
                            FieldLabel(
                              'Notes',
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (todo.body.trim().isNotEmpty)
                                    _SmallAction(glyph: StvGlyph.copy, tooltip: 'Copy notes', onTap: _copyNotes),
                                  _SmallAction(glyph: StvGlyph.edit, tooltip: 'Edit notes', onTap: _notes),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (todo.body.trim().isEmpty)
                              Text('No notes yet', style: Stv.monoStyle(13, color: Stv.grey500))
                            else
                              MarkdownBody(text: todo.body),
                            AttachmentsList(todoId: todo.id, backend: widget.repo.backend, repo: widget.repo),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _ActionBar(onAttach: _attachFile, onEdit: _edit, onDelete: _delete),
            ],
          ),
        );
      },
    );
  }

  Widget _head(Todo todo) {
    final overdue = todo.isOverdue;
    final tags = <Widget>[
      if (overdue) const StvTag('Overdue', color: Stv.signal, stroke: Stv.signal),
      if (todo.priority == TodoPriority.today)
        const StvTag('Today', color: Stv.ink, stroke: Stv.paper, fill: Stv.paper)
      else if (todo.priority != TodoPriority.none)
        StvTag(todo.priority.name, color: Stv.grey300),
      StvTag(todo.space, glyph: StvGlyph.folder),
      if (todo.category.isNotEmpty) StvTag(todo.category),
      if (todo.completed) const StvTag('Done', glyph: StvGlyph.check),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(Stv.x, 20, Stv.x, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: tags),
          const SizedBox(height: 14),
          Text(
            todo.title,
            style: Stv.sansStyle(
              26,
              weight: FontWeight.w600,
              color: todo.completed ? Stv.grey500 : Stv.paper,
              decoration: todo.completed ? TextDecoration.lineThrough : null,
            ),
          ),
          if (todo.due != null) ...[
            const SizedBox(height: 14),
            _InfoLine(
              glyph: StvGlyph.clock,
              text: _dueText(todo),
              color: overdue ? Stv.signal : Stv.paper,
            ),
            if (todo.effectiveReminders.isNotEmpty)
              _InfoLine(
                glyph: StvGlyph.bell,
                text: todo.reminders.isEmpty
                    ? 'Reminder: at due time'
                    : 'Reminders: ${todo.reminders.map(formatReminder).join(', ')} before',
                color: Stv.grey300,
              ),
          ],
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.glyph, required this.text, required this.color});
  final StvGlyph glyph;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            StvIcon(glyph, size: 16, color: Stv.grey300),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: Stv.monoStyle(13, color: color))),
          ],
        ),
      );
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({required this.glyph, required this.tooltip, required this.onTap});
  final StvGlyph glyph;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: const Offset(12, -13),
        child: StvIconButton(glyph, tooltip: tooltip, size: 16, color: Stv.grey300, onPressed: onTap),
      );
}

/// Bottom bar: three equal cells split by seams — ATTACH · EDIT · DELETE.
class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.onAttach, required this.onEdit, required this.onDelete});
  final VoidCallback onAttach;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    Widget cell(StvGlyph g, String label, Color c, VoidCallback onTap) => Expanded(
          child: Tap(
            onTap: onTap,
            semanticLabel: label == 'Edit' ? 'Edit task' : (label == 'Delete' ? 'Delete task' : 'Attach file'),
            child: SizedBox(
              height: 62,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  StvIcon(g, size: 18, color: c),
                  const SizedBox(width: 8),
                  Caps(label, size: 12, color: c, bold: false),
                ],
              ),
            ),
          ),
        );
    return Material(
      color: Stv.sheet,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Seam(),
            Row(
              children: [
                cell(StvGlyph.clip, 'Attach', Stv.grey300, onAttach),
                const SizedBox(height: 62, child: Seam(vertical: true)),
                cell(StvGlyph.edit, 'Edit', Stv.paper, onEdit),
                const SizedBox(height: 62, child: Seam(vertical: true)),
                cell(StvGlyph.trash, 'Delete', Stv.signal, onDelete),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

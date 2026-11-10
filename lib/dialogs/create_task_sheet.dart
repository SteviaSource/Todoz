import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../services/vault_repository.dart';
import 'notes_editor_dialog.dart';

/// Bottom sheet for creating (or editing, when [todo] is given) a task:
/// title, notes, priority selector, due date + time, space.
Future<void> showCreateTaskSheet(
  BuildContext context,
  VaultRepository repo, {
  Todo? todo,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    useRootNavigator: true,
    builder: (ctx) => _CreateTaskSheetWrapper(
      child: _CreateTaskSheetPage(repo: repo, todo: todo),
    ),
  );
}

/// Rounds the top corners and adds swipe-down-to-close.
class _CreateTaskSheetWrapper extends StatefulWidget {
  const _CreateTaskSheetWrapper({required this.child});
  final Widget child;

  @override
  State<_CreateTaskSheetWrapper> createState() => _CreateTaskSheetWrapperState();
}

class _CreateTaskSheetWrapperState extends State<_CreateTaskSheetWrapper> {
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

class _CreateTaskSheetPage extends StatefulWidget {
  const _CreateTaskSheetPage({required this.repo, this.todo});

  final VaultRepository repo;
  final Todo? todo;

  @override
  State<_CreateTaskSheetPage> createState() => _CreateTaskSheetPageState();
}

class _CreateTaskSheetPageState extends State<_CreateTaskSheetPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _newSpaceCtrl = TextEditingController();
  DateTime? _due;
  bool _dueHasTime = false;
  TodoPriority _priority = TodoPriority.none;
  String _space = 'Private';
  bool _saving = false;
  bool _showNewSpaceInput = false;

  @override
  void initState() {
    super.initState();
    final todo = widget.todo;
    if (todo != null) {
      _titleCtrl.text = todo.title;
      _notesCtrl.text = todo.body;
      _priority = todo.priority;
      _space = todo.space.isNotEmpty ? todo.space : 'Private';
      _due = todo.due;
      _dueHasTime = todo.due != null && (todo.due!.hour != 0 || todo.due!.minute != 0);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _newSpaceCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365 * 5)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Theme.of(ctx).colorScheme.primary,
            brightness: Brightness.dark,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _due = DateTime(picked.year, picked.month, picked.day);
        _dueHasTime = false;
      });
    }
  }

  Future<void> _openNotesEditor() async {
    await showNotesEditor(
      context,
      initialText: _notesCtrl.text,
      todo: widget.todo,
      repo: widget.repo,
      onSave: (text) async {
        if (mounted) {
          setState(() {
            _notesCtrl.text = text;
          });
        }
        // Save immediately when editing an existing task
        if (widget.todo != null && mounted) {
          final t = widget.todo!;
          await widget.repo.save(t.copyWith(
            title: _titleCtrl.text.trim(),
            body: _notesCtrl.text,
            due: _due,
            priority: _priority,
            space: _space,
          ));
        }
      },
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _due?.hour ?? 9, minute: _due?.minute ?? 0),
    );
    if (picked != null) {
      setState(() {
        _due = DateTime(
          _due?.year ?? DateTime.now().year,
          _due?.month ?? DateTime.now().month,
          _due?.day ?? DateTime.now().day,
          picked.hour,
          picked.minute,
        );
        _dueHasTime = true;
      });
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    AppFeedback.light();
    setState(() => _saving = true);
    try {
      if (widget.todo == null) {
        await widget.repo.create(
          title: _titleCtrl.text,
          body: _notesCtrl.text,
          due: _due,
          priority: _priority,
          space: _space,
        );
      } else {
        final t = widget.todo!;
        await widget.repo.save(t.copyWith(
          title: _titleCtrl.text.trim(),
          body: _notesCtrl.text,
          due: _due,
          priority: _priority,
          space: _space,
        ));
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _attachFile() async {
    final todo = widget.todo;
    if (todo == null) return;

    try {
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;

      for (final file in files) {
        final bytes = await file.readAsBytes();
        final fileName = file.name;
        await widget.repo.backend.writeAttachment(
          id: todo.id,
          fileName: fileName,
          bytes: bytes,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${files.length} file${files.length > 1 ? 's' : ''} attached',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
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
          Text(
            widget.todo == null ? 'New task' : 'Edit task',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _titleCtrl,
                        autofocus: widget.todo == null,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          hintText: 'Title',
                          labelText: 'Title',
                          prefixIcon: Icon(Icons.title, size: 20),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Give it a title' : null,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _notesCtrl,
                              maxLines: 3,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                hintText: 'Notes (Markdown is fine)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            icon: Icon(Icons.attach_file, size: 22, color: scheme.onSurfaceVariant),
                            tooltip: 'Attach file',
                            onPressed: widget.todo != null ? _attachFile : null,
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            icon: Icon(Icons.open_in_full, size: 22, color: scheme.onSurfaceVariant),
                            tooltip: 'Edit notes in full screen',
                            onPressed: _openNotesEditor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: TodoPriority.values.map((p) {
                          return _PillChip(
                            label: p.label,
                            selected: p == _priority,
                            badgeColor: p.badgeColor,
                            badgeTextColor: p.badgeTextColor,
                            onSelected: () => setState(() => _priority = p),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final s in widget.repo.spaces)
                            _PillChip(
                              label: s,
                              selected: s == _space,
                              badgeColor: scheme.primary,
                              badgeTextColor: scheme.onPrimary,
                              onSelected: () => setState(() {
                                _space = s;
                                _showNewSpaceInput = false;
                              }),
                            ),
                          _PillChip(
                            label: '+ New',
                            selected: _showNewSpaceInput,
                            badgeColor: scheme.secondary,
                            badgeTextColor: scheme.onSecondary,
                            onSelected: () => setState(() => _showNewSpaceInput = true),
                          ),
                        ],
                      ),
                      if (_showNewSpaceInput) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _newSpaceCtrl,
                                textCapitalization: TextCapitalization.words,
                                autofocus: true,
                                decoration: const InputDecoration(
                                  hintText: 'Category name',
                                ),
                                onSubmitted: (v) {
                                  final name = v.trim();
                                  if (name.isNotEmpty) {
                                    setState(() {
                                      _space = name;
                                      _showNewSpaceInput = false;
                                    });
                                    widget.repo.addSpace(name);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: scheme.primary),
                              onPressed: () {
                                final name = _newSpaceCtrl.text.trim();
                                if (name.isNotEmpty) {
                                  setState(() {
                                    _space = name;
                                    _showNewSpaceInput = false;
                                  });
                                  widget.repo.addSpace(name);
                                }
                              },
                              child: const Text('Add'),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pickDate,
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                    _due != null ? scheme.secondary : scheme.onSurfaceVariant,
                                side: BorderSide(
                                  color: _due != null ? scheme.secondary : scheme.outlineVariant,
                                ),
                              ),
                              icon: const Icon(Icons.calendar_today, size: 18),
                              label: Text(
                                _due == null
                                    ? 'Due date'
                                    : _dueHasTime
                                        ? '${DateFormat('EEE, MMM d').format(_due!)} · ${DateFormat('h:mm a').format(_due!)}'
                                        : DateFormat('EEE, MMM d').format(_due!),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (_due != null) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _pickTime,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor:
                                      _dueHasTime ? scheme.secondary : scheme.onSurfaceVariant,
                                  side: BorderSide(
                                    color: _dueHasTime ? scheme.secondary : scheme.outlineVariant,
                                  ),
                                ),
                                icon: const Icon(Icons.schedule, size: 18),
                                label: Text(
                                  _dueHasTime
                                      ? DateFormat('h:mm a').format(_due!)
                                      : 'No time',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          if (_due != null) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: () => setState(() {
                                _due = null;
                                _dueHasTime = false;
                              }),
                              icon: Icon(Icons.close, size: 18, color: scheme.outline),
                              tooltip: 'Clear date',
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
              child: _saving
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: scheme.onPrimary),
                    )
                  : const Text(
                      'Save task',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
            ),
          ],
        ),
    );
  }
}

class _PillChip extends StatelessWidget {
  const _PillChip({
    required this.label,
    required this.selected,
    required this.badgeColor,
    required this.badgeTextColor,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final Color badgeColor;
  final Color badgeTextColor;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () {
        AppFeedback.selection();
        onSelected();
      },
      enableFeedback: false,
      borderRadius: BorderRadius.circular(20),
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: selected ? badgeColor : scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selected ? badgeColor : scheme.outlineVariant),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: selected ? badgeTextColor : scheme.onSurfaceVariant,
        ),
      ),
      ),
    );
  }
}

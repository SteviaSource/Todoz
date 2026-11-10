import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../services/vault_repository.dart';
import '../widgets/attachment_widget.dart';
import '../widgets/markdown_body.dart';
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
  List<int> _reminders = [];
  bool _saving = false;
  bool _showNewSpaceInput = false;
  // Pending attachments for new tasks (written after create)
  final List<Map<String, dynamic>> _pendingAttachments = [];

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
      _reminders = List<int>.from(todo.reminders);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _newSpaceCtrl.dispose();
    super.dispose();
  }

  void _setToday() {
    setState(() {
      final now = DateTime.now();
      _due = DateTime(now.year, now.month, now.day);
      if (_dueHasTime && _due != null) {
        _due = DateTime(_due!.year, _due!.month, _due!.day, _due!.hour, _due!.minute);
      }
    });
    // Remove reminders that would now fire in the past
    _purgePastReminders();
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
        if (_dueHasTime && _due != null) {
          _due = DateTime(picked.year, picked.month, picked.day, _due!.hour, _due!.minute);
        } else {
          _due = DateTime(picked.year, picked.month, picked.day);
        }
      });
      // Remove reminders that would now fire in the past
      _purgePastReminders();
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
            reminders: List.unmodifiable(_reminders),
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
      // Remove reminders that would now fire in the past
      _purgePastReminders();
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
          reminders: List.unmodifiable(_reminders),
        );
        // Write pending attachments after task is created
        if (_pendingAttachments.isNotEmpty) {
          // The todo was just created — find it by title/space or reload to get the ID
          await widget.repo.reload();
          final createdTodo = widget.repo.todos.firstWhere(
            (t) => t.title == _titleCtrl.text.trim() && t.space == _space,
            orElse: () => widget.repo.todos.first,
          );
          for (final att in _pendingAttachments) {
            await widget.repo.backend.writeAttachment(
              id: createdTodo.id,
              fileName: att['fileName'],
              bytes: att['bytes'],
            );
          }
          _pendingAttachments.clear();
        }
      } else {
        final t = widget.todo!;
        await widget.repo.save(t.copyWith(
          title: _titleCtrl.text.trim(),
          body: _notesCtrl.text,
          due: _due,
          priority: _priority,
          space: _space,
          reminders: List.unmodifiable(_reminders),
        ));
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _attachFile() async {
    try {
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;

      if (widget.todo != null) {
        // Editing existing task — write directly
        for (final file in files) {
          final bytes = await file.readAsBytes();
          final fileName = file.name;
          await widget.repo.backend.writeAttachment(
            id: widget.todo!.id,
            fileName: fileName,
            bytes: bytes,
          );
        }
        await widget.repo.reload();
      } else {
        // Creating new task — store pending
        final pending = <Map<String, dynamic>>[];
        for (final file in files) {
          pending.add({
            'fileName': file.name,
            'bytes': await file.readAsBytes(),
          });
        }
        if (mounted) {
          setState(() {
            _pendingAttachments.addAll(pending);
          });
        }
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

  /// Remove reminders that would fire in the past based on the current due date.
  void _purgePastReminders() {
    if (_due == null) return;
    final now = DateTime.now();
    setState(() {
      _reminders.removeWhere((minutes) {
        final reminderTime = _due!.subtract(Duration(minutes: minutes));
        return reminderTime.isBefore(now);
      });
    });
  }

  void _toggleReminder(int minutes) {
    if (!_reminders.contains(minutes) && _due != null) {
      final reminderTime = _due!.subtract(Duration(minutes: minutes));
      if (reminderTime.isBefore(DateTime.now())) {
        AppFeedback.wompWomp();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Reminder would have already fired (${_formatReminderLabel(minutes)} before due).',
              ),
              duration: const Duration(seconds: 3),
            ),
          );
        }
        return;
      }
    }
    setState(() {
      if (_reminders.contains(minutes)) {
        _reminders.remove(minutes);
      } else {
        _reminders.add(minutes);
      }
      _reminders = _reminders..sort();
    });
  }

  String _formatReminderLabel(int minutes) {
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final remainingMinutes = minutes % 60;
    if (remainingMinutes == 0) return '${hours}h';
    return '${hours}h ${remainingMinutes}m';
  }

  Future<void> _pickCustomReminder() async {
    // Show a simple dialog to pick custom minutes
    final controller = TextEditingController();
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom reminder'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(),
          decoration: const InputDecoration(
            hintText: 'Minutes before due',
            labelText: 'Minutes',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
          ),
          FilledButton(
            onPressed: () {
              final minutes = int.tryParse(controller.text.trim());
              if (minutes != null && minutes > 0 && minutes <= 10080) {
                Navigator.pop(ctx, minutes);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (result != null) {
      _toggleReminder(result);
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
                            child: DropdownButtonFormField<TodoPriority>(
                              initialValue: _priority,
                              decoration: InputDecoration(
                                labelText: 'Priority',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              ),
                              items: TodoPriority.values.map((p) {
                                return DropdownMenuItem<TodoPriority>(
                                  value: p,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: p.badgeColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(p.label),
                                    ],
                                  ),
                                );
                              }).toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _priority = v);
                                  if (v == TodoPriority.today) {
                                    _setToday();
                                  }
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _space.isNotEmpty ? _space : null,
                              decoration: InputDecoration(
                                labelText: 'Category',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              ),
                              items: widget.repo.spaces.map((s) {
                                return DropdownMenuItem<String>(
                                  value: s,
                                  child: Text(s),
                                );
                              }).toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() {
                                    _space = v;
                                    _showNewSpaceInput = false;
                                  });
                                }
                              },
                            ),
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
                                    : DateFormat('EEE, MMM d').format(_due!),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (_due != null) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: () => setState(() {
                                _due = null;
                                _dueHasTime = false;
                                _reminders.clear();
                              }),
                              icon: Icon(Icons.close, size: 18, color: scheme.outline),
                              tooltip: 'Clear date',
                            ),
                          ],
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _due != null ? _pickTime : null,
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
                          if (_dueHasTime) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: () {
                                setState(() {
                                  if (_due != null) {
                                    _due = DateTime(_due!.year, _due!.month, _due!.day);
                                  }
                                  _dueHasTime = false;
                                  _reminders.clear();
                                });
                              },
                              icon: Icon(Icons.close, size: 18, color: scheme.outline),
                              tooltip: 'Clear time',
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 14),
                      // Reminder section
                      Row(
                        children: [
                          Icon(Icons.notifications_outlined, size: 18, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Text(
                            'Reminders',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final preset in const <MapEntry<String, int>>[
                            MapEntry('15m', 15),
                            MapEntry('30m', 30),
                            MapEntry('1h', 60),
                            MapEntry('2h', 120),
                          ])
                            FilterChip(
                              label: Text(preset.key),
                              selected: _reminders.contains(preset.value),
                              onSelected: (_) => _toggleReminder(preset.value),
                              selectedColor: scheme.primaryContainer,
                              labelStyle: TextStyle(
                                color: _reminders.contains(preset.value)
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSurfaceVariant,
                              ),
                              side: BorderSide(
                                color: _reminders.contains(preset.value)
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                              ),
                            ),
                          FilterChip(
                            label: const Text('Custom'),
                            selected: false,
                            onSelected: (_) => _pickCustomReminder(),
                            labelStyle: TextStyle(color: scheme.onSurfaceVariant),
                            side: BorderSide(color: scheme.outlineVariant),
                          ),
                        ],
                      ),
                      // Selected reminders with individual delete buttons
                      if (_reminders.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final minutes in _reminders)
                              Chip(
                                label: Text(_formatReminderLabel(minutes)),
                                backgroundColor: scheme.primaryContainer,
                                labelStyle: TextStyle(
                                  color: scheme.onPrimaryContainer,
                                ),
                                deleteIcon: Icon(Icons.close, size: 16, color: scheme.onPrimaryContainer),
                                onDeleted: () => _toggleReminder(minutes),
                              ),
                            TextButton(
                              onPressed: () => setState(() => _reminders.clear()),
                              child: Text(
                                'Clear all',
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      InkWell(
                        onTap: _openNotesEditor,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Notes',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(Icons.attach_file, size: 20, color: scheme.onSurfaceVariant),
                                    tooltip: 'Attach file',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: _attachFile,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              _notesCtrl.text.isEmpty
                                ? Text(
                                    'No notes yet',
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  )
                                : SizedBox(
                                    height: 200,
                                    child: SingleChildScrollView(
                                      child: MarkdownBody(text: _notesCtrl.text),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      if (widget.todo != null) ...[
                        const SizedBox(height: 14),
                        AttachmentsList(
                          backend: widget.repo.backend,
                          todoId: widget.todo!.id,
                          repo: widget.repo,
                        ),
                      ],
                      if (_pendingAttachments.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          'Pending attachments',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ..._pendingAttachments.map((att) {
                          final fileName = att['fileName'] as String;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                Icon(Icons.attach_file, size: 18, color: scheme.secondary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    fileName,
                                    style: TextStyle(color: scheme.onSurface),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '${(att['bytes'] as List<int>).length} B',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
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


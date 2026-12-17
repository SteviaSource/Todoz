import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../services/vault_repository.dart';
import '../widgets/attachment_widget.dart';
import '../widgets/stv.dart';
import 'notes_editor_dialog.dart';

/// Sheet for creating (or editing, when [todo] is given) a task (design
/// frame 09): title, priority segments, category chips, due date + time,
/// reminder chips, notes preview, attachments and SAVE TASK.
Future<void> showCreateTaskSheet(
  BuildContext context,
  VaultRepository repo, {
  Todo? todo,
}) {
  return showStvSheet<void>(
    context,
    fullHeight: true,
    topGap: 28,
    builder: (_) => _CreateTaskSheetPage(repo: repo, todo: todo),
  );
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
          stvSnackBar('${files.length} file${files.length > 1 ? 's' : ''} attached',
              duration: const Duration(seconds: 2)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(stvSnackBar('Failed to attach file: $e'));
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
            stvSnackBar('Reminder would have already fired (${_formatReminderLabel(minutes)} before due).'),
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
    final controller = TextEditingController();
    final result = await showStvDialog<int?>(
      context,
      title: 'Custom reminder',
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(),
        style: Stv.sansStyle(16),
        decoration: const InputDecoration(hintText: 'Minutes before due'),
      ),
      actions: const [
        StvAction<int?>('Cancel', null),
        StvAction<int?>('Add', -1, kind: StvActionKind.primary),
      ],
    );
    final minutes = result == -1 ? int.tryParse(controller.text.trim()) : null;
    controller.dispose();
    if (minutes == null || minutes <= 0 || minutes > 10080) return;
    _toggleReminder(minutes);
  }

  void _addNewSpace() {
    final name = _newSpaceCtrl.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _space = name;
      _showNewSpaceInput = false;
    });
    widget.repo.addSpace(name);
    _newSpaceCtrl.clear();
  }

  static const _presets = <(String, int)>[('15m', 15), ('30m', 30), ('1h', 60), ('2h', 120)];

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final customReminders = _reminders.where((m) => !_presets.any((p) => p.$2 == m)).toList();
    final spaces = {...widget.repo.spaces, if (_space.isNotEmpty) _space}.toList();
    return StvSheetFrame(
      title: widget.todo == null ? 'New task' : 'Edit task',
      expand: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(Stv.x, 20, Stv.x, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const FieldLabel('Title'),
                      TextFormField(
                        key: const Key('task-title-field'),
                        controller: _titleCtrl,
                        autofocus: widget.todo == null,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.sentences,
                        style: Stv.sansStyle(16),
                        decoration: const InputDecoration(hintText: 'What needs doing?'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Give it a title' : null,
                      ),
                      const SizedBox(height: 20),
                      const FieldLabel('Priority'),
                      _PrioritySegments(
                        value: _priority,
                        onChanged: (v) {
                          AppFeedback.selection();
                          setState(() => _priority = v);
                          if (v == TodoPriority.today) _setToday();
                        },
                      ),
                      const SizedBox(height: 20),
                      const FieldLabel('Category'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final s in spaces)
                            StvChip(
                              s,
                              on: s == _space && !_showNewSpaceInput,
                              onTap: () => setState(() {
                                _space = s;
                                _showNewSpaceInput = false;
                              }),
                            ),
                          StvChip(
                            '+ New',
                            on: _showNewSpaceInput,
                            onTap: () => setState(() => _showNewSpaceInput = !_showNewSpaceInput),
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
                                style: Stv.sansStyle(16),
                                decoration: const InputDecoration(hintText: 'Category name'),
                                onSubmitted: (_) => _addNewSpace(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 96,
                              child: StvButton('Add', kind: StvButtonKind.ghost, expand: true, onPressed: _addNewSpace),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      const FieldLabel('Due'),
                      Row(
                        children: [
                          Expanded(
                            child: _DueCell(
                              glyph: StvGlyph.cal,
                              value: _due == null ? null : DateFormat('EEE, MMM d').format(_due!),
                              placeholder: 'Due date',
                              onTap: _pickDate,
                              clearTooltip: 'Clear date',
                              onClear: _due == null
                                  ? null
                                  : () => setState(() {
                                        _due = null;
                                        _dueHasTime = false;
                                        _reminders.clear();
                                      }),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _DueCell(
                              glyph: StvGlyph.clock,
                              value: _dueHasTime && _due != null ? DateFormat('h:mm a').format(_due!) : null,
                              placeholder: 'No time',
                              onTap: _due != null ? _pickTime : null,
                              clearTooltip: 'Clear time',
                              onClear: !_dueHasTime
                                  ? null
                                  : () => setState(() {
                                        if (_due != null) _due = DateTime(_due!.year, _due!.month, _due!.day);
                                        _dueHasTime = false;
                                        _reminders.clear();
                                      }),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      FieldLabel(
                        'Reminders',
                        trailing: _reminders.isEmpty
                            ? null
                            : GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(() => _reminders.clear()),
                                child: Text('CLEAR ALL', style: Stv.monoStyle(11, color: Stv.grey300, ls: 6)),
                              ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final p in _presets)
                            StvChip(p.$1, on: _reminders.contains(p.$2), onTap: () => _toggleReminder(p.$2)),
                          for (final m in customReminders)
                            StvChip(
                              _formatReminderLabel(m),
                              on: true,
                              onTap: () => _toggleReminder(m),
                              trailing: const StvIcon(StvGlyph.x, size: 10, color: Stv.ink, strokeWidth: 2),
                            ),
                          StvChip('Custom', onTap: _pickCustomReminder),
                        ],
                      ),
                      const SizedBox(height: 20),
                      const FieldLabel('Notes'),
                      _NotesPreview(text: _notesCtrl.text, onTap: _openNotesEditor),
                      const SizedBox(height: 10),
                      Tap(
                        onTap: _attachFile,
                        semanticLabel: 'Attach file',
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(border: Border.all(color: Stv.line, width: Stv.outline)),
                          child: Row(
                            children: [
                              const StvIcon(StvGlyph.clip, size: 16, color: Stv.grey300),
                              const SizedBox(width: 12),
                              const Expanded(child: Caps('Attach file', size: 12, bold: false)),
                              if (_pendingAttachments.isNotEmpty)
                                Text('${_pendingAttachments.length} PENDING',
                                    style: Stv.monoStyle(11, color: Stv.grey500, ls: 6)),
                            ],
                          ),
                        ),
                      ),
                      for (final att in _pendingAttachments)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            children: [
                              const StvIcon(StvGlyph.doc, size: 14, color: Stv.grey500),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(att['fileName'] as String,
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Stv.sansStyle(14)),
                              ),
                              Text(formatFileSize((att['bytes'] as List<int>).length).toUpperCase(),
                                  style: Stv.monoStyle(11, color: Stv.grey500)),
                            ],
                          ),
                        ),
                      if (widget.todo != null)
                        AttachmentsList(backend: widget.repo.backend, todoId: widget.todo!.id, repo: widget.repo),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Stv.x, 8, Stv.x, 16),
                child: StvButton(
                  widget.todo == null ? 'Save task' : 'Save changes',
                  key: const Key('save-task'),
                  height: 56,
                  expand: true,
                  busy: _saving,
                  onPressed: _save,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// None · Low · Medium · High · Today in one outlined row; the chosen one
/// is inverted.
class _PrioritySegments extends StatelessWidget {
  const _PrioritySegments({required this.value, required this.onChanged});
  final TodoPriority value;
  final ValueChanged<TodoPriority> onChanged;

  static const _flex = {
    TodoPriority.none: 58,
    TodoPriority.low: 58,
    TodoPriority.medium: 84,
    TodoPriority.high: 70,
    TodoPriority.today: 94,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(border: Border.all(color: Stv.line, width: Stv.outline)),
      child: Row(
        children: [
          for (final p in TodoPriority.values) ...[
            if (p != TodoPriority.none) Container(width: 1.5, color: Stv.line),
            Expanded(
              flex: _flex[p]!,
              child: Semantics(
                button: true,
                selected: p == value,
                label: 'Priority ${p.name}',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(p),
                  child: AnimatedContainer(
                    duration: Motion.press,
                    curve: Motion.easeOut,
                    color: p == value ? Stv.paper : Colors.transparent,
                    alignment: Alignment.center,
                    child: Text(
                      p.name.toUpperCase(),
                      maxLines: 1,
                      style: Stv.monoStyle(
                        11,
                        color: p == value ? Stv.ink : Stv.grey300,
                        weight: p == value ? FontWeight.w700 : FontWeight.w400,
                        ls: 6,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DueCell extends StatelessWidget {
  const _DueCell({
    required this.glyph,
    required this.value,
    required this.placeholder,
    required this.onTap,
    required this.onClear,
    required this.clearTooltip,
  });

  final StvGlyph glyph;
  final String? value;
  final String placeholder;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final String clearTooltip;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Tap(
      onTap: onTap,
      semanticLabel: value ?? placeholder,
      child: Container(
        height: 48,
        color: Stv.raised,
        padding: const EdgeInsets.only(left: 14),
        child: Row(
          children: [
            StvIcon(glyph, size: 16, color: enabled ? Stv.grey300 : Stv.grey500),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                value ?? placeholder,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Stv.monoStyle(14, color: value != null ? Stv.paper : Stv.grey500),
              ),
            ),
            if (onClear != null)
              StvIconButton(StvGlyph.x, tooltip: clearTooltip, size: 12, color: Stv.grey500, box: 44, onPressed: onClear)
            else
              const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }
}

/// First lines of the notes in Hack; ( → ) opens the notes editor.
class _NotesPreview extends StatelessWidget {
  const _NotesPreview({required this.text, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).take(3).toList();
    return Tap(
      onTap: onTap,
      semanticLabel: 'Edit notes',
      child: Container(
        constraints: const BoxConstraints(minHeight: 76),
        color: Stv.raised,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: lines.isEmpty
                  ? Text('No notes yet', style: Stv.monoStyle(13, color: Stv.grey500))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < lines.length; i++)
                          Text(
                            lines[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Stv.monoStyle(13, color: i == 0 ? Stv.paper : Stv.grey300, height: 20 / 13),
                          ),
                      ],
                    ),
            ),
            const SizedBox(width: 12),
            const LinkMarker(),
          ],
        ),
      ),
    );
  }
}

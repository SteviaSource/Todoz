import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/todo.dart';
import '../services/vault_repository.dart';
import '../widgets/attachment_widget.dart';
import '../widgets/markdown_body.dart';
import '../widgets/stv.dart';

/// Fullscreen Markdown notes editor (design frame 10): close · NOTES
/// EDITING · undo · save square; a format toolbar of seven cells
/// (B, I, `, {}, •, 1., attach); Hack editor with a line-number gutter.
/// Lists continue on Enter. Closing with unsaved changes asks first.
Future<String?> showNotesEditor(
  BuildContext context, {
  String? initialText,
  Future<void> Function(String)? onSave,
  Todo? todo,
  VaultRepository? repo,
}) {
  final dialogKey = GlobalKey<_NotesEditorDialogState>();
  return showStvSheet<String?>(
    context,
    fullHeight: true,
    topGap: 0,
    builder: (ctx) => _NotesEditorWrapper(
      dialogKey: dialogKey,
      hasUnsavedChanges: () => dialogKey.currentState?._hasUnsavedChanges ?? false,
      onSave: onSave ?? (_) async {},
      child: _NotesEditorDialog(
        key: dialogKey,
        initialText: initialText ?? '',
        onSave: onSave,
        todo: todo,
        repo: repo,
      ),
    ),
  );
}

class _NotesEditorDialog extends StatefulWidget {
  const _NotesEditorDialog({
    super.key,
    required this.initialText,
    this.onSave,
    this.todo,
    this.repo,
  });

  final String initialText;
  final Future<void> Function(String)? onSave;
  final Todo? todo;
  final VaultRepository? repo;

  @override
  State<_NotesEditorDialog> createState() => _NotesEditorDialogState();
}

class _NotesEditorDialogState extends State<_NotesEditorDialog> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _isEditing = true;
  String _savedText = '';
  final List<String> _undoStack = [];
  int _previousTextLength = 0;
  int _previousCursorOffset = 0;

  static final _editorStyle = Stv.monoStyle(14, color: Stv.paper, height: 22 / 14);

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _savedText = widget.initialText;
    _undoStack.add(widget.initialText);
    _previousTextLength = widget.initialText.length;
    _previousCursorOffset = widget.initialText.length;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _controller.text;
    await widget.onSave?.call(text);
    if (mounted) {
      setState(() {
        _savedText = text;
        _isEditing = false;
      });
    }
  }

  void _undo() {
    if (_undoStack.length <= 1) return;
    setState(() {
      _undoStack.removeLast();
      _controller.text = _undoStack.last;
    });
  }

  void _pushUndo() {
    if (_undoStack.isEmpty || _undoStack.last != _controller.text) {
      setState(() => _undoStack.add(_controller.text));
    }
  }

  bool get _hasUnsavedChanges => _controller.text != _savedText;

  bool get _canUndo => _undoStack.length > 1;

  void _toggleEdit() {
    setState(() => _isEditing = !_isEditing);
    if (_isEditing) _focusNode.requestFocus();
  }

  void _insertFormat({required String before, required String after, String? newLineAfter}) {
    _pushUndo();
    final text = _controller.text;
    final selection = _controller.selection;
    final selectedText = selection.textInside(text);

    String result;
    int newCursorPos;

    if (selection.isCollapsed) {
      // No selection — insert the format markers and place cursor between them
      result = text.replaceRange(
        selection.baseOffset,
        selection.extentOffset,
        '$before$selectedText$after',
      );
      newCursorPos = selection.baseOffset + before.length;
    } else {
      // Wrap selected text
      final wrappedAfter = newLineAfter != null ? '$after$newLineAfter' : after;
      result = text.replaceRange(
        selection.baseOffset,
        selection.extentOffset,
        '$before$selectedText$wrappedAfter',
      );
      newCursorPos = selection.baseOffset + before.length + selectedText.length + wrappedAfter.length;
    }

    setState(() {
      _controller.value = TextEditingValue(
        text: result,
        selection: TextSelection.collapsed(offset: newCursorPos.clamp(0, result.length)),
        composing: TextRange.empty,
      );
    });
    _focusNode.requestFocus();
  }

  void _insertBold() => _insertFormat(before: '**', after: '**');
  void _insertItalic() => _insertFormat(before: '*', after: '*');
  void _insertInlineCode() => _insertFormat(before: '`', after: '`');
  void _insertCodeBlock() => _insertFormat(before: '```\n', after: '\n```', newLineAfter: '\n');
  void _insertBullet() => _insertFormat(before: '- ', after: '');
  void _insertNumbered() => _insertFormat(before: '1. ', after: '');

  /// Called on every text change: pushes undo and detects newline insertion for list continuation.
  void _handleTextChanged(String text) {
    final currentCursor = _controller.selection.extentOffset;
    final currentLength = text.length;

    // Detect if a single character (newline) was inserted at the cursor position
    final wasNewlineInserted =
        currentLength == _previousTextLength + 1 &&
        currentCursor == _previousCursorOffset + 1 &&
        text[currentCursor - 1] == '\n';

    if (wasNewlineInserted) {
      _tryContinueList(text, currentCursor);
    }

    _pushUndo();
    _previousTextLength = currentLength;
    _previousCursorOffset = currentCursor;
  }

  /// Try to auto-continue a bullet or numbered list when the user presses Enter.
  void _tryContinueList(String text, int cursorAfterNewline) {
    // The newline is at position cursorAfterNewline - 1.
    // Find the start of the line before the newline.
    int lineStart = text.lastIndexOf('\n', cursorAfterNewline - 2);
    lineStart = lineStart == -1 ? 0 : lineStart + 1;

    final lineEnd = cursorAfterNewline - 1;
    final currentLine = text.substring(lineStart, lineEnd);

    // Check for bullet list: "- " or "* " or "+ "
    final bulletMatch = RegExp(r'^(\s*)([-*+])\s+').firstMatch(currentLine);
    if (bulletMatch != null) {
      final indent = bulletMatch.group(1)!;
      final marker = bulletMatch.group(2)!;
      final prefix = '$indent$marker ';

      // If the line is just the marker with no content, remove the newline and the marker
      if (currentLine.trim() == '$marker ' || currentLine.trim() == marker) {
        // Remove the marker from the previous line and the newline
        final newText = text.replaceRange(lineStart, cursorAfterNewline, '');
        _controller.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: lineStart),
          composing: TextRange.empty,
        );
        return;
      }

      // Insert the bullet marker on the new line
      final newText = text.replaceRange(cursorAfterNewline, cursorAfterNewline, prefix);
      _controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: cursorAfterNewline + prefix.length),
        composing: TextRange.empty,
      );
      return;
    }

    // Check for numbered list: "1. " or "1) "
    final numberedMatch = RegExp(r'^(\s*)(\d+)([.)])\s+').firstMatch(currentLine);
    if (numberedMatch != null) {
      final indent = numberedMatch.group(1)!;
      final numberStr = numberedMatch.group(2)!;
      final suffix = numberedMatch.group(3)!;
      final number = int.parse(numberStr);
      final prefix = '$indent${number + 1}$suffix ';

      // If the line is just the number marker with no content, remove it
      final markerOnly = '$number$suffix ';
      if (currentLine.trim() == markerOnly.trim() || currentLine.trim() == '$number$suffix') {
        final newText = text.replaceRange(lineStart, cursorAfterNewline, '');
        _controller.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: lineStart),
          composing: TextRange.empty,
        );
        return;
      }

      // Insert the incremented number on the new line
      final newText = text.replaceRange(cursorAfterNewline, cursorAfterNewline, prefix);
      _controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: cursorAfterNewline + prefix.length),
        composing: TextRange.empty,
      );
      return;
    }
  }

  /// Pick a file and attach it to the vault.
  Future<void> _attachFile() async {
    final todo = widget.todo;
    final repo = widget.repo;
    if (todo == null || repo == null) return;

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

  @override
  Widget build(BuildContext context) {
    final header = StvHeader(
      leading: StvIconButton(StvGlyph.x, tooltip: 'Close', onPressed: () => Navigator.of(context).maybePop()),
      title: 'Notes',
      sub: _isEditing ? 'Editing' : null,
      actions: [
        if (_isEditing) ...[
          StvIconButton(StvGlyph.undo, tooltip: 'Undo', color: Stv.grey300, onPressed: _canUndo ? _undo : null),
          Tooltip(
            message: 'Save',
            excludeFromSemantics: true,
            child: Semantics(
              button: true,
              label: 'Save',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _save,
                child: SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: PressFeedback(
                      scale: true,
                      child: Container(
                        width: 40,
                        height: 40,
                        color: Stv.accent(context),
                        child: Center(
                          child: StvIcon(StvGlyph.check, size: 20, color: Stv.onAccent(context), strokeWidth: 2.2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ] else
          StvIconButton(StvGlyph.edit, tooltip: 'Edit', onPressed: _toggleEdit),
      ],
    );
    return Material(
      color: Stv.ink,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (_isEditing) ...[_toolbar(), const Seam()],
            Expanded(child: _isEditing ? _editor() : _display()),
          ],
        ),
      ),
    );
  }

  Widget _toolbar() {
    final canAttach = widget.todo != null && widget.repo != null;
    final tools = <(Widget, String, VoidCallback?)>[
      (Text('B', style: Stv.monoStyle(16, color: Stv.paper, weight: FontWeight.w700)), 'Bold', _insertBold),
      (Text('I', style: Stv.sansStyle(17, fontStyle: FontStyle.italic)), 'Italic', _insertItalic),
      (Text('`', style: Stv.monoStyle(16, color: Stv.paper)), 'Inline code', _insertInlineCode),
      (Text('{}', style: Stv.monoStyle(16, color: Stv.paper)), 'Code block', _insertCodeBlock),
      (Text('•', style: Stv.monoStyle(16, color: Stv.paper)), 'Bullet list', _insertBullet),
      (Text('1.', style: Stv.monoStyle(16, color: Stv.paper)), 'Numbered list', _insertNumbered),
      (StvIcon(StvGlyph.clip, size: 18, color: canAttach ? Stv.paper : Stv.grey500), 'Attach file',
          canAttach ? _attachFile : null),
    ];
    return SizedBox(
      height: 50,
      child: Row(
        children: [
          for (var i = 0; i < tools.length; i++) ...[
            if (i > 0) const SizedBox(width: 1, height: 50, child: ColoredBox(color: Stv.hair)),
            Expanded(
              child: Tooltip(
                message: tools[i].$2,
                excludeFromSemantics: true,
                child: Tap(
                  onTap: tools[i].$3,
                  semanticLabel: tools[i].$2,
                  child: SizedBox(height: 50, child: Center(child: tools[i].$1)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _editor() {
    return LayoutBuilder(
      builder: (context, c) {
        final textWidth = c.maxWidth - 44 - Stv.x;
        return SingleChildScrollView(
          padding: const EdgeInsets.only(top: 22, bottom: 40),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 44,
                child: ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) => _Gutter(text: _controller.text, width: textWidth, style: _editorStyle),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  autofocus: true,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  style: _editorStyle,
                  cursorColor: Stv.paper,
                  cursorWidth: 2,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: 'Write your notes here…',
                    hintStyle: Stv.monoStyle(14, color: Stv.grey500, height: 22 / 14),
                  ),
                  onChanged: _handleTextChanged,
                ),
              ),
              const SizedBox(width: Stv.x),
            ],
          ),
        );
      },
    );
  }

  Widget _display() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Caps('No notes yet', size: 14),
            const SizedBox(height: 20),
            StvButton('Add notes', kind: StvButtonKind.ghost, glyph: StvGlyph.edit, onPressed: _toggleEdit),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Stv.x, 20, Stv.x, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MarkdownBody(text: text),
          if (widget.todo != null && widget.repo != null)
            AttachmentsList(todoId: widget.todo!.id, backend: widget.repo!.backend, repo: widget.repo),
        ],
      ),
    );
  }
}

/// Line numbers that follow soft-wrapped lines: each logical line gets as
/// many 22 dp rows as it wraps to at [width].
class _Gutter extends StatelessWidget {
  const _Gutter({required this.text, required this.width, required this.style});

  final String text;
  final double width;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final scaler = MediaQuery.textScalerOf(context);
    final rows = <Widget>[];
    for (var i = 0; i < lines.length; i++) {
      final painter = TextPainter(
        text: TextSpan(text: lines[i].isEmpty ? ' ' : lines[i], style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width > 0 ? width : double.infinity);
      final h = painter.height;
      painter.dispose();
      rows.add(SizedBox(
        height: h,
        child: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Text(
            '${i + 1}'.padLeft(2),
            style: Stv.monoStyle(13, color: const Color(0xFF3A3A3A), height: 22 / 13),
          ),
        ),
      ));
    }
    return ExcludeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows));
  }
}

class _NotesEditorWrapper extends StatefulWidget {
  const _NotesEditorWrapper({
    required this.dialogKey,
    required this.child,
    required this.hasUnsavedChanges,
    required this.onSave,
  });
  final GlobalKey<_NotesEditorDialogState> dialogKey;
  final Widget child;
  final bool Function() hasUnsavedChanges;
  final Future<void> Function(String) onSave;

  @override
  State<_NotesEditorWrapper> createState() => _NotesEditorWrapperState();
}

class _NotesEditorWrapperState extends State<_NotesEditorWrapper> {
  String _getCurrentText() => widget.dialogKey.currentState?._controller.text ?? '';

  Future<void> _dismiss() async {
    if (widget.hasUnsavedChanges()) {
      final choice = await showStvDialog<String>(
        context,
        title: 'Unsaved changes',
        body: 'You have unsaved changes. Save them before closing?',
        actions: const [
          StvAction('Discard', 'discard', kind: StvActionKind.danger),
          StvAction('Save', 'save', kind: StvActionKind.primary),
        ],
      );
      if (choice == 'save') {
        await widget.onSave(_getCurrentText());
        if (mounted) Navigator.of(context).pop();
      } else if (choice == 'discard') {
        if (mounted) Navigator.of(context).pop();
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _dismiss();
      },
      child: widget.child,
    );
  }
}

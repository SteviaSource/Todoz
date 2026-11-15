import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/todo.dart';
import '../services/vault_repository.dart';
import '../widgets/attachment_widget.dart';
import '../widgets/markdown_body.dart';

/// Fullscreen dialog for editing task notes/description.
/// Calls [onSave] with the edited text when the user presses Done.
/// Returns null if the user cancels (closes the dialog).
Future<String?> showNotesEditor(
  BuildContext context, {
  String? initialText,
  Future<void> Function(String)? onSave,
  Todo? todo,
  VaultRepository? repo,
}) {
  // GlobalKey so the wrapper can access the dialog's controller text
  final dialogKey = GlobalKey<_NotesEditorDialogState>();
  return showDialog<String?>(
    context: context,
    barrierDismissible: true,
    useRootNavigator: true,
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
  bool _isEditing = false;
  String _savedText = '';
  // Undo stack: list of text states for Cmd+Z-style revert
  final List<String> _undoStack = [];
  // Track previous text length and cursor offset for newline detection in onChanged
  int _previousTextLength = 0;
  int _previousCursorOffset = 0;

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
        // Keep undo stack intact so user can still undo after saving
      });
    }
  }

  /// Undo the last change (Cmd+Z style).
  void _undo() {
    if (_undoStack.length <= 1) return;
    setState(() {
      _undoStack.removeLast();
      _controller.text = _undoStack.last;
    });
  }

  /// Push current text onto the undo stack.
  void _pushUndo() {
    // Avoid duplicate consecutive entries
    if (_undoStack.isEmpty || _undoStack.last != _controller.text) {
      setState(() {
        _undoStack.add(_controller.text);
      });
    }
  }

  /// Whether the current text differs from the saved text.
  bool get _hasUnsavedChanges => _controller.text != _savedText;

  /// Whether undo is available.
  bool get _canUndo => _undoStack.length > 1;

  void _toggleEdit() {
    setState(() {
      _isEditing = !_isEditing;
    });
    if (_isEditing) {
      _focusNode.requestFocus();
    }
  }

  /// Display mode: rendered markdown preview.
  Widget _buildDisplayMode(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = _controller.text.trim();
    if (text.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.note_outlined, size: 64, color: scheme.outline),
            const SizedBox(height: 16),
            Text(
              'No notes yet',
              style: TextStyle(fontSize: 18, color: scheme.outline),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _toggleEdit,
              style: TextButton.styleFrom(
                foregroundColor: scheme.primary,
              ),
              child: const Text(
                'Tap to add notes',
                style: TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MarkdownBody(text: text),
          if (widget.todo != null && widget.repo != null)
            AttachmentsList(todoId: widget.todo!.id, backend: widget.repo!.backend, repo: widget.repo),
        ],
      ),
    );
  }

  /// Edit mode: raw text editor with formatting toolbar.
  Widget _buildEditMode(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          color: scheme.surface,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _FormatButton(icon: Icons.format_bold, label: 'Bold', onPressed: _insertBold),
              const SizedBox(width: 4),
              _FormatButton(icon: Icons.format_italic, label: 'Italic', onPressed: _insertItalic),
              const SizedBox(width: 4),
              _FormatButton(icon: Icons.code, label: 'Inline code', onPressed: _insertInlineCode),
              const SizedBox(width: 4),
              _FormatButton(icon: Icons.code, label: 'Code block', onPressed: _insertCodeBlock, variant: 'block'),
              const SizedBox(width: 8),
              _FormatButton(icon: Icons.format_list_bulleted, label: 'Bullet list', onPressed: _insertBullet),
              const SizedBox(width: 4),
              _FormatButton(icon: Icons.format_list_numbered, label: 'Numbered list', onPressed: _insertNumbered),
              const SizedBox(width: 8),
              _FormatButton(
                icon: Icons.attach_file,
                label: 'Attach file',
                onPressed: widget.todo != null && widget.repo != null ? _attachFile : () {},
              ),
            ],
          ),
        ),
        Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 20),
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              autofocus: true,
              maxLines: null,
              textInputAction: TextInputAction.newline,
              style: TextStyle(
                fontSize: 16,
                height: 1.6,
                color: scheme.onSurface,
              ),
              decoration: InputDecoration(
                hintText: 'Write your notes here…\n\nUse the toolbar above for formatting.',
                hintStyle: const TextStyle(
                  fontSize: 16,
                  height: 1.6,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                contentPadding: const EdgeInsets.all(12),
                filled: true,
                fillColor: scheme.surface,
              ),
              onChanged: (text) {
                _handleTextChanged(text);
              },
            ),
          ),
        ),
      ],
    );
  }

  /// Insert markdown formatting at the cursor or wrap the selected text.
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        mainAxisSize: MainAxisSize.max,
        children: [
          // Drag handle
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
          const SizedBox(height: 8),
          // Header bar
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Text(
                  'Notes',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const Spacer(),
                if (_isEditing && _canUndo)
                  IconButton(
                    icon: Icon(Icons.undo, color: scheme.onSurfaceVariant),
                    onPressed: _undo,
                    tooltip: 'Undo',
                  ),
                if (_isEditing)
                  IconButton(
                    icon: Icon(Icons.check, color: scheme.primary),
                    onPressed: _save,
                    tooltip: 'Save',
                  )
                else
                  IconButton(
                    icon: Icon(Icons.edit, color: scheme.primary),
                    onPressed: _toggleEdit,
                    tooltip: 'Edit',
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          // Content
          Expanded(
            child: _isEditing ? _buildEditMode(context) : _buildDisplayMode(context),
          ),
        ],
      ),
    );
  }
}

/// Rounds the top corners and adds swipe-down-to-close.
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
  /// Get the current text from the dialog's controller via GlobalKey
  String _getCurrentText() {
    return widget.dialogKey.currentState?._controller.text ?? '';
  }

  Future<void> _dismiss() async {
    if (widget.hasUnsavedChanges()) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Unsaved changes'),
          content: const Text('You have unsaved changes. What would you like to do?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('discard'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.red,
              ),
              child: const Text('Discard'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('save'),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (choice == 'save') {
        // Save the current text and close
        final text = _getCurrentText();
        await widget.onSave(text);
        if (mounted) Navigator.of(context).pop();
      } else if (choice == 'discard') {
        if (mounted) Navigator.of(context).pop();
      }
      // If null (cancelled), do nothing
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _dismiss();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          top: true,
          child: GestureDetector(
            onVerticalDragEnd: (details) {
              if (details.primaryVelocity != null && details.primaryVelocity! > 300) {
                _dismiss();
              }
            },
            onTap: () {
              // Tapping the backdrop dismisses the dialog
              _dismiss();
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
      ),
    );
  }
}

/// A single formatting toolbar button.
class _FormatButton extends StatelessWidget {
  const _FormatButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.variant,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final String? variant;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final displayIcon = variant == 'block' ? Icons.density_medium : icon;
    return Tooltip(
      message: label,
      child: IconButton(
        icon: Icon(displayIcon, size: 20, color: scheme.onSurfaceVariant),
        onPressed: onPressed,
        tooltip: label,
        padding: const EdgeInsets.all(8),
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      ),
    );
  }
}

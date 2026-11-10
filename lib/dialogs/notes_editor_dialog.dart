import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Fullscreen dialog for editing task notes/description.
/// Returns the edited text when confirmed, or null if cancelled.
Future<String?> showNotesEditor(
  BuildContext context, {
  String? initialText,
}) {
  return showDialog<String?>(
    context: context,
    barrierDismissible: true,
    fullscreenDialog: true,
    builder: (ctx) => _NotesEditorDialog(
      initialText: initialText ?? '',
    ),
  );
}

class _NotesEditorDialog extends StatefulWidget {
  const _NotesEditorDialog({required this.initialText});

  final String initialText;

  @override
  State<_NotesEditorDialog> createState() => _NotesEditorDialogState();
}

class _NotesEditorDialogState extends State<_NotesEditorDialog> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop(_controller.text);
  }

  void _cancel() {
    Navigator.of(context).pop(null);
  }

  /// Insert markdown formatting at the cursor or wrap the selected text.
  void _insertFormat({required String before, required String after, String? newLineAfter}) {
    final text = _controller.text;
    final selection = _controller.selection;
    final selectedText = selection.textInside(text);

    String result;
    int newCursorPos;

    if (selection.isCollapsed) {
      // No selection — insert the format markers and place cursor between them
      final suffix = newLineAfter != null ? '$after$newLineAfter' : after;
      result = text.replaceRange(
        selection.baseOffset,
        selection.extentOffset,
        '$before$selectedText$after',
      );
      newCursorPos = selection.baseOffset + before.length;
    } else {
      // Wrap selected text
      final suffix = newLineAfter != null ? after + newLineAfter : after;
      result = text.replaceRange(
        selection.baseOffset,
        selection.extentOffset,
        '$before$selectedText$suffix',
      );
      newCursorPos = selection.baseOffset + before.length + selectedText.length + after.length;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: AppColors.text),
          onPressed: _cancel,
          tooltip: 'Cancel',
        ),
        title: const Text(
          'Notes',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _save,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
            ),
            child: const Text(
              'Done',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          /// Formatting toolbar
          Container(
            color: AppColors.surface,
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
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                autofocus: true,
                maxLines: null,
                textInputAction: TextInputAction.newline,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.6,
                  color: AppColors.text,
                ),
                decoration: const InputDecoration(
                  hintText: 'Write your notes here…\n\nUse the toolbar above for formatting.',
                  hintStyle: TextStyle(
                    fontSize: 16,
                    height: 1.6,
                    color: AppColors.muted,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
                onSubmitted: (_) => _save(),
              ),
            ),
          ),
        ],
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
    final displayIcon = variant == 'block' ? Icons.density_medium : icon;
    return Tooltip(
      message: label,
      child: IconButton(
        icon: Icon(displayIcon, size: 20, color: AppColors.textSoft),
        onPressed: onPressed,
        tooltip: label,
        padding: const EdgeInsets.all(8),
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      ),
    );
  }
}

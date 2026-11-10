import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';

import '../theme/app_theme.dart';

/// Renders a markdown string with syntax-highlighted code blocks.
///
/// Detects fenced code blocks (```lang ... ```) and renders them with
/// syntax highlighting using the atom-one-dark theme, similar to Obsidian.
/// Code blocks support copying and fullscreen expansion.
class MarkdownBody extends StatelessWidget {
  const MarkdownBody({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final children = <Widget>[];
    var i = 0;

    // Collect plain text lines, then flush them as a single RichText widget
    final plainBuffer = <String>[];

    void flushPlain() {
      if (plainBuffer.isEmpty) return;
      children.add(_PlainTextBlock(text: plainBuffer.join('\n')));
      plainBuffer.clear();
    }

    while (i < lines.length) {
      final codeMatch = RegExp(r'^```(\w*)').firstMatch(lines[i]);
      if (codeMatch != null) {
        final language = codeMatch.group(1) ?? '';
        final codeLines = <String>[];
        i++; // skip opening ```
        while (i < lines.length && lines[i].trim() != '```') {
          codeLines.add(lines[i]);
          i++;
        }
        i++; // skip closing ```
        final code = codeLines.join('\n');

        flushPlain();
        children.add(const SizedBox(height: 4));
        children.add(CodeBlockWidget(code: code, language: language));
        children.add(const SizedBox(height: 4));
      } else {
        plainBuffer.add(lines[i]);
        i++;
      }
    }

    flushPlain();

    if (children.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

/// A plain text block with inline formatting (bold, inline code).
class _PlainTextBlock extends StatelessWidget {
  const _PlainTextBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    final regex = RegExp(r'(\*\*|`)(.*?)\1');
    int lastEnd = 0;

    for (final match in regex.allMatches(text)) {
      if (match.start > lastEnd) {
        spans.add(
          TextSpan(
            text: text.substring(lastEnd, match.start),
            style: const TextStyle(fontSize: 14, color: AppColors.text),
          ),
        );
      }

      final delimiter = match.group(1)!;
      final content = match.group(2)!;

      if (delimiter == '**') {
        spans.add(
          TextSpan(
            text: content,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.text,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      } else if (delimiter == '`') {
        spans.add(
          TextSpan(
            text: content,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.accent,
              fontFamily: 'monospace',
              backgroundColor: AppColors.card,
            ),
          ),
        );
      }

      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(lastEnd),
          style: const TextStyle(fontSize: 14, color: AppColors.text),
        ),
      );
    }

    return RichText(
      text: TextSpan(children: spans),
    );
  }
}

/// A syntax-highlighted code block with copy and expand actions.
class CodeBlockWidget extends StatelessWidget {
  const CodeBlockWidget({super.key, required this.code, required this.language});

  final String code;
  final String language;

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Code copied'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _expand(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => _CodeBlockFullscreenDialog(code: code, language: language),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xff282c34),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header bar with language and actions
          Row(
            children: [
              if (language.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6),
                  child: Text(
                    language,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.copy, size: 18, color: AppColors.muted),
                tooltip: 'Copy code',
                onPressed: () => _copy(context),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
              ),
              IconButton(
                icon: const Icon(Icons.open_in_full, size: 18, color: AppColors.muted),
                tooltip: 'Fullscreen',
                onPressed: () => _expand(context),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          // Highlighted code
          HighlightView(
            code,
            language: language,
            theme: atomOneDarkTheme,
            padding: const EdgeInsets.all(12),
            textStyle: const TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Fullscreen dialog for viewing and copying code blocks.
class _CodeBlockFullscreenDialog extends StatelessWidget {
  const _CodeBlockFullscreenDialog({required this.code, required this.language});

  final String code;
  final String language;

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Code copied'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.card,
      child: Stack(
        children: [
          Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    if (language.isNotEmpty)
                      Text(
                        language,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _copy(context),
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Copy'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Close'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.border),
              // Scrollable code content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    code,
                    style: const TextStyle(
                      fontSize: 13,
                      fontFamily: 'monospace',
                      height: 1.5,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

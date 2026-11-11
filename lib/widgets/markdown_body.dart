import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';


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
        final headingMatch = RegExp(r'^(#{1,6})\s+(.*)').firstMatch(lines[i]);
        if (headingMatch != null) {
          flushPlain();
          final level = headingMatch.group(1)!.length;
          final content = headingMatch.group(2)!;
          children.add(SizedBox(height: level <= 2 ? 12 : 8));
          children.add(HeadingBlock(level: level, text: content));
          children.add(SizedBox(height: level <= 2 ? 8 : 4));
        } else {
          plainBuffer.add(lines[i]);
        }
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

/// A heading block with size and weight based on the heading level.
class HeadingBlock extends StatelessWidget {
  const HeadingBlock({super.key, required this.level, required this.text});

  final int level;
  final String text;

  TextStyle _styleForLevel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = TextStyle(color: scheme.onSurface, fontWeight: FontWeight.bold);

    switch (level) {
      case 1:
        return base.copyWith(fontSize: 28, height: 1.3);
      case 2:
        return base.copyWith(fontSize: 24, height: 1.3);
      case 3:
        return base.copyWith(fontSize: 20, height: 1.3);
      case 4:
        return base.copyWith(fontSize: 18, height: 1.3);
      case 5:
        return base.copyWith(fontSize: 16, height: 1.3);
      case 6:
        return base.copyWith(fontSize: 14, height: 1.3, color: scheme.onSurfaceVariant);
      default:
        return base;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Text(text, style: _styleForLevel(context));
  }
}

/// A plain text block with inline formatting (bold, italic, inline code).
class _PlainTextBlock extends StatelessWidget {
  const _PlainTextBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spans = <InlineSpan>[];
    // Match bold (**), italic (*), and inline code (`) — order matters: ** before *
    final regex = RegExp(r'(\*\*|\*|`)(.*?)\1');
    int lastEnd = 0;

    for (final match in regex.allMatches(text)) {
      if (match.start > lastEnd) {
        spans.add(
          TextSpan(
            text: text.substring(lastEnd, match.start),
            style: TextStyle(fontSize: 14, color: scheme.onSurface),
          ),
        );
      }

      final delimiter = match.group(1)!;
      final content = match.group(2)!;

      if (delimiter == '**') {
        spans.add(
          TextSpan(
            text: content,
            style: TextStyle(
              fontSize: 14,
              color: scheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      } else if (delimiter == '*') {
        spans.add(
          TextSpan(
            text: content,
            style: TextStyle(
              fontSize: 14,
              color: scheme.onSurface,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (delimiter == '`') {
        spans.add(
          TextSpan(
            text: content,
            style: TextStyle(
              fontSize: 13,
              color: scheme.secondary,
              fontFamily: 'monospace',
              backgroundColor: scheme.surfaceContainerHighest,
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
          style: TextStyle(fontSize: 14, color: scheme.onSurface),
        ),
      );
    }

    return RichText(
      text: TextSpan(children: spans),
    );
  }
}

/// A single-line markdown preview that renders inline formatting (bold, italic,
/// inline code) and strips heading/code block syntax for compact displays like
/// task card body previews.
class MarkdownBodyPreview extends StatelessWidget {
  const MarkdownBodyPreview({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Take the first non-empty line and strip heading/code block markers
    String line = '';
    for (final l in text.split('\n')) {
      final trimmed = l.trim();
      if (trimmed.isNotEmpty) {
        line = trimmed;
        break;
      }
    }
    // Strip heading markers (e.g. "### Hello" → "Hello")
    line = line.replaceFirst(RegExp(r'^#{1,6}\s+'), '');
    // Strip code block fences
    line = line.replaceFirst(RegExp(r'^```\w*\s*'), '');
    // Strip trailing fences
    line = line.replaceAll(RegExp(r'\s*```\s*$'), '');

    final spans = <InlineSpan>[];
    final regex = RegExp(r'(\*\*|\*|`)(.*?)\1');
    int lastEnd = 0;

    for (final match in regex.allMatches(line)) {
      if (match.start > lastEnd) {
        spans.add(
          TextSpan(
            text: line.substring(lastEnd, match.start),
            style: const TextStyle(fontSize: 12.5),
          ),
        );
      }

      final delimiter = match.group(1)!;
      final content = match.group(2)!;

      if (delimiter == '**') {
        spans.add(
          TextSpan(
            text: content,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      } else if (delimiter == '*') {
        spans.add(
          TextSpan(
            text: content,
            style: TextStyle(
              fontSize: 12.5,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (delimiter == '`') {
        spans.add(
          TextSpan(
            text: content,
            style: TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
            ),
          ),
        );
      }

      lastEnd = match.end;
    }

    if (lastEnd < line.length) {
      spans.add(
        TextSpan(
          text: line.substring(lastEnd),
          style: const TextStyle(fontSize: 12.5),
        ),
      );
    }

    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: TextStyle(color: scheme.onSurfaceVariant),
        children: spans,
      ),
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
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      useRootNavigator: true,
      builder: (ctx) => _CodeBlockFullscreenWrapper(
        child: _CodeBlockFullscreenDialog(code: code, language: language),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.outline,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.copy, size: 18, color: scheme.outline),
                tooltip: 'Copy code',
                onPressed: () => _copy(context),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
              ),
              IconButton(
                icon: Icon(Icons.open_in_full, size: 18, color: scheme.outline),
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

/// Rounds the top corners and adds swipe-down-to-close.
class _CodeBlockFullscreenWrapper extends StatefulWidget {
  const _CodeBlockFullscreenWrapper({required this.child});
  final Widget child;

  @override
  State<_CodeBlockFullscreenWrapper> createState() => _CodeBlockFullscreenWrapperState();
}

class _CodeBlockFullscreenWrapperState extends State<_CodeBlockFullscreenWrapper> {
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
                  color: scheme.surfaceContainerHighest,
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
    final scheme = Theme.of(context).colorScheme;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + viewInsets),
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
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _copy(context),
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy'),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.secondary,
                ),
              ),
            ],
          ),
          if (language.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              language,
              style: TextStyle(
                fontSize: 14,
                color: scheme.outline,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Divider(height: 1, color: scheme.outlineVariant),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                code,
                style: TextStyle(
                  fontSize: 13,
                  fontFamily: 'monospace',
                  height: 1.5,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

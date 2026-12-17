import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';

import 'stv.dart';

/// Lightweight Markdown renderer for task notes (SteviaSource look):
/// Fira 15/22 paragraphs, Hack headings, square bullets, numbered lists,
/// inline `**bold**`, `*italic*`, `` `code` ``, and fenced code blocks
/// (raised cell, Hack, atom-one-dark syntax colours as in Obsidian).
class MarkdownBody extends StatelessWidget {
  const MarkdownBody({super.key, required this.text});

  final String text;

  static final _bullet = RegExp(r'^(\s*)[-*+]\s+(.*)$');
  static final _numbered = RegExp(r'^(\s*)(\d+)[.)]\s+(.*)$');
  static final _heading = RegExp(r'^(#{1,6})\s+(.*)');
  static final _fence = RegExp(r'^```(\w*)');

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final children = <Widget>[];
    final para = <String>[];
    var i = 0;

    void flush() {
      if (para.isEmpty) return;
      final t = para.join('\n').trimRight();
      para.clear();
      if (t.trim().isEmpty) {
        children.add(const SizedBox(height: 8));
        return;
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: InlineMarkdown(text: t, style: Stv.sansStyle(15, height: 22 / 15)),
      ));
    }

    while (i < lines.length) {
      final line = lines[i];
      final fence = _fence.firstMatch(line);
      if (fence != null) {
        flush();
        final language = fence.group(1) ?? '';
        final code = <String>[];
        i++;
        while (i < lines.length && lines[i].trim() != '```') {
          code.add(lines[i]);
          i++;
        }
        i++;
        children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: CodeBlockWidget(code: code.join('\n'), language: language),
        ));
        continue;
      }
      final h = _heading.firstMatch(line);
      final b = _bullet.firstMatch(line);
      final n = _numbered.firstMatch(line);
      if (h != null) {
        flush();
        children.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: HeadingBlock(level: h.group(1)!.length, text: h.group(2)!),
        ));
      } else if (b != null) {
        flush();
        children.add(_ListLine(indent: b.group(1)!.length, marker: null, text: b.group(2)!));
      } else if (n != null) {
        flush();
        children.add(_ListLine(indent: n.group(1)!.length, marker: '${n.group(2)}.', text: n.group(3)!));
      } else if (line.trim().isEmpty) {
        flush();
      } else {
        para.add(line);
      }
      i++;
    }
    flush();
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

class _ListLine extends StatelessWidget {
  const _ListLine({required this.indent, required this.marker, required this.text});
  final int indent;
  final String? marker;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 2.0 + indent * 8, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: marker == null ? 16 : 24,
            child: marker == null
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Container(width: 6, height: 6, color: Stv.grey300),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(marker!, style: Stv.monoStyle(13, color: Stv.grey300)),
                  ),
          ),
          Expanded(child: InlineMarkdown(text: text, style: Stv.sansStyle(15, color: Stv.grey300, height: 22 / 15))),
        ],
      ),
    );
  }
}

class HeadingBlock extends StatelessWidget {
  const HeadingBlock({super.key, required this.level, required this.text});

  final int level;
  final String text;

  @override
  Widget build(BuildContext context) {
    final size = switch (level) { 1 => 22.0, 2 => 19.0, 3 => 17.0, _ => 15.0 };
    if (level >= 4) return Caps(text, size: 12, color: Stv.grey300, maxLines: null);
    return Text(text, style: Stv.sansStyle(size, weight: FontWeight.w600));
  }
}

/// Inline `**bold**`, `*italic*` and `` `code` `` on top of [style].
class InlineMarkdown extends StatelessWidget {
  const InlineMarkdown({super.key, required this.text, required this.style, this.maxLines});

  final String text;
  final TextStyle style;
  final int? maxLines;

  static final _inline = RegExp(r'(\*\*|\*|`)(.+?)\1');

  static List<InlineSpan> spans(String text, TextStyle style) {
    final out = <InlineSpan>[];
    var last = 0;
    for (final m in _inline.allMatches(text)) {
      if (m.start > last) out.add(TextSpan(text: text.substring(last, m.start)));
      final content = m.group(2)!;
      switch (m.group(1)) {
        case '**':
          out.add(TextSpan(text: content, style: const TextStyle(fontWeight: FontWeight.w600)));
        case '*':
          out.add(TextSpan(text: content, style: const TextStyle(fontStyle: FontStyle.italic)));
        default:
          out.add(TextSpan(
            text: content,
            style: Stv.monoStyle((style.fontSize ?? 15) - 2, color: Stv.paper).copyWith(backgroundColor: Stv.raised),
          ));
      }
      last = m.end;
    }
    if (last < text.length) out.add(TextSpan(text: text.substring(last)));
    return out;
  }

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(style: style, children: spans(text, style)),
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
      );
}

/// First non-empty line of the notes, one line, grey (used in previews).
class MarkdownBodyPreview extends StatelessWidget {
  const MarkdownBodyPreview({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    var line = text.split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => '');
    line = line
        .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
        .replaceFirst(RegExp(r'^```\w*\s*'), '')
        .replaceAll(RegExp(r'\s*```\s*$'), '');
    return InlineMarkdown(text: line, maxLines: 1, style: Stv.sansStyle(13, color: Stv.grey300));
  }
}

/// atom-one-dark token colours on the raised cell (no own background).
final Map<String, TextStyle> _codeTheme = {
  ...atomOneDarkTheme,
  'root': const TextStyle(backgroundColor: Colors.transparent, color: Stv.paper),
};

/// Fenced code block: raised cell, Hack language label, copy and
/// fullscreen buttons, highlighted Hack 13 code.
class CodeBlockWidget extends StatelessWidget {
  const CodeBlockWidget({super.key, required this.code, required this.language});

  final String code;
  final String language;

  static void copy(BuildContext context, String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(stvSnackBar('Code copied', duration: const Duration(seconds: 1)));
  }

  void _expand(BuildContext context) {
    showStvSheet<void>(
      context,
      fullHeight: true,
      builder: (_) => StvSheetFrame(
        title: language.isEmpty ? 'Code' : language,
        expand: true,
        trailing: StvIconButton(StvGlyph.copy, tooltip: 'Copy code', size: 16, color: Stv.grey300,
            onPressed: () => copy(context, code)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Stv.x),
          child: SelectableText(code, style: Stv.monoStyle(13, color: Stv.paper, height: 1.6)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Stv.raised,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                const SizedBox(width: 14),
                Expanded(child: Text(Stv.caps(language), style: Stv.monoStyle(10, color: Stv.grey500, ls: 6))),
                StvIconButton(StvGlyph.copy, tooltip: 'Copy code', size: 14, color: Stv.grey500, box: 40,
                    onPressed: () => copy(context, code)),
                StvIconButton(StvGlyph.full, tooltip: 'Fullscreen', size: 14, color: Stv.grey500, box: 40,
                    onPressed: () => _expand(context)),
                const SizedBox(width: 4),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: HighlightView(
              code,
              language: language.isEmpty ? 'plaintext' : language,
              theme: _codeTheme,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              textStyle: Stv.monoStyle(13, color: Stv.paper, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

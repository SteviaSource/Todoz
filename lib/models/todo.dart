import 'dart:io';
import 'dart:math';

/// A single todo, persisted as one Markdown file with YAML frontmatter.
///
/// ```markdown
/// ---
/// id: k3x9qm
/// title: Buy milk
/// category: Personal
/// due: 2026-11-01
/// completed: false
/// created: 2026-10-31T17:40:00.000
/// updated: 2026-10-31T18:02:11.000
/// ---
/// Free-form Markdown notes…
/// ```
class Todo {
  Todo({
    required this.id,
    required this.title,
    this.body = '',
    this.category = '',
    this.due,
    this.completed = false,
    required this.created,
    required this.updated,
  });

  final String id;
  final String title;
  final String body;
  final String category;
  final DateTime? due;
  final bool completed;
  final DateTime created;
  final DateTime updated;

  Todo copyWith({
    String? id,
    String? title,
    String? body,
    String? category,
    bool? completed,
    DateTime? created,
    DateTime? updated,
  }) {
    return Todo(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      category: category ?? this.category,
      due: this.due,
      completed: completed ?? this.completed,
      created: created ?? this.created,
      updated: updated ?? this.updated,
    );
  }

  static String newId() {
    final rnd = Random.secure();
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    return List.generate(6, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  /// File-system friendly slug used as the note name in Obsidian.
  String get slug {
    final s = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return s.isEmpty ? 'task' : (s.length > 40 ? s.substring(0, 40) : s);
  }

  String get fileName => '${slug}-$id.md';

  // ------------------------------------------------------------------ parse

  static String _unquote(String v) {
    var t = v.trim();
    if (t.length >= 2 && t.startsWith('"') && t.endsWith('"')) {
      t = t.substring(1, t.length - 1).replaceAll(r'\"', '"');
    }
    return t;
  }

  static DateTime? _parseDate(String? v) {
    if (v == null || v.isEmpty) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(v.trim());
    if (m == null) return null;
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  /// Parse a todo from Markdown text. [fallback] (e.g. the file mtime) is
  /// used when frontmatter timestamps are missing.
  ///
  /// Returns null-safe fields: a missing `id` stays empty — callers decide
  /// what to do (e.g. recover it from the file name).
  static Todo parse(String md, {DateTime? fallback, String? id}) {
    final text = md.trim();
    final front = <String, String>{};
    var body = text;
    var hasId = false;

    if (text.startsWith('---')) {
      final lines = text.split('\n');
      int end = -1;
      for (var i = 1; i < lines.length; i++) {
        if (lines[i].trim() == '---') {
          end = i;
          break;
        }
      }
      if (end > 0) {
        for (var i = 1; i < end; i++) {
          final line = lines[i];
          final idx = line.indexOf(':');
          if (idx <= 0) continue;
          final key = line.substring(0, idx).trim();
          final value = _unquote(line.substring(idx + 1));
          if (key.isNotEmpty) front[key] = value;
        }
        hasId = front['id'] != null && front['id']!.isNotEmpty;
        body = lines.sublist(end + 1).join('\n').trim();
      }
    }

    final now = fallback ?? DateTime.now();
    return Todo(
      id: hasId ? front['id']! : (id ?? newId()),
      title: front['title']?.isNotEmpty == true
          ? front['title']!
          : 'Untitled ${now.toIso8601String().substring(0, 10)}',
      body: body,
      category: front['category'] ?? '',
      due: _parseDate(front['due']),
      completed: front['completed'] == 'true',
      created: DateTime.tryParse(front['created'] ?? '') ?? now,
      updated: DateTime.tryParse(front['updated'] ?? '') ?? now,
    );
  }

  /// Parse a todo from a file on disk. Falls back to the file name
  /// (`<slug>-<id>.md`) when the frontmatter has no id, and to the file
  /// mtime when it has no timestamps.
  static Todo fromFile(File file) {
    final md = file.readAsStringSync();
    DateTime mtime;
    try {
      mtime = file.statSync().modified;
    } catch (_) {
      mtime = DateTime.now();
    }
    final todo = parse(md, fallback: mtime);

    // Recover a missing id from the file name.
    if (!md.contains(RegExp(r'(?m)^\s*id:'))) {
      final base = file.uri.pathSegments.last.replaceAll(RegExp(r'\.md$'), '');
      final dash = base.lastIndexOf('-');
      if (dash >= 0) {
        return todo.copyWith(id: base.substring(dash + 1));
      }
    }
    return todo;
  }

  // -------------------------------------------------------------- serialize

  static String _escape(String v) {
    final t = v.trim();
    if (t.isEmpty) return '""';
    if (t.contains(RegExp(r'["\n:]', multiOption: RegExpOption.multiLine)) ||
        t != t.trim()) {
      return '"${t.replaceAll('"', r'\"')}"';
    }
    return t;
  }

  String toMarkdown() {
    final buf = StringBuffer()
      ..writeln('---')
      ..writeln('id: $id')
      ..writeln('title: ${_escape(title)}')
      ..writeln('category: ${_escape(category)}')
      ..writeln(
        'due: ${due == null ? '""' : due!.toIso8601String().substring(0, 10)}',
      )
      ..writeln('completed: $completed')
      ..writeln('created: ${created.toIso8601String()}')
      ..writeln('updated: ${updated.toIso8601String()}')
      ..writeln('---');
    if (body.trim().isNotEmpty) {
      buf.writeln();
      buf.writeln(body.trim());
    }
    return buf.toString();
  }
}

import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Urgency / importance level of a todo.
///
/// Displayed as a badge pill and used to sort the main list:
/// `TODAY` > `HIGH` > `MEDIUM` > `LOW` > `None`.
enum TodoPriority {
  none,
  low,
  medium,
  high,
  today;

  /// Parses a frontmatter value (`low`, `HIGH`, …). Returns null when the
  /// value is missing or unknown so callers can fall back to [TodoPriority.none].
  static TodoPriority? tryParse(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    for (final p in TodoPriority.values) {
      if (p.name == normalized) return p;
    }
    return null;
  }

  /// Badge label: `None`, `LOW`, `MEDIUM`, `HIGH`, `TODAY`.
  String get label => name.toUpperCase();

  /// Lower value = more urgent. Sorts first in the main list.
  int get rank => switch (this) {
        TodoPriority.today => 0,
        TodoPriority.high => 1,
        TodoPriority.medium => 2,
        TodoPriority.low => 3,
        TodoPriority.none => 4,
      };

  /// Badge pill color for this priority.
  Color get badgeColor {
    switch (this) {
      case TodoPriority.low:
        return AppColors.blue;
      case TodoPriority.medium:
        return AppColors.accent;
      case TodoPriority.high:
        return AppColors.orange;
      case TodoPriority.today:
        return AppColors.red;
      case TodoPriority.none:
        return AppColors.muted;
    }
  }

  /// Text color that reads well on top of the (lighter) badge hues.
  Color get badgeTextColor {
    if (this == TodoPriority.medium || this == TodoPriority.low) {
      return Colors.black87;
    }
    return Colors.white;
  }
}

/// A single todo, persisted as one Markdown file with YAML frontmatter.
///
/// ```markdown
/// ---
/// id: k3x9qm
/// title: Buy milk
/// category: Personal
/// priority: low
/// space: Private
/// due: 2026-11-01
/// reminders: 15,30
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
    this.priority = TodoPriority.none,
    this.space = 'Private',
    this.reminders = const [],
    this.completed = false,
    required this.created,
    required this.updated,
  });

  final String id;
  final String title;

  /// Free-form Markdown notes for the task.
  final String body;

  /// Free-form category label (legacy, free-text).
  final String category;

  /// Due date; carries an optional time-of-day (hour/minute precision) when
  /// set (e.g. `2026-11-02T09:30:00`). Date-only todos parse to midnight.
  final DateTime? due;

  /// Urgency / importance badge value.
  final TodoPriority priority;

  /// Owner space of the task (e.g. `Private`, `Work`).
  final String space;

  /// Reminder offsets in minutes before the due date.
  /// E.g. [15, 30] means "remind 15m and 30m before due".
  final List<int> reminders;

  final bool completed;
  final DateTime created;
  final DateTime updated;

  /// Whether this task is past its due date and not yet completed.
  bool get isOverdue => due != null && !completed && due!.isBefore(DateTime.now());

  /// Effective reminder offsets for this task.
  ///
  /// User-configured reminders ([reminders]) take precedence. When the task
  /// has a due date but no explicit reminders, it defaults to a single
  /// at-due-time reminder (`0` = notify when the time/date is reached).
  /// Undated tasks get no reminders.
  List<int> get effectiveReminders {
    if (reminders.isNotEmpty) return reminders;
    return due != null ? const [0] : const [];
  }

  Todo copyWith({
    String? id,
    String? title,
    String? body,
    String? category,
    DateTime? due,
    TodoPriority? priority,
    String? space,
    List<int>? reminders,
    bool? completed,
    DateTime? created,
    DateTime? updated,
  }) {
    return Todo(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      category: category ?? this.category,
      due: due ?? this.due,
      priority: priority ?? this.priority,
      space: space ?? this.space,
      reminders: reminders ?? this.reminders,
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

  String get fileName => '$slug-$id.md';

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
    final t = v.trim();
    // Accepts both date-only (`2026-11-02`) and date-time values
    // (`2026-11-02T09:30:00`), defaulting the time to 00:00:00.
    final iso = DateTime.tryParse(t);
    if (iso != null) return iso;
    final m =
        RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2}))?').firstMatch(t);
    if (m == null) return null;
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.tryParse(m.group(4) ?? '') ?? 0,
      int.tryParse(m.group(5) ?? '') ?? 0,
    );
  }

  /// Parse reminder offsets from frontmatter (comma-separated minutes).
  static List<int> _parseReminders(String? raw) {
    if (raw == null || raw.trim().isEmpty) return [];
    final offsets = <int>[];
    for (final part in raw.split(',')) {
      final minutes = int.tryParse(part.trim());
      if (minutes != null && minutes > 0) {
        offsets.add(minutes);
      }
    }
    return offsets;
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
      priority: TodoPriority.tryParse(front['priority']) ?? TodoPriority.none,
      space: (front['space'] ?? '').isNotEmpty ? front['space']! : 'Private',
      reminders: _parseReminders(front['reminders']),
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
    if (!md.contains(RegExp(r'^\s*id:', multiLine: true))) {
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
    if (t.contains('"') || t.contains(':') || t.contains('\n') || t != t.trim()) {
      return '"${t.replaceAll('"', r'\"')}"';
    }
    return t;
  }

  /// Formats the due date for the frontmatter: date-only when the time is
  /// midnight, full ISO-8601 date-time when a time-of-day was set.
  static String _formatDue(DateTime? due) {
    if (due == null) return '""';
    final isDateOnly = due.hour == 0 && due.minute == 0 && due.second == 0 && due.millisecond == 0;
    final iso = due.toIso8601String();
    return isDateOnly ? iso.substring(0, 10) : iso;
  }

  String toMarkdown() {
    final buf = StringBuffer()
      ..writeln('---')
      ..writeln('id: $id')
      ..writeln('title: ${_escape(title)}')
      ..writeln('category: ${_escape(category)}')
      ..writeln('priority: ${priority.name}')
      ..writeln('space: ${_escape(space)}')
      ..writeln('due: ${_formatDue(due)}')
      ..writeln('reminders: ${reminders.isEmpty ? '""' : reminders.join(',')}')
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

  // ------------------------------------------------------------ comparison

  /// Primary: open tasks first, then overdue tasks first (regardless of
  /// priority), then by priority (TODAY > HIGH > MEDIUM > LOW > None),
  /// then by due date/time (tasks with a specific time sort before date-only
  /// or no-due tasks; earlier times first).
  /// Completed tasks sink to the bottom.
  static int compareForDisplay(Todo a, Todo b) {
    if (a.completed != b.completed) {
      return a.completed ? 1 : -1;
    }
    // Overdue incomplete tasks always come first.
    if (a.isOverdue != b.isOverdue) {
      return a.isOverdue ? -1 : 1;
    }
    final byPriority = a.priority.rank.compareTo(b.priority.rank);
    if (byPriority != 0) return byPriority;
    // Within the same priority, tasks with a specific due time beat date-only
    // or no-due tasks. A "specific time" means the due datetime has a
    // non-midnight hour/minute.
    final aHasTime = _hasSpecificTime(a.due);
    final bHasTime = _hasSpecificTime(b.due);
    if (aHasTime != bHasTime) {
      return aHasTime ? -1 : 1;
    }
    // Both have a specific time (or both don't) — fall back to due date order.
    final aDue = a.due;
    final bDue = b.due;
    if (aDue == null && bDue == null) {
      return b.updated.compareTo(a.updated);
    }
    if (aDue == null) return 1;
    if (bDue == null) return -1;
    final byDue = aDue.compareTo(bDue);
    if (byDue != 0) return byDue;
    return b.updated.compareTo(a.updated);
  }

  /// Whether the due date carries an explicit time-of-day (not midnight).
  static bool _hasSpecificTime(DateTime? due) {
    if (due == null) return false;
    return due.hour != 0 || due.minute != 0;
  }
}

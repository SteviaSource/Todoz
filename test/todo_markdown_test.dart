import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/theme/app_theme.dart';

void main() {
  group('Todo markdown round-trip', () {
    test('preserves all fields', () {
      final due = DateTime(2026, 11, 2);
      final created = DateTime(2026, 10, 31, 17, 40);
      final updated = DateTime(2026, 10, 31, 18, 2);
      final todo = Todo(
        id: 'k3x9qm',
        title: 'Buy milk & eggs',
        body: 'The **blue** one, 2L.\n\n- on the way home',
        category: 'Personal',
        due: due,
        completed: true,
        created: created,
        updated: updated,
      );

      final md = todo.toMarkdown();
      expect(md, contains('title: Buy milk & eggs'));
      expect(md, contains('due: 2026-11-02'));
      expect(md, contains('completed: true'));
      expect(md, contains('**blue** one, 2L'));

      final back = Todo.parse(md, fallback: created);
      expect(back.id, todo.id);
      expect(back.title, todo.title);
      expect(back.body, todo.body);
      expect(back.category, 'Personal');
      expect(back.due, due);
      expect(back.completed, true);
      expect(back.created, created);
      expect(back.updated, updated);
    });

    test('title with colon and quotes survives', () {
      final todo = Todo(
        id: 'abc123',
        title: 'Meeting: "sprint" review',
        created: DateTime(2026, 1, 1),
        updated: DateTime(2026, 1, 1),
      );
      final back = Todo.parse(todo.toMarkdown(),
          fallback: todo.created, id: 'abc123');
      expect(back.title, 'Meeting: "sprint" review');
    });

    test('empty body stays empty', () {
      final todo = Todo(
        id: 'xyz789',
        title: 'No notes',
        created: DateTime(2026, 1, 1),
        updated: DateTime(2026, 1, 1),
      );
      final back = Todo.parse(todo.toMarkdown(),
          fallback: todo.created, id: 'xyz789');
      expect(back.body, isEmpty);
    });

    test('hand-written note without frontmatter is readable', () {
      const md = 'Just a plain note about paying rent.';
      final back = Todo.parse(md,
          fallback: DateTime(2026, 6, 1, 12), id: 'manual01');
      expect(back.id, 'manual01');
      expect(back.body, 'Just a plain note about paying rent.');
      expect(back.title, startsWith('Untitled 2026-06-01'));
      expect(back.created, DateTime(2026, 6, 1, 12));
    });

    test('file name is stable slug + id', () {
      final todo = Todo(
        id: 'k3x9qm',
        title: 'Buy  Milk!!',
        created: DateTime(2026, 1, 1),
        updated: DateTime(2026, 1, 1),
      );
      expect(todo.fileName, 'buy-milk-k3x9qm.md');
    });

    test('priority, space and due-with-time round-trip', () {
      final todo = Todo(
        id: 'p1x2y3',
        title: 'Ship it',
        body: 'Ship notes',
        category: 'Dev',
        priority: TodoPriority.high,
        space: 'Work',
        due: DateTime(2026, 11, 2, 9, 30),
        created: DateTime(2026, 11, 1),
        updated: DateTime(2026, 11, 1, 8),
      );

      final md = todo.toMarkdown();
      expect(md, contains('priority: high'));
      expect(md, contains('space: Work'));
      expect(md, contains('due: 2026-11-02T09:30:00.000'));

      final back = Todo.parse(md, fallback: todo.created);
      expect(back.priority, TodoPriority.high);
      expect(back.space, 'Work');
      expect(back.due, DateTime(2026, 11, 2, 9, 30));
    });

    test('defaults for missing frontmatter', () {
      final todo = Todo(id: 'x1x2x3', title: 'Bare task', created: DateTime(2026, 1, 1), updated: DateTime(2026, 1, 1));
      expect(todo.priority, TodoPriority.none);
      expect(todo.space, 'Private');
      expect(todo.due, isNull);

      final back = Todo.parse(todo.toMarkdown(), fallback: todo.created);
      expect(back.priority, TodoPriority.none);
      expect(back.space, 'Private');
      expect(back.due, isNull);
    });
  });

  group('TodoPriority', () {
    test('parses case-insensitive frontmatter values', () {
      expect(TodoPriority.tryParse('high'), TodoPriority.high);
      expect(TodoPriority.tryParse('HIGH'), TodoPriority.high);
      expect(TodoPriority.tryParse(' low '), TodoPriority.low);
      expect(TodoPriority.tryParse(''), isNull);
      expect(TodoPriority.tryParse(null), isNull);
      expect(TodoPriority.tryParse('bogus'), isNull);
    });

    test('ranks today above high above medium above low above none', () {
      expect(TodoPriority.values.map((p) => p.rank).toList(),
          [4, 3, 2, 1, 0]);
      expect(TodoPriority.today.rank < TodoPriority.high.rank, isTrue);
      expect(TodoPriority.high.rank < TodoPriority.medium.rank, isTrue);
      expect(TodoPriority.medium.rank < TodoPriority.low.rank, isTrue);
      expect(TodoPriority.low.rank < TodoPriority.none.rank, isTrue);
    });

    test('badge colors follow the urgency palette', () {
      expect(TodoPriority.none.badgeColor, AppColors.muted);
      expect(TodoPriority.low.badgeColor, AppColors.blue);
      expect(TodoPriority.medium.badgeColor, AppColors.accent);
      expect(TodoPriority.high.badgeColor, AppColors.orange);
      expect(TodoPriority.today.badgeColor, AppColors.red);
      expect(TodoPriority.low.badgeTextColor, Colors.black87);
      expect(TodoPriority.medium.badgeTextColor, Colors.black87);
      expect(TodoPriority.high.badgeTextColor, Colors.white);
      expect(TodoPriority.today.badgeTextColor, Colors.white);
    });
  });

  group('Todo.compareForDisplay', () {
    Todo make({
      required String id,
      TodoPriority priority = TodoPriority.none,
      DateTime? due,
      bool completed = false,
      DateTime? updated,
    }) {
      final now = DateTime(2026, 11, 1, 9);
      return Todo(
        id: id,
        title: 'Task $id',
        priority: priority,
        due: due,
        completed: completed,
        created: now,
        updated: updated ?? now,
      );
    }

    test('open tasks come before completed ones', () {
      final open = make(id: 'o1');
      final done = make(id: 'd1', completed: true);
      expect(Todo.compareForDisplay(open, done), isNegative);
      expect(Todo.compareForDisplay(done, open), isPositive);
    });

    test('sorts by priority before due date', () {
      final low = make(id: 'l1', priority: TodoPriority.low, due: DateTime(2026, 12, 1));
      final high = make(id: 'h1', priority: TodoPriority.high, due: DateTime(2026, 11, 15));
      expect(Todo.compareForDisplay(high, low), isNegative);
    });

    test('overdue tasks come before non-overdue regardless of priority', () {
      // Relative to now: fixed dates turn "not overdue" into overdue over time.
      final now = DateTime.now();
      final overdueLow = make(
          id: 'ol', priority: TodoPriority.low, due: now.subtract(const Duration(days: 60)));
      final notOverdueHigh =
          make(id: 'nh', priority: TodoPriority.high, due: now.add(const Duration(days: 30)));
      expect(Todo.compareForDisplay(overdueLow, notOverdueHigh), isNegative);
    });

    test('sorts by due time within the same priority', () {
      final earlier = make(id: 'e1', due: DateTime(2026, 11, 1, 8));
      final later = make(id: 'l1', due: DateTime(2026, 11, 1, 17));
      expect(Todo.compareForDisplay(earlier, later), isNegative);
    });

    test('tasks with specific time sort before date-only tasks at same priority', () {
      final withTime = make(id: 'wt', priority: TodoPriority.medium, due: DateTime(2026, 12, 1, 9, 30));
      final dateOnly = make(id: 'do', priority: TodoPriority.medium, due: DateTime(2026, 12, 1));
      expect(Todo.compareForDisplay(withTime, dateOnly), isNegative);
    });

    test('tasks with specific time sort before no-due tasks at same priority', () {
      final withTime = make(id: 'wt', priority: TodoPriority.medium, due: DateTime(2026, 12, 1, 9, 30));
      final noDue = make(id: 'nd', priority: TodoPriority.medium);
      expect(Todo.compareForDisplay(withTime, noDue), isNegative);
    });
  });
}

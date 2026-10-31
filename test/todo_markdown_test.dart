import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';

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
  });
}

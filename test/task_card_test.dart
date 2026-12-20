import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/theme/app_theme.dart';
import 'package:todoz/widgets/stv.dart';
import 'package:todoz/widgets/task_card.dart';

void main() {
  Todo buildTodo({
    TodoPriority priority = TodoPriority.none,
    String category = '',
    DateTime? due,
    bool completed = false,
  }) {
    final now = DateTime.now();
    return Todo(
      id: 'abc123',
      title: 'Seeded task',
      body: 'Some notes',
      category: category,
      priority: priority,
      due: due,
      completed: completed,
      created: now,
      updated: now,
    );
  }

  Widget wrap(Widget child) => MaterialApp(
    theme: appTheme(),
    home: Scaffold(body: child),
  );

  testWidgets('TaskCard renders priority badge and due chip', (tester) async {
    final now = DateTime.now();
    final todo = buildTodo(
      priority: TodoPriority.high,
      category: 'Home',
      due: DateTime(now.year, now.month, now.day + 7, 9, 30),
    );

    await tester.pumpWidget(wrap(TaskCard(todo: todo, onToggle: () {}, onDelete: (todo) async => false, onTap: () {})));

    expect(find.text('Seeded task'), findsOneWidget);
    // Priority is three cells (semantics label), the category sits in the meta line.
    expect(find.byWidgetPredicate((w) => w is PriorityCells && w.priority == TodoPriority.high), findsOneWidget);
    expect(find.textContaining('HOME'), findsOneWidget);
    // Due date is 7 days from now, so the chip shows the formatted date
    expect(find.textContaining('9:30 AM'), findsOneWidget);
  });

  testWidgets('TaskCard shows OVERDUE badge for overdue tasks', (tester) async {
    final now = DateTime.now();
    // Due at the start of today: always in the past, so the task is overdue
    // whatever time of day the suite runs (CI runs in UTC).
    final todo = buildTodo(priority: TodoPriority.high, due: DateTime(now.year, now.month, now.day));

    await tester.pumpWidget(wrap(TaskCard(todo: todo, onToggle: () {}, onDelete: (todo) async => false, onTap: () {})));

    // The meta line leads with OVERDUE (signal red); priority stays as cells.
    expect(find.textContaining('OVERDUE · TODAY'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is PriorityCells && w.priority == TodoPriority.high), findsOneWidget);
  });

  testWidgets('TaskCard tap fires onTap', (tester) async {
    var tapped = false;
    final todo = buildTodo();

    await tester.pumpWidget(
      wrap(TaskCard(todo: todo, onToggle: () {}, onDelete: (todo) async => false, onTap: () => tapped = true)),
    );

    await tester.tap(find.byType(TaskCard));
    await tester.pump();

    expect(tapped, isTrue);
  });

  testWidgets('TaskCard hides priority badge when priority is None', (tester) async {
    final todo = buildTodo();

    await tester.pumpWidget(wrap(TaskCard(todo: todo, onToggle: () {}, onDelete: (todo) async => false, onTap: () {})));

    expect(find.byWidgetPredicate((w) => w is PriorityCells && w.filled > 0), findsNothing);
  });

  testWidgets('Swiping task card left-to-right toggles it', (tester) async {
    var toggled = false;
    final todo = buildTodo();

    await tester.pumpWidget(
      wrap(TaskCard(todo: todo, onToggle: () => toggled = true, onDelete: (todo) async => false, onTap: () {})),
    );

    // Drag left to right
    await tester.drag(find.byType(Dismissible), const Offset(400, 0));
    await tester.pumpAndSettle();

    expect(toggled, isTrue);
  });
}

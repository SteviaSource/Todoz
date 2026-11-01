import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/theme/app_theme.dart';
import 'package:todoz/widgets/task_badges.dart';

void main() {
  group('TaskPriorityBadge', () {
    testWidgets('renders the uppercase priority label', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: const Scaffold(body: TaskPriorityBadge(priority: TodoPriority.today)),
        ),
      );

      expect(find.text('TODAY'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is TaskPriorityBadge),
        findsOneWidget,
      );
    });

    test('badge colors follow the urgency palette', () {
      expect(TodoPriority.none.badgeColor, AppColors.muted);
      expect(TodoPriority.low.badgeColor, AppColors.blue);
      expect(TodoPriority.medium.badgeColor, AppColors.accent);
      expect(TodoPriority.high.badgeColor, AppColors.orange);
      expect(TodoPriority.today.badgeColor, AppColors.red);
      expect(TodoPriority.low.badgeTextColor, Colors.black87);
      expect(TodoPriority.medium.badgeTextColor, Colors.black87);
      expect(
          TodoPriority.high.badgeTextColor,
          isNot(Colors.black87),
      );
    });
  });

  group('TaskInfoChip', () {
    testWidgets('renders the category label', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: const Scaffold(body: TaskInfoChip(label: 'Personal')),
        ),
      );

      expect(find.text('Personal'), findsOneWidget);
    });
  });

  group('TaskDueChip', () {
    testWidgets('date-only todo shows a plain label', (tester) async {
      final now = DateTime.now();
      final todo = Todo(
        id: 'd1',
        title: 'Timed task',
        due: DateTime(now.year, now.month, now.day),
        created: now,
        updated: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: TaskDueChip(todo: todo, now: now, hot: false),
          ),
        ),
      );

      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('timed todo appends the time of day', (tester) async {
      final now = DateTime.now();
      final todo = Todo(
        id: 'd2',
        title: 'Timed task',
        due: DateTime(now.year, now.month, now.day, 9, 30),
        created: now,
        updated: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: TaskDueChip(todo: todo, now: now, hot: true),
          ),
        ),
      );

      expect(find.text('Today · 9:30 AM'), findsOneWidget);
    });

    test('dueLabel formats today / tomorrow / overdue / future', () {
      final now = DateTime(2026, 11, 1, 12);
      expect(TaskDueChip.dueLabel(DateTime(2026, 11, 1), now), 'Today');
      expect(TaskDueChip.dueLabel(DateTime(2026, 11, 2), now), 'Tomorrow');
      expect(TaskDueChip.dueLabel(DateTime(2026, 10, 31), now), 'Yesterday');
      expect(TaskDueChip.dueLabel(DateTime(2026, 10, 25), now), '7d overdue');
      expect(TaskDueChip.dueLabel(DateTime(2026, 11, 30), now), 'Nov 30');
    });
  });
}

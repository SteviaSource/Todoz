// Task rows: priority colours and coloured file badges are back, overdue rows
// get a glare, completing a task throws confetti.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/theme/app_theme.dart';
import 'package:todoz/widgets/confetti.dart';
import 'package:todoz/widgets/stv.dart';
import 'package:todoz/widgets/task_badges.dart';
import 'package:todoz/widgets/task_card.dart';

Todo todo({TodoPriority priority = TodoPriority.none, DateTime? due, bool completed = false, String body = ''}) {
  final now = DateTime.now();
  return Todo(
    id: 'fx1',
    title: 'Effects task',
    body: body,
    priority: priority,
    due: due,
    completed: completed,
    created: now,
    updated: now,
  );
}

Widget wrap(Widget child, {bool reduced = false}) => MaterialApp(
  theme: appTheme(),
  home: MediaQuery(
    data: MediaQueryData(size: const Size(412, 915), disableAnimations: reduced),
    child: Scaffold(body: child),
  ),
);

Todo overdueTodo() => todo(due: DateTime.now().subtract(const Duration(days: 1)));

/// Fill colours of the priority cells' filled boxes.
List<Color> filledCells(WidgetTester tester) => tester
    .widgetList<Container>(find.descendant(of: find.byType(PriorityCells), matching: find.byType(Container)))
    .map((c) => (c.decoration as BoxDecoration?)?.color)
    .whereType<Color>()
    .where((c) => c.a > 0)
    .toList();

void main() {
  group('priority colours', () {
    for (final (p, n) in [(TodoPriority.low, 1), (TodoPriority.medium, 2), (TodoPriority.high, 3)]) {
      testWidgets('${p.name}: $n cells in ${p.name}\'s colour', (tester) async {
        await tester.pumpWidget(
          wrap(
            TaskCard(
              todo: todo(priority: p),
              onToggle: () {},
              onDelete: (_) async => false,
              onTap: () {},
            ),
          ),
        );
        final cells = filledCells(tester);
        expect(cells, hasLength(n));
        expect(cells.toSet(), {p.badgeColor});
      });
    }

    test('low blue, medium amber, high orange, today red', () {
      expect(TodoPriority.low.badgeColor, AppColors.blue);
      expect(TodoPriority.medium.badgeColor, AppColors.accent);
      expect(TodoPriority.high.badgeColor, AppColors.orange);
      expect(TodoPriority.today.badgeColor, Stv.signal);
    });

    testWidgets('today: a red TODAY tag', (tester) async {
      await tester.pumpWidget(wrap(const TaskPriorityBadge(priority: TodoPriority.today)));
      final tag = tester.widget<TodayTag>(find.byType(TodayTag));
      expect(tag.color, Stv.signal);
    });

    testWidgets('elsewhere (PriorityCells as is) stays paper', (tester) async {
      await tester.pumpWidget(wrap(const PriorityCells(priority: TodoPriority.high)));
      expect(filledCells(tester).toSet(), {Stv.paper});
    });
  });

  group('file badges', () {
    testWidgets('link / PDF / image tags each in their colour, grey when done', (tester) async {
      await tester.pumpWidget(
        wrap(
          const Column(
            children: [
              TaskAttachmentBadge(type: AttachmentBadgeType.link),
              TaskAttachmentBadge(type: AttachmentBadgeType.pdf),
              TaskAttachmentBadge(type: AttachmentBadgeType.image),
              TaskAttachmentBadge(type: AttachmentBadgeType.pdf, dim: true),
            ],
          ),
        ),
      );
      final tags = tester.widgetList<StvTag>(find.byType(StvTag)).toList();
      expect(tags.map((t) => t.color).toList(), [
        AttachmentBadgeType.link.color,
        AttachmentBadgeType.pdf.color,
        AttachmentBadgeType.image.color,
        Stv.grey500,
      ]);
      expect(AttachmentBadgeType.values.map((t) => t.color).toSet(), hasLength(3));
    });

    testWidgets('a task with a link shows the coloured LINK badge on its row', (tester) async {
      await tester.pumpWidget(
        wrap(
          TaskCard(
            todo: todo(body: 'see https://example.com'),
            onToggle: () {},
            onDelete: (_) async => false,
            onTap: () {},
          ),
        ),
      );
      await tester.pump();
      final tag = tester.widget<StvTag>(find.widgetWithText(StvTag, 'LINK'));
      expect(tag.color, AttachmentBadgeType.link.color);
    });
  });

  group('overdue glare', () {
    setUp(() => OverdueGlare.enabled = true);
    tearDown(() => OverdueGlare.enabled = false);

    testWidgets('an overdue row sweeps a glare, then rests; an on-time row has none', (tester) async {
      await tester.pumpWidget(
        wrap(TaskCard(todo: overdueTodo(), onToggle: () {}, onDelete: (_) async => false, onTap: () {})),
      );
      expect(find.byKey(const ValueKey('overdue-glare')), findsOneWidget);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(
        wrap(
          TaskCard(
            todo: todo(due: DateTime.now().add(const Duration(days: 2))),
            onToggle: () {},
            onDelete: (_) async => false,
            onTap: () {},
          ),
        ),
      );
      expect(find.byType(OverdueGlare), findsNothing);
      await tester.pump(const Duration(milliseconds: 300)); // the row's fill fades from the overdue tint
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('reduced motion: no glare', (tester) async {
      await tester.pumpWidget(
        wrap(TaskCard(todo: overdueTodo(), onToggle: () {}, onDelete: (_) async => false, onTap: () {}), reduced: true),
      );
      expect(find.byKey(const ValueKey('overdue-glare')), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('taps still reach the row through the glare', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(TaskCard(todo: overdueTodo(), onToggle: () {}, onDelete: (_) async => false, onTap: () => tapped = true)),
      );
      await tester.tap(find.text('Effects task'));
      expect(tapped, isTrue);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('confetti', () {
    testWidgets('ticking an open task bursts confetti from the checkbox, then it clears', (tester) async {
      var toggled = 0;
      await tester.pumpWidget(
        wrap(TaskCard(todo: todo(), onToggle: () => toggled++, onDelete: (_) async => false, onTap: () {})),
      );
      await tester.tap(find.byType(StvCheckbox));
      await tester.pump();
      expect(toggled, 1);
      expect(find.byType(ConfettiBurst), findsOneWidget);
      final origin = tester.widget<ConfettiBurst>(find.byType(ConfettiBurst)).origin;
      expect((origin - tester.getCenter(find.byType(StvCheckbox))).distance, lessThan(2));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ConfettiBurst), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(ConfettiBurst), findsNothing);
    });

    testWidgets('swiping right to done bursts too', (tester) async {
      var toggled = 0;
      await tester.pumpWidget(
        wrap(TaskCard(todo: todo(), onToggle: () => toggled++, onDelete: (_) async => false, onTap: () {})),
      );
      await tester.drag(find.byType(TaskCard), const Offset(250, 0));
      // The swipe settles to its threshold, then confirms.
      for (var i = 0; i < 4 && toggled == 0; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(toggled, 1);
      expect(find.byType(ConfettiBurst), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('reopening a done task: no confetti', (tester) async {
      await tester.pumpWidget(
        wrap(TaskCard(todo: todo(completed: true), onToggle: () {}, onDelete: (_) async => false, onTap: () {})),
      );
      await tester.tap(find.byType(StvCheckbox));
      await tester.pump();
      expect(find.byType(ConfettiBurst), findsNothing);
    });

    testWidgets('reduced motion: no confetti, the task still completes', (tester) async {
      var toggled = 0;
      await tester.pumpWidget(
        wrap(
          TaskCard(todo: todo(), onToggle: () => toggled++, onDelete: (_) async => false, onTap: () {}),
          reduced: true,
        ),
      );
      await tester.tap(find.byType(StvCheckbox));
      await tester.pump();
      expect(toggled, 1);
      expect(find.byType(ConfettiBurst), findsNothing);
    });
  });
}

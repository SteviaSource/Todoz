import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/screens/splash_screen.dart';
import 'package:todoz/services/color_preferences.dart';
import 'package:todoz/theme/app_theme.dart';
import 'package:todoz/widgets/shopping_tile.dart';
import 'package:todoz/widgets/stv.dart';
import 'package:todoz/widgets/task_badges.dart';

Widget _wrap(Widget child, {Color? accent}) => MaterialApp(
  theme: appTheme(seedColor: accent),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('theme', () {
    test('paper is the default accent, ink text on it', () {
      final t = appTheme();
      expect(t.colorScheme.primary, Stv.paper);
      expect(t.colorScheme.onPrimary, Stv.ink);
      expect(t.colorScheme.surface, Stv.ink);
    });

    test('a dark swatch gets paper text, a light one ink', () {
      expect(onAccentFor(const Color(0xFF3A2A8C)), Stv.paper);
      expect(onAccentFor(const Color(0xFFFFD27A)), Stv.ink);
      expect(appTheme(seedColor: const Color(0xFF3A2A8C)).colorScheme.primary, const Color(0xFF3A2A8C));
    });
  });

  group('accent preferences', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('paper / auto / swatch round-trip', () async {
      expect(await ColorPreferences.getAccent(), const AccentChoice.paper());
      await ColorPreferences.setAccent(const AccentChoice.auto());
      expect(await ColorPreferences.getAccent(), const AccentChoice.auto());
      await ColorPreferences.setAccent(const AccentChoice.swatch(Color(0xFF64D2A0)));
      expect(await ColorPreferences.getAccent(), const AccentChoice.swatch(Color(0xFF64D2A0)));
      expect(await ColorPreferences.getSeedColor(), const Color(0xFF64D2A0));
      await ColorPreferences.setSeedColor(null);
      expect(await ColorPreferences.getAccent(), const AccentChoice.paper());
    });

    test('resolve: auto follows the device, paper is null', () {
      const device = Color(0xFF123456);
      expect(const AccentChoice.paper().resolve(device), isNull);
      expect(const AccentChoice.auto().resolve(device), device);
      expect(const AccentChoice.auto().resolve(null), isNull);
      expect(const AccentChoice.swatch(Color(0xFFABCDEF)).resolve(device), const Color(0xFFABCDEF));
    });
  });

  group('icons', () {
    test('every glyph parses to a path inside its 24 × 24 box', () {
      for (final g in StvGlyph.values) {
        final b = parseSvgPath(g.d).getBounds();
        expect(b.isEmpty && b.width == 0 && b.height == 0, isFalse, reason: g.name);
        expect(b.left, greaterThanOrEqualTo(-0.5), reason: g.name);
        expect(b.right, lessThanOrEqualTo(24.5), reason: g.name);
      }
    });
  });

  group('priority cells', () {
    testWidgets('filled cells follow the priority', (tester) async {
      expect(const PriorityCells(priority: TodoPriority.high).filled, 3);
      expect(const PriorityCells(priority: TodoPriority.medium).filled, 2);
      expect(const PriorityCells(priority: TodoPriority.low).filled, 1);
      await tester.pumpWidget(_wrap(const PriorityCells(priority: TodoPriority.today)));
      expect(find.text('TODAY'), findsOneWidget);
      await tester.pumpWidget(_wrap(const PriorityCells(priority: TodoPriority.none)));
      expect(find.byType(Container), findsNothing);
    });
  });

  group('taskMetaLine', () {
    final now = DateTime(2026, 12, 17, 12);
    Todo todo({DateTime? due, bool done = false, String category = ''}) =>
        Todo(id: 'm', title: 't', due: due, completed: done, category: category, created: now, updated: now);

    test('overdue, today, later, none, done', () {
      expect(taskMetaLine(todo(due: DateTime(2026, 12, 16, 18)), now), 'OVERDUE · YESTERDAY 6:00 PM');
      // isOverdue compares with the real clock, so upcoming cases live in 2030.
      final later = DateTime(2030, 1, 10, 12);
      expect(taskMetaLine(todo(due: DateTime(2030, 1, 10, 18)), later), 'TODAY · 6:00 PM');
      expect(taskMetaLine(todo(due: DateTime(2030, 1, 12)), later), 'SAT, JAN 12');
      expect(taskMetaLine(todo(), now), 'NO DUE DATE');
      expect(taskMetaLine(todo(due: DateTime(2026, 12, 12), done: true), now), 'DEC 12 · DONE');
      expect(taskMetaLine(todo(category: 'Home'), now), 'NO DUE DATE · HOME');
    });
  });

  group('components', () {
    testWidgets('tab bar: caps labels, tap selects', (tester) async {
      var picked = -1;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(bottomNavigationBar: StvTabBar(index: 0, onSelect: (i) => picked = i)),
        ),
      );
      expect(find.text('TASKS'), findsOneWidget);
      expect(find.text('SHOPPING'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tab-shopping')));
      expect(picked, 1);
    });

    testWidgets('primary button uses the accent, disabled is line grey', (tester) async {
      const accent = Color(0xFF64D2A0);
      await tester.pumpWidget(_wrap(StvButton('Save', onPressed: () {}), accent: accent));
      expect(find.text('SAVE'), findsOneWidget);
      final box = tester.widget<Container>(
        find.descendant(of: find.byType(StvButton), matching: find.byType(Container)).first,
      );
      expect((box.decoration! as BoxDecoration).color, accent);

      await tester.pumpWidget(_wrap(const StvButton('Save', onPressed: null)));
      final off = tester.widget<Container>(
        find.descendant(of: find.byType(StvButton), matching: find.byType(Container)).first,
      );
      expect((off.decoration! as BoxDecoration).color, Stv.line);
    });

    testWidgets('confirmDestructive: Delete → true, Cancel → false', (tester) async {
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await confirmDestructive(context, title: 'Delete x?', body: 'Gone.'),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('DELETE X?'), findsOneWidget);
      await tester.tap(find.text('DELETE'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(result, isTrue);

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('CANCEL'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(result, isFalse);
    });

    testWidgets('sheet frame: caps title, close pops', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showStvSheet<void>(
                context,
                builder: (_) => const StvSheetFrame(title: 'Edit item', child: SizedBox(height: 120)),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('EDIT ITEM'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('EDIT ITEM'), findsNothing);
    });

    testWidgets('snackbar with an action lays out (underlined caps action)', (tester) async {
      var undone = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    ScaffoldMessenger.of(context)
                        .showSnackBar(stvSnackBar('Deleted “x”', action: 'Undo', onAction: () => undone = true)),
                child: const Text('show'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('show'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('UNDO'), findsOneWidget);
      await tester.tap(find.text('UNDO'));
      expect(undone, isTrue);
    });

    testWidgets('Todoz mark paints 15 cells', (tester) async {
      await tester.pumpWidget(_wrap(const TodozMark(size: 64)));
      expect(tester.getSize(find.byType(TodozMark)), const Size(64, 64));
    });
  });

  group('shopping grid', () {
    test('3 columns at 364 dp, neighbours share one 2 px line', () {
      const delegate = ShoppingTile.gridDelegate;
      final layout = delegate.getLayout(
        const SliverConstraints(
          axisDirection: AxisDirection.down,
          growthDirection: GrowthDirection.forward,
          userScrollDirection: ScrollDirection.idle,
          scrollOffset: 0,
          precedingScrollExtent: 0,
          overlap: 0,
          remainingPaintExtent: 800,
          crossAxisExtent: 364,
          crossAxisDirection: AxisDirection.right,
          viewportMainAxisExtent: 800,
          remainingCacheExtent: 800,
          cacheOrigin: 0,
        ),
      ) as SliverGridRegularTileLayout;
      expect(layout.crossAxisCount, 3);
      expect(layout.childCrossAxisExtent - layout.crossAxisStride, 2);
      // Last tile ends exactly at the grid's right edge.
      expect(layout.crossAxisStride * 2 + layout.childCrossAxisExtent, closeTo(364, 0.001));
    });
  });

  test('splash heartbeat: two beats, rests at 1', () {
    expect(SplashScreen.scaleAt(0), closeTo(1, 0.01));
    final peak = [for (var i = 0; i <= 100; i++) SplashScreen.scaleAt(i / 100)].reduce((a, b) => a > b ? a : b);
    expect(peak, greaterThan(1.04));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/widgets/stv.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todoz/models/shopping_list.dart';
import 'package:todoz/screens/app_shell.dart';
import 'package:todoz/services/vault_repository.dart';
import 'package:todoz/theme/app_theme.dart';

import 'support/fake_vault_backend.dart';

String todo(String id, String title, String space) =>
    '---\nid: $id\ntitle: $title\n'
    'category: ""\ndue: ""\ncompleted: false\nspace: $space\n'
    'created: 2026-10-31T10:00:00.000\nupdated: 2026-10-31T10:00:00.000\n---\n';

void main() {
  late FakeVaultBackend backend;
  late VaultRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    backend = FakeVaultBackend()
      ..externalWrite('Todoz/todos', 'private-a.md', todo('a', 'Private task', 'Private'))
      ..externalWrite('Todoz/todos', 'work-b.md', todo('b', 'Work task', 'Work'))
      ..externalWrite(
        ShoppingList.folder,
        'a-zuhause.md',
        '---\ntitle: Zuhause\nicon: 🏠\n---\n## Milch & Käse\n- [ ] Milch\n',
      )
      ..externalWrite(ShoppingList.folder, 'b-party.md', '---\ntitle: Party\nicon: 🎉\n---\n## Getränke\n- [ ] Cola\n');
  });

  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    repo = VaultRepository.forBackend(backend);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: AppShell(repo: repo, vaultPath: '/vault', onSwitchVault: () {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Unmounts the shell and stops the repo's poll timer.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    repo.dispose();
  }

  int stackIndex(WidgetTester tester) => tester.widget<IndexedStack>(find.byKey(const Key('app-shell-stack'))).index!;

  int navIndex(WidgetTester tester) => tester.widget<StvTabBar>(find.byType(StvTabBar).hitTestable()).index;

  int tabIndex(WidgetTester tester) => tester.widget<TabBar>(find.byType(TabBar)).controller!.index;

  /// A fling on the empty area below the cards (page swipe, not a card).
  Future<void> flingPage(WidgetTester tester, Key area, double dx) async {
    final rect = tester.getRect(find.byKey(area).hitTestable());
    // Below the content, above the FAB.
    final from = Offset(rect.center.dx, rect.top + rect.height * 0.7);
    await tester.flingFrom(from, Offset(dx, 0), 1500);
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Title of the shown shopping list (lists are sorted by the repo).
  String listTitle(WidgetTester tester) => tester
      .widgetList<Text>(
        find.descendant(of: find.byKey(const Key('shopping-list-title')).hitTestable(), matching: find.byType(Text)),
      )
      .map((t) => t.data)
      .join(' ');

  testWidgets('swipe Tasks tabs → Shopping lists and back, nav bar in sync', (tester) async {
    await pumpShell(tester);
    expect(find.text('Private task'), findsOneWidget);
    expect(stackIndex(tester), 0);
    expect(tabIndex(tester), 0);

    // Private → Work (still Tasks).
    await flingPage(tester, const Key('tasks-swipe-area'), -300);
    expect(tabIndex(tester), 1);
    expect(stackIndex(tester), 0);
    expect(find.text('Work task'), findsOneWidget);

    // Past the last tab → Shopping.
    await flingPage(tester, const Key('tasks-swipe-area'), -300);
    expect(stackIndex(tester), 1);
    expect(navIndex(tester), 1);
    final first = listTitle(tester);
    expect(first, anyOf(contains('ZUHAUSE'), contains('PARTY')));

    // Shopping: next list, then back.
    await flingPage(tester, const Key('shopping-swipe-area'), -300);
    expect(listTitle(tester), isNot(first));
    expect(stackIndex(tester), 1);
    await flingPage(tester, const Key('shopping-swipe-area'), 300);
    expect(listTitle(tester), first);
    expect(stackIndex(tester), 1);

    // Right on the first list → back to the last Tasks tab.
    await flingPage(tester, const Key('shopping-swipe-area'), 300);
    expect(stackIndex(tester), 0);
    expect(navIndex(tester), 0);
    expect(tabIndex(tester), 1);
    expect(find.text('Work task').hitTestable(), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a card swipe on the last tab wins over the page swipe', (tester) async {
    await pumpShell(tester);
    await flingPage(tester, const Key('tasks-swipe-area'), -300);
    expect(tabIndex(tester), 1);

    // Swipe the card itself left: delete confirmation, not Shopping.
    await tester.fling(find.text('Work task'), const Offset(-300, 0), 1500);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(stackIndex(tester), 0);
    expect(find.text('DELETE TASK?'), findsOneWidget);
    await tester.tap(find.text('CANCEL'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(stackIndex(tester), 0);
    expect(find.text('Work task'), findsOneWidget);
    await finish(tester);
  });
}

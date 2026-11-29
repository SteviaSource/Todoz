import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todoz/models/shopping_list.dart';
import 'package:todoz/screens/app_shell.dart';
import 'package:todoz/screens/shopping_screen.dart';
import 'package:todoz/services/shopping_repository.dart';
import 'package:todoz/theme/app_theme.dart';
import 'package:todoz/widgets/shopping_tile.dart';

import 'support/fake_vault_backend.dart';

const folder = ShoppingList.folder;

const zuhause = '''---
title: Zuhause
icon: 🏠
---
## Obst & Gemüse
- [ ] Bananen
- [ ] Tomaten
  > die kleinen
## Milch & Käse
- [ ] Milch · 2 L
- [ ] Eier · 10
## Zuletzt gekauft
- [x] Brot
''';

void main() {
  late FakeVaultBackend backend;
  late ShoppingRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    backend = FakeVaultBackend();
    repo = ShoppingRepository(backend);
  });

  tearDown(() => repo.dispose());

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await repo.start();
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: ShoppingScreen(repo: repo),
    ));
    await tester.pump(const Duration(milliseconds: 50));
  }

  String file(String name) => backend.files['$folder/$name']!;

  testWidgets('first use: pick a starter list and create it', (tester) async {
    await pumpScreen(tester);
    expect(find.text('Your first shopping list'), findsOneWidget);
    await tester.tap(find.text('Drogerie'));
    await tester.pump();
    expect(find.text('Create “Drogerie”'), findsOneWidget);
    expect(find.text('Saved as Todoz/einkauf/drogerie.md'), findsOneWidget);

    await tester.tap(find.byKey(const Key('shopping-create-first')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('drogerie.md'), contains('- [ ] Zahnpasta'));
    expect(
      find.descendant(of: find.byKey(const Key('shopping-list-title')), matching: find.text('Drogerie')),
      findsOneWidget,
    );
    expect(find.text('Zahnpasta'), findsOneWidget);
    expect(find.text('Add items'), findsOneWidget);
  });

  testWidgets('list: grid per category, tap = bought + Undo', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);

    expect(find.text('Zuhause'), findsOneWidget);
    expect(find.text('4 items · 2 categories'), findsOneWidget);
    expect(find.text('Obst & Gemüse'), findsOneWidget);
    expect(find.text('2 L'), findsOneWidget);
    expect(find.byIcon(Icons.description_outlined), findsOneWidget); // note glyph
    expect(find.text('Recently bought'), findsOneWidget);
    expect(find.text('Brot'), findsNothing); // collapsed

    await tester.tap(find.text('Bananen'));
    await tester.pump(); // pressed state
    expect(find.byIcon(Icons.check), findsOneWidget);
    await tester.pump(ShoppingTile.pressedDuration);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Bananen bought'), findsOneWidget);
    expect(file('zuhause.md'), contains('## Zuletzt gekauft\n- [x] Bananen\n- [x] Brot'));

    await tester.tap(find.text('Undo'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('zuhause.md'), contains('## Obst & Gemüse\n- [ ] Tomaten\n  > die kleinen\n- [ ] Bananen'));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('recently bought expands; tapping a bought tile restores it', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);
    await tester.tap(find.byKey(const Key('shopping-recently-bought')));
    await tester.pump();
    await tester.ensureVisible(find.text('Brot'));
    await tester.tap(find.text('Brot'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('zuhause.md'), isNot(contains('Zuletzt gekauft')));
    expect(file('zuhause.md'), contains('## Brot & Backwaren\n- [ ] Brot'));
  });

  testWidgets('all done when nothing is open', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', '---\ntitle: Zuhause\n---\n## Zuletzt gekauft\n- [x] Brot\n');
    await pumpScreen(tester);
    expect(find.text('All done!'), findsOneWidget);
    expect(find.text('Everything on Zuhause is in the bag.\nNice work.'), findsOneWidget);
  });

  group('add overlay', () {
    Future<void> openAdd(WidgetTester tester) async {
      backend.externalWrite(folder, 'zuhause.md', zuhause);
      await pumpScreen(tester);
      await tester.tap(find.text('Add items'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Add to Zuhause'), findsOneWidget);
    }

    testWidgets('empty query: catalogue tiles toggle on/off', (tester) async {
      await openAdd(tester);
      expect(find.text('4 on Zuhause'), findsOneWidget);
      expect(find.text('2 on list'), findsWidgets);
      await tester.tap(find.text('Gurke'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), contains('- [ ] Gurke'));
      expect(find.text('5 on Zuhause'), findsOneWidget);
      await tester.tap(find.text('Gurke').last);
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), isNot(contains('Gurke')));
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Add to Zuhause'), findsNothing);
    });

    testWidgets('suggestions: Enter adds the best match with its spec', (tester) async {
      await openAdd(tester);
      await tester.enterText(find.byKey(const Key('shopping-add-field')), 'Hafermilch 2l');
      await tester.pump();
      expect(find.text('Also matching'), findsOneWidget);
      expect(find.text('Buttermilch'), findsOneWidget);
      expect(find.text('Milch & Käse · Enter adds it'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), contains('- [ ] Hafermilch · 2 L'));
      // Field is cleared for the next item.
      expect(find.text('Also matching'), findsNothing);
    });

    testWidgets('unknown item: own item in Sonstiges', (tester) async {
      await openAdd(tester);
      await tester.enterText(find.byKey(const Key('shopping-add-field')), 'Grillkohle');
      await tester.pump();
      expect(find.text('Sonstiges'), findsOneWidget); // category chip
      await tester.tap(find.byKey(const Key('shopping-best-match')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), contains('## Sonstiges\n- [ ] Grillkohle'));
    });

    testWidgets('comma list: preview, skip duplicates, add all', (tester) async {
      await openAdd(tester);
      await tester.enterText(
        find.byKey(const Key('shopping-add-field')),
        'Eier, Brot, Spülmittel 2x, Zahnseide',
      );
      await tester.pump();
      expect(find.text('3 new · 1 already on the list'), findsOneWidget);
      expect(find.text('Already on list · skipped'), findsOneWidget);
      expect(find.text('Add 3 items'), findsOneWidget);
      await tester.tap(find.byKey(const Key('shopping-quick-add')));
      await tester.pump(const Duration(milliseconds: 50));
      final md = file('zuhause.md');
      expect(md, contains('- [ ] Brot'));
      expect(md, contains('## Haushalt\n- [ ] Spülmittel · 2×'));
      expect(md, contains('## Drogerie\n- [ ] Zahnseide'));
      expect(md, isNot(contains('[x] Brot')), reason: 'taken off bought');
      expect(RegExp('Eier').allMatches(md), hasLength(1));
    });
  });

  testWidgets('long-press opens the edit sheet; Save writes spec + note', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);
    await tester.longPress(find.text('Milch'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Amount / spec'), findsOneWidget);
    expect(find.text('Milch & Käse · on Zuhause'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Bio'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('shopping-edit-note')), 'Vom Hofladen');
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(file('zuhause.md'), contains('- [ ] Milch · Bio\n  > Vom Hofladen'));
  });

  testWidgets('edit sheet: Remove deletes the item', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);
    await tester.longPress(find.text('Eier'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Remove'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(file('zuhause.md'), isNot(contains('Eier')));
  });

  testWidgets('switcher: lists with counts, switch, new list from template', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    backend.externalWrite(folder, 'wochenmarkt.md', '---\ntitle: Wochenmarkt\nicon: 🌿\n---\n');
    await pumpScreen(tester);
    await tester.tap(find.byKey(const Key('shopping-list-title')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Shopping lists'), findsOneWidget);
    expect(find.text('4 items'), findsOneWidget);
    expect(find.text('Empty'), findsOneWidget);
    expect(find.text('2 lists · Markdown files in Todoz/einkauf/'), findsOneWidget);

    await tester.tap(find.text('Wochenmarkt').last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Nothing on the list yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('shopping-list-title')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('New list'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byKey(const Key('shopping-new-list-name')), 'Party');
    await tester.pump();
    // Typing a template's name preselects it.
    final chip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Party basics'));
    expect(chip.selected, isTrue);
    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(file('party.md'), contains('icon: 🎉'));
    expect(file('party.md'), contains('- [ ] Chips'));
    expect(find.text('Party'), findsOneWidget);
    expect(find.text('Chips'), findsOneWidget);
  });

  testWidgets('settings: icon, category order, storage card, delete list', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);
    await tester.tap(find.byTooltip('List settings'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('List settings'), findsOneWidget);
    expect(find.text('Todoz/einkauf/zuhause.md'), findsOneWidget);
    expect(find.text('Saved in vault · offline'), findsOneWidget);

    await tester.tap(find.text('🛒'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('zuhause.md'), contains('icon: 🛒'));

    final settingsScroll = find
        .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(find.text('Clear bought'), 200, scrollable: settingsScroll);
    await tester.tap(find.text('Clear bought'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('zuhause.md'), isNot(contains('Zuletzt gekauft')));

    await tester.ensureVisible(find.text('Delete list'));
    await tester.tap(find.text('Delete list'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Delete list?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(backend.files.containsKey('$folder/zuhause.md'), isFalse);
    expect(find.text('Your first shopping list'), findsOneWidget);
  });

  testWidgets('settings: renaming saves the title when the overlay closes', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);
    await tester.tap(find.byTooltip('List settings'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byKey(const Key('shopping-settings-name')), 'Daheim');
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('zuhause.md'), contains('title: Daheim'));
    expect(find.text('Daheim'), findsOneWidget);
  });

  testWidgets('AppShell: NavigationBar switches Tasks ↔ Shopping', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: AppShell(repo: null, vaultPath: '/tmp/vault', onSwitchVault: () {}),
    ));
    await tester.pump();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('TODOZ'), findsOneWidget);
    await tester.tap(find.text('Shopping').last);
    await tester.pump(const Duration(milliseconds: 400));
    final stack = tester.widget<IndexedStack>(find.byType(IndexedStack));
    expect(stack.index, 1);
    await tester.tap(find.text('Tasks'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
  });
}

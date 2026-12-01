import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todoz/models/shopping_list.dart';
import 'package:todoz/screens/app_shell.dart';
import 'package:todoz/screens/shopping_screen.dart';
import 'package:todoz/services/shopping_repository.dart';
import 'package:todoz/theme/app_theme.dart';
import 'package:todoz/widgets/shopping_illustration.dart';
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

  testWidgets('list: grid per category, tap = bought, no SnackBar', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);

    expect(find.text('Zuhause'), findsOneWidget);
    expect(find.text('4 items · 2 categories'), findsOneWidget);
    expect(find.text('Obst & Gemüse'), findsOneWidget);
    expect(find.text('2 L'), findsOneWidget);
    expect(find.byIcon(Icons.description_outlined), findsOneWidget); // note glyph

    await tester.tap(find.text('Bananen'));
    await tester.pump(); // pressed state
    expect(find.byIcon(Icons.check), findsOneWidget);
    await tester.pump(ShoppingTile.pressedDuration);
    await tester.pump(const Duration(milliseconds: 500));
    expect(file('zuhause.md'), contains('## Zuletzt gekauft\n- [x] Bananen\n- [x] Brot'));
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Undo'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('recently bought is always open; tap re-adds at once, silently', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);
    expect(find.text('Recently bought'), findsOneWidget);
    expect(find.text('Tap to add again'), findsOneWidget);
    // No collapse toggle: the bought tiles are there without any tap.
    expect(find.text('Brot'), findsOneWidget);
    expect(
      find.descendant(
          of: find.byKey(const Key('shopping-recently-bought')),
          matching: find.byIcon(Icons.expand_more)),
      findsNothing,
    );
    // Same tile size as the open items.
    expect(tester.getSize(find.ancestor(of: find.text('Brot'), matching: find.byType(ShoppingTile))),
        tester.getSize(find.ancestor(of: find.text('Bananen'), matching: find.byType(ShoppingTile))));

    await tester.ensureVisible(find.text('Brot'));
    await tester.tap(find.text('Brot'));
    await tester.pump(); // pressed flash with a plus
    expect(find.byIcon(Icons.add), findsWidgets);
    await tester.pump(ShoppingTile.pressedDuration);
    await tester.pump(const Duration(milliseconds: 500));
    expect(file('zuhause.md'), isNot(contains('Zuletzt gekauft')));
    expect(file('zuhause.md'), contains('## Brot & Backwaren\n- [ ] Brot'));
    expect(find.text('Recently bought'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('empty list with history: compact All done, Recently bought near the top',
      (tester) async {
    backend.externalWrite(folder, 'zuhause.md',
        '---\ntitle: Zuhause\n---\n## Zuletzt gekauft\n- [x] Brot\n- [x] Milch\n');
    await pumpScreen(tester);
    expect(find.byKey(const Key('shopping-all-done')), findsOneWidget);
    expect(find.text('All done!'), findsOneWidget);
    expect(find.text('Everything on Zuhause is in the bag.'), findsOneWidget);
    expect(find.byType(ShoppingIllustration), findsNothing);
    final header = tester.getTopLeft(find.byKey(const Key('shopping-recently-bought')));
    expect(header.dy, lessThan(260));
    expect(find.text('Brot'), findsOneWidget);
    expect(find.text('Milch'), findsOneWidget);

    await tester.tap(find.text('Milch'));
    await tester.pump(ShoppingTile.pressedDuration);
    await tester.pump(const Duration(milliseconds: 500));
    expect(file('zuhause.md'), contains('- [ ] Milch'));
    expect(find.byKey(const Key('shopping-all-done')), findsNothing);
    expect(find.text('Recently bought'), findsOneWidget);
  });

  testWidgets('never-used empty list keeps the big empty state', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', '---\ntitle: Zuhause\n---\n');
    await pumpScreen(tester);
    expect(find.text('Nothing on the list yet'), findsOneWidget);
    expect(find.byType(ShoppingIllustration), findsOneWidget);
    expect(find.text('Recently bought'), findsNothing);
  });

  testWidgets('swipe moves between lists; right on the first list goes back', (tester) async {
    var back = 0;
    backend.externalWrite(folder, 'a-zuhause.md', zuhause);
    backend.externalWrite(folder, 'b-party.md', '---\ntitle: Party\nicon: 🎉\n---\n## Getränke\n- [ ] Cola\n');
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await repo.start();
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(),
      home: ShoppingScreen(repo: repo, onSwipeBack: () => back++),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    String title() => tester
        .widgetList<Text>(find.descendant(
            of: find.byKey(const Key('shopping-list-title')), matching: find.byType(Text)))
        .map((t) => t.data)
        .join(' ');
    final first = title();
    final firstIsZuhause = first.contains('Zuhause');

    Future<void> fling(double dx) async {
      final area = tester.getRect(find.byKey(const Key('shopping-swipe-area')));
      await tester.flingFrom(area.bottomCenter - const Offset(0, 140), Offset(dx, 0), 1500);
      await tester.pump(const Duration(milliseconds: 50));
    }

    await fling(-300);
    expect(title(), isNot(first));
    expect(title(), contains(firstIsZuhause ? 'Party' : 'Zuhause'));
    await fling(-300); // last list: stays
    expect(title(), isNot(first));
    expect(back, 0);
    await fling(300);
    expect(title(), first);
    expect(back, 0);
    await fling(300); // first list → back to Tasks
    expect(back, 1);
    expect(title(), first);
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

    testWidgets('recently bought are quick suggestions at the top', (tester) async {
      await openAdd(tester);
      expect(find.byKey(const Key('shopping-add-recent')), findsOneWidget);
      final recent = find.byKey(const ValueKey('recent-brot'));
      expect(recent, findsOneWidget);
      // Above the first catalogue category.
      expect(tester.getTopLeft(recent).dy,
          lessThan(tester.getTopLeft(find.byKey(const ValueKey('cat-Äpfel'))).dy));
      await tester.tap(recent);
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), contains('- [ ] Brot'));
      expect(find.byKey(const Key('shopping-add-recent')), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('"vegan" lists the vegan catalogue; adding stays silent', (tester) async {
      await openAdd(tester);
      await tester.enterText(find.byKey(const Key('shopping-add-field')), 'vegan');
      await tester.pump();
      for (final name in ['Tofu', 'Tempeh', 'Seitan', 'Sojamilch']) {
        expect(find.byKey(ValueKey('match-$name')), findsOneWidget, reason: name);
      }
      await tester.tap(find.byKey(const ValueKey('match-Tofu')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), contains('## Vegan\n- [ ] Tofu'));
      expect(find.byType(SnackBar), findsNothing);

      await tester.enterText(find.byKey(const Key('shopping-add-field')), 'Gyoza');
      await tester.pump();
      await tester.tap(find.byKey(const Key('shopping-best-match')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), contains('## Tiefkühl\n- [ ] Gyoza'));
      expect(find.byType(SnackBar), findsNothing);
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

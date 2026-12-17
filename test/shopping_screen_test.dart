import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todoz/dialogs/shopping_add_overlay.dart';
import 'package:todoz/models/shopping_list.dart';
import 'package:todoz/screens/app_shell.dart';
import 'package:todoz/screens/shopping_screen.dart';
import 'package:todoz/services/shopping_repository.dart';
import 'package:todoz/theme/app_theme.dart';
import 'package:todoz/widgets/shopping_illustration.dart';
import 'package:todoz/widgets/shopping_tile.dart';
import 'package:todoz/widgets/stv.dart';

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
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: ShoppingScreen(repo: repo),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  String file(String name) => backend.files['$folder/$name']!;

  Finder glyph(StvGlyph g) => find.byWidgetPredicate((w) => w is StvIcon && w.glyph == g);

  /// A glyph inside a shopping tile (pressed check / plus, note).
  Finder tileGlyph(StvGlyph g) => find.descendant(of: find.byType(ShoppingTile), matching: glyph(g));

  testWidgets('first use: pick a starter list and create it', (tester) async {
    await pumpScreen(tester);
    expect(find.text('YOUR FIRST\nSHOPPING LIST'), findsOneWidget);
    await tester.tap(find.text('Drogerie'));
    await tester.pump();
    expect(find.text('CREATE DROGERIE'), findsOneWidget);
    expect(find.text('Saved as Todoz/einkauf/drogerie.md'), findsOneWidget);

    await tester.tap(find.byKey(const Key('shopping-create-first')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('drogerie.md'), contains('- [ ] Zahnpasta'));
    expect(
      find.descendant(of: find.byKey(const Key('shopping-list-title')), matching: find.text('DROGERIE')),
      findsOneWidget,
    );
    expect(find.text('Zahnpasta'), findsOneWidget);
    expect(find.text('ADD ITEMS'), findsOneWidget);
  });

  testWidgets('list: grid per category, tap = bought, no SnackBar', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);

    expect(find.text('ZUHAUSE'), findsOneWidget);
    expect(find.text('4 OPEN'), findsOneWidget);
    expect(find.text('TAP = BOUGHT · HOLD = EDIT'), findsOneWidget);
    expect(find.text('OBST & GEMÜSE'), findsOneWidget);
    expect(find.text('2 L'), findsOneWidget);
    expect(glyph(StvGlyph.doc), findsOneWidget); // note glyph

    await tester.tap(find.text('Bananen'));
    await tester.pump(); // pressed state
    expect(tileGlyph(StvGlyph.check), findsOneWidget);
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
    expect(find.text('RECENTLY BOUGHT'), findsOneWidget);
    expect(find.text('TAP TO ADD AGAIN'), findsOneWidget);
    // No collapse toggle: the bought tiles are there without any tap.
    expect(find.text('Brot'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('shopping-recently-bought')), matching: find.byType(StvIcon)),
      findsOneWidget, // the undo glyph only, no chevron toggle
    );
    // Same tile size as the open items.
    expect(
      tester.getSize(find.ancestor(of: find.text('Brot'), matching: find.byType(ShoppingTile))),
      tester.getSize(find.ancestor(of: find.text('Bananen'), matching: find.byType(ShoppingTile))),
    );

    await tester.ensureVisible(find.text('Brot'));
    await tester.tap(find.text('Brot'));
    await tester.pump(); // pressed flash with a plus
    expect(tileGlyph(StvGlyph.plus), findsOneWidget);
    await tester.pump(ShoppingTile.pressedDuration);
    await tester.pump(const Duration(milliseconds: 500));
    expect(file('zuhause.md'), isNot(contains('Zuletzt gekauft')));
    expect(file('zuhause.md'), contains('## Brot & Backwaren\n- [ ] Brot'));
    expect(find.text('RECENTLY BOUGHT'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('empty list with history: compact All done, Recently bought near the top', (tester) async {
    backend.externalWrite(
      folder,
      'zuhause.md',
      '---\ntitle: Zuhause\n---\n## Zuletzt gekauft\n- [x] Brot\n- [x] Milch\n',
    );
    await pumpScreen(tester);
    expect(find.byKey(const Key('shopping-all-done')), findsOneWidget);
    expect(find.text('ALL DONE'), findsOneWidget);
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
    expect(find.text('RECENTLY BOUGHT'), findsOneWidget);
  });

  testWidgets('never-used empty list keeps the big empty state', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', '---\ntitle: Zuhause\n---\n');
    await pumpScreen(tester);
    expect(find.text('NOTHING ON\nTHE LIST YET'), findsOneWidget);
    expect(find.byType(ShoppingIllustration), findsOneWidget);
    expect(find.text('RECENTLY BOUGHT'), findsNothing);
  });

  testWidgets('swipe moves between lists; right on the first list goes back', (tester) async {
    var back = 0;
    backend.externalWrite(folder, 'a-zuhause.md', zuhause);
    backend.externalWrite(folder, 'b-party.md', '---\ntitle: Party\nicon: 🎉\n---\n## Getränke\n- [ ] Cola\n');
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await repo.start();
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: ShoppingScreen(repo: repo, onSwipeBack: () => back++),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    String title() => tester
        .widgetList<Text>(
          find.descendant(of: find.byKey(const Key('shopping-list-title')), matching: find.byType(Text)),
        )
        .map((t) => t.data)
        .join(' ');
    final first = title();
    final firstIsZuhause = first.contains('ZUHAUSE');

    Future<void> fling(double dx) async {
      final area = tester.getRect(find.byKey(const Key('shopping-swipe-area')));
      await tester.flingFrom(area.bottomCenter - const Offset(0, 140), Offset(dx, 0), 1500);
      await tester.pump(const Duration(milliseconds: 50));
    }

    await fling(-300);
    expect(title(), isNot(first));
    expect(title(), contains(firstIsZuhause ? 'PARTY' : 'ZUHAUSE'));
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
      await tester.tap(find.text('ADD ITEMS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('ADD TO ZUHAUSE'), findsOneWidget);
    }

    testWidgets('empty query: catalogue tiles toggle on/off', (tester) async {
      await openAdd(tester);
      expect(find.text('4 ON ZUHAUSE'), findsOneWidget);
      expect(find.text('2 ON LIST'), findsWidgets);
      await tester.ensureVisible(find.text('Gurke'));
      await tester.pump();
      await tester.tap(find.text('Gurke'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), contains('- [ ] Gurke'));
      expect(find.text('5 ON ZUHAUSE'), findsOneWidget);
      await tester.ensureVisible(find.text('Gurke').last);
      await tester.pump();
      await tester.tap(find.text('Gurke').last);
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), isNot(contains('Gurke')));
      await tester.tap(find.text('DONE'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('ADD TO ZUHAUSE'), findsNothing);
    });

    testWidgets('recently bought are quick suggestions at the top', (tester) async {
      await openAdd(tester);
      expect(find.byKey(const Key('shopping-add-recent')), findsOneWidget);
      final recent = find.byKey(const ValueKey('recent-brot'));
      expect(recent, findsOneWidget);
      // Above the first catalogue category.
      expect(tester.getTopLeft(recent).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('cat-Äpfel'))).dy));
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
      final scroll = find
          .descendant(
            of: find.descendant(of: find.byType(ShoppingAddOverlay), matching: find.byType(ListView)),
            matching: find.byType(Scrollable),
          )
          .first;
      for (final name in ['Tofu', 'Tempeh', 'Seitan', 'Sojamilch']) {
        await tester.scrollUntilVisible(find.byKey(ValueKey('match-$name')), 120, scrollable: scroll);
        expect(find.byKey(ValueKey('match-$name')), findsOneWidget, reason: name);
      }
      await tester.scrollUntilVisible(find.byKey(const ValueKey('match-Tofu')), -120, scrollable: scroll);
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
      expect(find.text('ALSO MATCHING'), findsOneWidget);
      expect(find.text('Buttermilch'), findsOneWidget);
      expect(find.text('2 L · MILCH & KÄSE'), findsOneWidget);
      expect(find.text('ENTER ADDS IT'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), contains('- [ ] Hafermilch · 2 L'));
      // Field is cleared for the next item.
      expect(find.text('ALSO MATCHING'), findsNothing);
    });

    testWidgets('unknown item: own item in Sonstiges', (tester) async {
      await openAdd(tester);
      await tester.enterText(find.byKey(const Key('shopping-add-field')), 'Grillkohle');
      await tester.pump();
      expect(find.text('SONSTIGES'), findsOneWidget); // category picker
      await tester.tap(find.byKey(const Key('shopping-best-match')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(file('zuhause.md'), contains('## Sonstiges\n- [ ] Grillkohle'));
    });

    testWidgets('comma list: preview, skip duplicates, add all', (tester) async {
      await openAdd(tester);
      await tester.enterText(find.byKey(const Key('shopping-add-field')), 'Eier, Brot, Spülmittel 2x, Zahnseide');
      await tester.pump();
      expect(find.text('3 NEW · 1 ALREADY ON THE LIST'), findsOneWidget);
      expect(find.text('ALREADY ON LIST · SKIPPED'), findsOneWidget);
      expect(find.text('ADD 3 ITEMS'), findsOneWidget);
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('AMOUNT / SPEC'), findsOneWidget);
    expect(find.text('MILCH & KÄSE · ON ZUHAUSE'), findsOneWidget);
    await tester.tap(find.text('BIO'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('shopping-edit-note')), 'Vom Hofladen');
    await tester.tap(find.text('SAVE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(file('zuhause.md'), contains('- [ ] Milch · Bio\n  > Vom Hofladen'));
  });

  testWidgets('edit sheet: Remove deletes the item', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);
    await tester.longPress(find.text('Eier'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('REMOVE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(file('zuhause.md'), isNot(contains('Eier')));
  });

  testWidgets('switcher: lists with counts, switch, new list from template', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    backend.externalWrite(folder, 'wochenmarkt.md', '---\ntitle: Wochenmarkt\nicon: 🌿\n---\n');
    await pumpScreen(tester);
    await tester.tap(find.byKey(const Key('shopping-list-title')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('SHOPPING LISTS'), findsOneWidget);
    expect(find.text('4 ITEMS'), findsOneWidget);
    expect(find.text('EMPTY'), findsOneWidget);
    expect(find.text('2 lists · Markdown files in Todoz/einkauf/'), findsOneWidget);

    await tester.tap(find.text('Wochenmarkt').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('NOTHING ON\nTHE LIST YET'), findsOneWidget);

    await tester.tap(find.byKey(const Key('shopping-list-title')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('NEW LIST'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byKey(const Key('shopping-new-list-name')), 'Party');
    await tester.pump();
    // Typing a template's name preselects it.
    final chip = tester.widget<StvChip>(find.byWidgetPredicate((w) => w is StvChip && w.label == 'Party'));
    expect(chip.on, isTrue);
    await tester.tap(find.text('CREATE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(file('party.md'), contains('icon: 🎉'));
    expect(file('party.md'), contains('- [ ] Chips'));
    expect(find.text('PARTY'), findsOneWidget);
    expect(find.text('Chips'), findsOneWidget);
  });

  testWidgets('settings: icon, category order, storage card, delete list', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);
    await tester.tap(find.byTooltip('List settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('LIST SETTINGS'), findsOneWidget);
    expect(find.text('Todoz/einkauf/zuhause.md'), findsOneWidget);
    expect(find.text('SAVED IN VAULT · OFFLINE'), findsOneWidget);

    await tester.tap(find.text('🛒'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('zuhause.md'), contains('icon: 🛒'));

    final settingsScroll = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('CLEAR BOUGHT'), 200, scrollable: settingsScroll);
    await tester.tap(find.text('CLEAR BOUGHT'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('zuhause.md'), isNot(contains('Zuletzt gekauft')));

    await tester.ensureVisible(find.text('DELETE LIST'));
    await tester.tap(find.text('DELETE LIST'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('DELETE LIST?'), findsOneWidget);
    await tester.tap(find.text('DELETE'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(backend.files.containsKey('$folder/zuhause.md'), isFalse);
    expect(find.text('YOUR FIRST\nSHOPPING LIST'), findsOneWidget);
  });

  testWidgets('settings: renaming saves the title when the overlay closes', (tester) async {
    backend.externalWrite(folder, 'zuhause.md', zuhause);
    await pumpScreen(tester);
    await tester.tap(find.byTooltip('List settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byKey(const Key('shopping-settings-name')), 'Daheim');
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 50));
    expect(file('zuhause.md'), contains('title: Daheim'));
    expect(find.text('DAHEIM'), findsOneWidget);
  });

  testWidgets('AppShell: tab bar switches Tasks ↔ Shopping', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: AppShell(repo: null, vaultPath: '/tmp/vault', onSwitchVault: () {}),
      ),
    );
    await tester.pump();
    expect(find.byType(StvTabBar).hitTestable(), findsOneWidget);
    expect(find.text('TODOZ'), findsOneWidget);
    IndexedStack stack() => tester.widget<IndexedStack>(find.byKey(const Key('app-shell-stack')));
    await tester.tap(find.byKey(const ValueKey('tab-shopping')).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(stack().index, 1);
    expect(tester.widget<StvTabBar>(find.byType(StvTabBar).hitTestable()).index, 1);
    await tester.tap(find.byKey(const ValueKey('tab-tasks')).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(stack().index, 0);
  });
}

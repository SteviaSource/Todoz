// Renders the main screens at the design's 412 × 915 dp with the bundled
// fonts and writes PNGs next to the design exports for comparison.
//
//   flutter test tool/screenshots/screens_test.dart
//
// Output: build/screenshots/<nn>-<name>.png (2× = 824 × 1830 px).
// Not part of `flutter test` (lives outside test/).
// Test-only APIs are fine here: this is a test run outside test/.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todoz/models/shopping_list.dart';
import 'package:todoz/screens/app_shell.dart';
import 'package:todoz/screens/splash_screen.dart';
import 'package:todoz/screens/vault_selection_screen.dart';
import 'package:todoz/services/vault_backend.dart';
import 'package:todoz/services/vault_repository.dart';
import 'package:todoz/theme/app_theme.dart';
import 'package:todoz/widgets/task_card.dart';

import '../../test/support/fake_vault_backend.dart';

const _out = 'build/screenshots';
const _size = Size(412, 915);
const _dpr = 2.0;
final _key = GlobalKey();

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }

  await family('Hack', ['Hack-Regular.ttf', 'Hack-Bold.ttf']);
  await family('Fira Sans', ['FiraSans-Regular.ttf', 'FiraSans-SemiBold.ttf']);
  const emoji = '/usr/share/fonts/noto/NotoColorEmoji.ttf';
  if (File(emoji).existsSync()) {
    final bytes = File(emoji).readAsBytesSync();
    await (FontLoader('Noto Color Emoji')..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
  }
}

String _todo(
  String id,
  String title,
  String space, {
  String priority = 'none',
  String due = '',
  String reminders = '',
  bool done = false,
  String body = '',
}) =>
    '---\nid: $id\ntitle: $title\ncategory: ""\npriority: $priority\nspace: $space\ndue: "$due"\n'
    'reminders: "$reminders"\ncompleted: $done\n'
    'created: 2026-12-10T09:00:00.000\nupdated: 2026-12-10T09:00:00.000\n---\n$body\n';

const _zuhause = '''---
title: Zuhause
icon: 🏠
---
## Obst & Gemüse
- [ ] Äpfel · 1 kg
- [ ] Bananen
- [ ] Avocado · 2 Stk
  > die reifen
- [ ] Tomaten
## Brot & Backwaren
- [ ] Brot · Dinkel
- [ ] Croissants · 4
## Vegan
- [ ] Hafermilch · 2 L
- [ ] Falafel
- [ ] Erdnussmus
## Zuletzt gekauft
- [x] Kaffee
- [x] Eier · 10
- [x] Käse
''';

FakeVaultBackend _backend({bool shopping = true, bool tasks = true}) {
  final now = DateTime.now();
  String d(int days, [int h = 0, int m = 0]) {
    final t = DateTime(now.year, now.month, now.day + days, h, m);
    return h == 0 && m == 0 ? t.toIso8601String().substring(0, 10) : t.toIso8601String();
  }

  final b = FakeVaultBackend();
  if (tasks) {
    b
      ..externalWrite(
        'Todoz/todos',
        'a.md',
        _todo('a', 'Call the dentist', 'Private', priority: 'high', due: d(-1, 18), reminders: '60'),
      )
      ..externalWrite(
        'Todoz/todos',
        'b.md',
        _todo(
          'b',
          'Renew passport',
          'Private',
          priority: 'today',
          due: d(0, 23, 30),
          reminders: '60,1440',
          body:
              'Bring the old passport and a **biometric photo**.\n\n- Book the appointment online\n'
              '- Pay the fee by card\n\nhttps://www.bundesdruckerei.de',
        ),
      )
      ..externalWrite(
        'Todoz/todos',
        'c.md',
        _todo(
          'c',
          'Order filament for the visor clip',
          'Private',
          priority: 'medium',
          due: d(2),
          body: 'PETG, black. https://www.prusa3d.com/category/filament/',
        ),
      )
      ..externalWrite('Todoz/todos', 'd.md', _todo('d', 'Back up the vault to the NAS', 'Private', priority: 'low'))
      ..externalWrite(
        'Todoz/todos',
        'e.md',
        _todo(
          'e',
          'Read the Flutter 4 release notes',
          'Private',
          due: d(-5),
          done: true,
          body: 'https://docs.flutter.dev/release/release-notes',
        ),
      )
      ..externalWrite('Todoz/todos', 'h1.md', _todo('h1', 'Water the plants', 'Home', priority: 'medium'))
      ..externalWrite('Todoz/todos', 'w1.md', _todo('w1', 'Review the Q1 roadmap', 'Work', priority: 'high'))
      ..externalWrite('Todoz/todos', 'p1.md', _todo('p1', 'Print the visor clip v3', 'Projects'));
  }
  if (shopping) {
    b
      ..externalWrite(ShoppingList.folder, 'zuhause.md', _zuhause)
      ..externalWrite(
        ShoppingList.folder,
        'drogerie.md',
        '---\ntitle: Drogerie\nicon: 🧴\n---\n## Drogerie\n- [ ] Zahnpasta\n- [ ] Shampoo\n- [ ] Duschgel\n',
      )
      ..externalWrite(ShoppingList.folder, 'party.md', '---\ntitle: Party\nicon: 🎉\n---\n');
  }
  return b;
}

/// A vault whose todo folder can't be read (permission revoked).
class _BrokenBackend extends FakeVaultBackend {
  @override
  Future<List<TodoEntry>> listTodoFiles() async => throw const FileSystemException('Permission denied');
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 50));
  final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _dpr);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

/// 412 × 915 dp with the design's 32 dp status bar and 24 dp gesture bar.
void _phone(WidgetTester tester) {
  tester.view.physicalSize = _size * _dpr;
  tester.view.devicePixelRatio = _dpr;
  tester.view.padding = const FakeViewPadding(top: 32 * _dpr, bottom: 24 * _dpr);
  tester.view.viewPadding = const FakeViewPadding(top: 32 * _dpr, bottom: 24 * _dpr);
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Widget _app(Widget home) => RepaintBoundary(
  key: _key,
  child: MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: home),
);

void main() {
  setUpAll(_loadFonts);

  setUp(() => SharedPreferences.setMockInitialValues({'shopping_selected_list': 'zuhause.md'}));

  Future<VaultRepository> pumpShell(WidgetTester tester, FakeVaultBackend backend, {int tab = 0}) async {
    _phone(tester);
    final repo = VaultRepository.forBackend(backend);
    await tester.pumpWidget(_app(AppShell(repo: repo, vaultPath: '/home/you/Documents/Home', onSwitchVault: () {})));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    if (tab == 1) {
      await tester.tap(find.byKey(const ValueKey('tab-shopping')).hitTestable());
      await _settle(tester);
    }
    return repo;
  }

  Future<void> finish(WidgetTester tester, VaultRepository repo) async {
    await tester.pumpWidget(const SizedBox());
    repo.dispose();
  }

  testWidgets('splash + vault setup', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(const SplashScreen()));
    await _shot(tester, '01-splash');
    await tester.pumpWidget(_app(VaultSelectionScreen(onConfirmed: (_) async {})));
    await tester.pump(const Duration(milliseconds: 100));
    await _shot(tester, '02-vault-setup');
  });

  testWidgets('tasks', (tester) async {
    final repo = await pumpShell(tester, _backend());
    await _shot(tester, '05-tasks');

    // Details.
    await tester.tap(find.text('Renew passport'));
    await _settle(tester);
    await _shot(tester, '08-task-details');
    await tester.tapAt(const Offset(200, 20));
    await _settle(tester);

    // New task.
    await tester.tap(find.text('NEW TASK'));
    await _settle(tester);
    await _shot(tester, '09-new-task');
    await tester.tap(find.text('No notes yet'));
    await _settle(tester);
    await tester.enterText(
      find.byType(TextField).last,
      'PETG in black, 1.75 mm.\n\n- Two rolls if on sale\n- **Check** the spool size',
    );
    await _settle(tester);
    await _shot(tester, '10-notes-editor');
    await tester.tap(find.byTooltip('Close').last);
    await _settle(tester);
    if (find.text('DISCARD').evaluate().isNotEmpty) {
      await tester.tap(find.text('DISCARD'));
      await _settle(tester);
    }
    await tester.tap(find.byTooltip('Close').last);
    await _settle(tester);

    // Delete confirm (swipe left).
    await tester.fling(find.text('Back up the vault to the NAS'), const Offset(-300, 0), 1500);
    await _settle(tester);
    await _shot(tester, '11-delete-task');
    await tester.tap(find.text('DELETE').last);
    await _settle(tester);
    await _shot(tester, '06-tasks-swipe-and-undo');
    await tester.tap(find.text('UNDO'));
    await tester.pump(const Duration(seconds: 4));
    await _settle(tester);

    // Multi-select.
    await tester.longPress(find.byType(TaskCard).first);
    await _settle(tester);
    await tester.tap(find.text('Order filament for the visor clip'));
    await _settle(tester);
    await _shot(tester, '07-multi-select');
    await tester.tap(find.byTooltip('Exit selection'));
    await _settle(tester);

    // Settings, categories, theme colour.
    await tester.tap(find.byTooltip('Settings'));
    await _settle(tester);
    await _shot(tester, '15-settings');
    await tester.tap(find.text('Manage categories'));
    await _settle(tester);
    await _shot(tester, '16-manage-categories');
    await tester.tap(find.byTooltip('Close').last);
    await _settle(tester);
    if (find.text('Theme color').evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Settings'));
      await _settle(tester);
    }
    await tester.tap(find.text('Theme color'));
    await _settle(tester);
    await _shot(tester, '17-theme-color');
    await finish(tester, repo);
  });

  testWidgets('empty category', (tester) async {
    final b = _backend(tasks: false)
      ..externalWrite('Todoz/todos', 'w.md', _todo('w', 'Review the Q1 roadmap', 'Work', priority: 'high'));
    final repo = await pumpShell(tester, b);
    repo.addSpace('Private');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.textContaining('PRIVATE').first);
    await _settle(tester);
    await _shot(tester, '12-empty-category');
    await finish(tester, repo);
  });

  testWidgets('no categories + vault not reachable', (tester) async {
    var repo = await pumpShell(tester, _backend(tasks: false));
    for (final space in [...repo.spaces]) {
      repo.removeSpace(space);
    }
    await tester.pump(const Duration(milliseconds: 100));
    await _shot(tester, '13-no-categories');
    await finish(tester, repo);

    repo = await pumpShell(tester, _BrokenBackend());
    await tester.pump(const Duration(milliseconds: 200));
    await _shot(tester, '14-vault-not-reachable');
    await finish(tester, repo);
  });

  testWidgets('shopping', (tester) async {
    final repo = await pumpShell(tester, _backend(), tab: 1);
    await _shot(tester, '18-shopping');

    await tester.tap(find.text('Bananen'));
    await tester.pump(const Duration(milliseconds: 60));
    await _shot(tester, '19-shopping-tile-pressed');
    await tester.pump(const Duration(milliseconds: 600));
    await _settle(tester);

    await tester.tap(find.text('ADD ITEMS'));
    await _settle(tester);
    await _shot(tester, '20-add-catalogue');
    await tester.enterText(find.byKey(const Key('shopping-add-field')), 'Hafermilch 2l');
    await _settle(tester);
    await _shot(tester, '21-add-suggestions');
    await tester.enterText(find.byKey(const Key('shopping-add-field')), 'Brot, Eier, Tahini 1 Glas');
    await _settle(tester);
    await _shot(tester, '22-add-several');
    await tester.tap(find.byTooltip('Close').last);
    await _settle(tester);

    await tester.longPress(find.text('Hafermilch'));
    await _settle(tester);
    await _shot(tester, '23-edit-item');
    await tester.tap(find.byTooltip('Close').last);
    await _settle(tester);

    await tester.tap(find.byKey(const Key('shopping-list-title')));
    await _settle(tester);
    await _shot(tester, '24-shopping-lists');
    await tester.tap(find.text('NEW LIST'));
    await _settle(tester);
    await tester.enterText(find.byKey(const Key('shopping-new-list-name')), 'Baumarkt');
    await _settle(tester);
    await _shot(tester, '26-new-list');
    await tester.tap(find.text('CANCEL'));
    await _settle(tester);

    await tester.tap(find.byTooltip('List settings'));
    await _settle(tester);
    await _shot(tester, '25-list-settings');
    await finish(tester, repo);
  });

  testWidgets('shopping first use + all done', (tester) async {
    var repo = await pumpShell(tester, _backend(shopping: false), tab: 1);
    await _shot(tester, '27-shopping-first-use');
    await finish(tester, repo);

    final b = _backend(shopping: false)
      ..externalWrite(
        ShoppingList.folder,
        'zuhause.md',
        '---\ntitle: Zuhause\nicon: 🏠\n---\n## Zuletzt gekauft\n- [x] Kaffee\n- [x] Eier · 10\n- [x] Käse\n'
            '- [x] Bananen\n- [x] Brot · Dinkel\n',
      );
    repo = await pumpShell(tester, b, tab: 1);
    await _shot(tester, '28-all-done');
    await finish(tester, repo);
  });
}

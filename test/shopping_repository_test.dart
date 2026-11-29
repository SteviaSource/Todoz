import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/shopping_list.dart';
import 'package:todoz/services/shopping_repository.dart';

import 'support/fake_vault_backend.dart';

const folder = ShoppingList.folder;

void main() {
  late FakeVaultBackend backend;
  late ShoppingRepository repo;

  setUp(() async {
    backend = FakeVaultBackend();
    repo = ShoppingRepository(backend);
  });

  tearDown(() => repo.dispose());

  test('start() creates the folder and loads nothing on a fresh vault', () async {
    await repo.start();
    expect(backend.folders, contains(folder));
    expect(repo.isLoading, isFalse);
    expect(repo.lists, isEmpty);
  });

  test('loads existing lists, sorted by title', () async {
    backend.externalWrite(folder, 'party.md', '---\ntitle: Party\nicon: 🎉\n---\n## Getränke\n- [ ] Bier\n');
    backend.externalWrite(folder, 'zuhause.md', '---\ntitle: Zuhause\n---\n- [ ] Milch\n');
    backend.externalWrite('Todoz/todos', 'task.md', 'not a list');
    await repo.start();
    expect(repo.lists.map((l) => l.title), ['Party', 'Zuhause']);
    expect(repo.list('party.md')!.openItem('Bier'), isNotNull);
  });

  test('createList writes a file with a unique slug', () async {
    await repo.start();
    final a = await repo.createList(title: 'Zuhause', icon: '🏠', itemNames: ['Milch 2L', 'Zahnseide']);
    final b = await repo.createList(title: 'zuhause');
    expect(a.fileName, 'zuhause.md');
    expect(b.fileName, 'zuhause-2.md');
    final md = backend.files['$folder/zuhause.md']!;
    expect(md, contains('title: Zuhause'));
    expect(md, contains('icon: 🏠'));
    expect(md, contains('## Milch & Käse\n- [ ] Milch · 2 L'));
    expect(md, contains('## Drogerie\n- [ ] Zahnseide'));
  });

  test('newItem resolves the catalogue, own items and Sonstiges', () async {
    backend.externalWrite(folder, 'baumarkt.md', '## Werkzeug\n- [ ] Dübel\n');
    await repo.start();
    expect(repo.newItem('Hafermilch 2l').category, 'Milch & Käse');
    expect(repo.newItem('Hafermilch 2l').spec, '2 L');
    expect(repo.newItem('klopapier').name, 'Toilettenpapier');
    expect(repo.newItem('dübel 10x').category, 'Werkzeug'); // learnt own item
    expect(repo.newItem('Quatsch').category, 'Sonstiges');
    expect(repo.ownItems.map((o) => o.name), ['Dübel']);
  });

  group('mutations write through and merge concurrent edits', () {
    setUp(() async {
      backend.externalWrite(folder, 'zuhause.md',
          '---\ntitle: Zuhause\n---\n## Obst & Gemüse\n- [ ] Bananen\n## Milch & Käse\n- [ ] Milch\n');
      await repo.start();
    });

    test('markBought / markOpen', () async {
      await repo.markBought('zuhause.md', 'Bananen');
      expect(repo.list('zuhause.md')!.bought.first.name, 'Bananen');
      expect(backend.files['$folder/zuhause.md'], contains('## Zuletzt gekauft\n- [x] Bananen'));
      await repo.markOpen('zuhause.md', 'Bananen');
      expect(backend.files['$folder/zuhause.md'], isNot(contains('Zuletzt gekauft')));
      expect(repo.list('zuhause.md')!.contains('Bananen'), isTrue);
    });

    test('notifies listeners immediately (optimistic)', () async {
      var notified = 0;
      repo.addListener(() => notified++);
      final f = repo.addItem('zuhause.md', repo.newItem('Brot'));
      expect(notified, 1);
      expect(repo.list('zuhause.md')!.contains('Brot'), isTrue);
      await f;
      expect(notified, greaterThanOrEqualTo(2));
    });

    test('an Obsidian edit made before our write is kept (re-read + merge)', () async {
      backend.beforeWrite = null;
      // Someone adds Eier in Obsidian; our in-memory copy doesn't know yet.
      backend.files['$folder/zuhause.md'] =
          '${backend.files['$folder/zuhause.md']!}- [ ] Eier\n';
      await repo.markBought('zuhause.md', 'Milch');
      final md = backend.files['$folder/zuhause.md']!;
      expect(md, contains('- [ ] Eier'));
      expect(md, contains('- [x] Milch'));
      expect(repo.list('zuhause.md')!.contains('Eier'), isTrue);
    });

    test('toggleItem, updateItem, removeItem, clearBought, updateMeta', () async {
      await repo.toggleItem('zuhause.md', repo.newItem('Butter'));
      expect(repo.list('zuhause.md')!.contains('Butter'), isTrue);
      await repo.toggleItem('zuhause.md', repo.newItem('Butter'));
      expect(repo.list('zuhause.md')!.contains('Butter'), isFalse);

      final milch = repo.list('zuhause.md')!.openItem('Milch')!;
      await repo.updateItem('zuhause.md', 'Milch', milch.copyWith(spec: '2 L', note: 'Hofladen'));
      expect(backend.files['$folder/zuhause.md'], contains('- [ ] Milch · 2 L\n  > Hofladen'));

      await repo.removeItem('zuhause.md', 'Milch');
      expect(backend.files['$folder/zuhause.md'], isNot(contains('Milch')));

      await repo.markBought('zuhause.md', 'Bananen');
      await repo.clearBought('zuhause.md');
      expect(repo.list('zuhause.md')!.bought, isEmpty);

      await repo.updateMeta('zuhause.md', title: 'Daheim', icon: '🛒', order: ['Haushalt']);
      final md = backend.files['$folder/zuhause.md']!;
      expect(md, contains('title: Daheim'));
      expect(md, contains('icon: 🛒'));
      expect(md, contains('order: [Haushalt]'));
    });

    test('a file deleted elsewhere is recreated from memory on write', () async {
      backend.files.remove('$folder/zuhause.md');
      await repo.addItem('zuhause.md', repo.newItem('Brot'));
      expect(backend.files['$folder/zuhause.md'], contains('- [ ] Brot'));
    });

    test('deleteList removes the file', () async {
      await repo.deleteList('zuhause.md');
      expect(repo.lists, isEmpty);
      expect(backend.files.containsKey('$folder/zuhause.md'), isFalse);
    });

    test('writes to one file are serialised', () async {
      final futures = [
        repo.markBought('zuhause.md', 'Bananen'),
        repo.markBought('zuhause.md', 'Milch'),
        repo.addItem('zuhause.md', repo.newItem('Eier 10')),
      ];
      await Future.wait(futures);
      final l = ShoppingList.parse(backend.files['$folder/zuhause.md']!, fileName: 'zuhause.md');
      expect(l.bought.map((i) => i.name), ['Milch', 'Bananen']);
      expect(l.openItem('Eier')!.spec, '10');
    });
  });

  group('sync', () {
    test('pollOnce picks up external changes, and ignores unchanged folders', () async {
      backend.externalWrite(folder, 'zuhause.md', '- [ ] Milch\n');
      await repo.start();
      final readsBefore = backend.reads;
      await repo.pollOnce();
      expect(backend.reads, readsBefore, reason: 'no change → no re-read');

      backend.externalWrite(folder, 'zuhause.md', '- [ ] Milch\n- [ ] Brot\n');
      backend.externalWrite(folder, 'neu.md', '- [ ] Käse\n');
      await repo.pollOnce();
      expect(repo.list('zuhause.md')!.contains('Brot'), isTrue);
      expect(repo.list('neu.md'), isNotNull);
    });

    test('the folder watch triggers a debounced reload', () async {
      await repo.start();
      backend.externalWrite(folder, 'zuhause.md', '- [ ] Milch\n');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(repo.lists, isEmpty, reason: 'still debouncing');
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(repo.list('zuhause.md'), isNotNull);
    });
  });
}

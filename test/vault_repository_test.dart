import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/services/vault_repository.dart';

/// Waits for the repository's first listener notification (e.g., after
/// connect() fires a background reload). Returns immediately if already loaded.
Future<void> waitForReload(VaultRepository repo) async {
  if (repo.todos.isNotEmpty) return;
  await Future(() {
    final completer = Completer<void>();
    void listener() {
      repo.removeListener(listener);
      completer.complete();
    }
    repo.addListener(listener);
    return completer.future;
  });
}

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('todoz-vault-');
  });

  tearDown(() async {
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  });

  test('creates Todoz/todos inside the vault', () async {
    final repo = await VaultRepository.connect(tmp.path);
    expect(Directory('${tmp.path}/Todoz/todos').existsSync(), isTrue);
    repo.dispose();
  });

  test('create → reload reads the todo back from disk', () async {
    final repo = await VaultRepository.connect(tmp.path);
    await repo.create(title: 'Water the fern', category: 'Home');
    expect(repo.todos, hasLength(1));
    expect(repo.todos.single.title, 'Water the fern');

    // Simulate a fresh app start on the same vault.
    final repo2 = await VaultRepository.connect(tmp.path);
    // connect() returns immediately; reload runs in the background.
    await waitForReload(repo2);
    expect(repo2.todos, hasLength(1));
    expect(repo2.todos.single.category, 'Home');
    repo.dispose();
    repo2.dispose();
  });

  test('toggle rewrites the note (completed: true)', () async {
    final repo = await VaultRepository.connect(tmp.path);
    await repo.create(title: 'Call mum');
    final todo = repo.todos.single;
    await repo.toggle(todo);

    final file = File('${tmp.path}/Todoz/todos/${todo.fileName}');
    expect(file.readAsStringSync(), contains('completed: true'));
    repo.dispose();
  });

  test('delete removes the .md file from the vault', () async {
    final repo = await VaultRepository.connect(tmp.path);
    await repo.create(title: 'Temp task');
    final todo = repo.todos.single;
    await repo.delete(todo);

    expect(File('${tmp.path}/Todoz/todos/${todo.fileName}').existsSync(),
        isFalse);
    expect(repo.todos, isEmpty);
    repo.dispose();
  });

  test('external edit (another device) is picked up on reload', () async {
    final repo = await VaultRepository.connect(tmp.path);
    // Wait for the initial background reload to complete
    await waitForReload(repo);
    await repo.create(title: 'Existing task');

    // Another device writes a new note into the vault…
    final md = Todo(
      id: 'z9v2kx',
      title: 'Synced from laptop',
      body: 'Added on the other device',
      due: DateTime(2026, 12, 1),
      created: DateTime(2026, 11, 30),
      updated: DateTime(2026, 11, 30),
    ).toMarkdown();
    File('${tmp.path}/Todoz/todos/synced-from-laptop-z9v2kx.md')
        .writeAsStringSync(md);

    // …and the app reloads (dir watch or manual refresh).
    await repo.reload();
    expect(repo.todos, hasLength(2));
    final synced = repo.todos.firstWhere((t) => t.id == 'z9v2kx');
    expect(synced.title, 'Synced from laptop');
    expect(synced.due, DateTime(2026, 12, 1));
    repo.dispose();
  });

  test('hand-written notes without frontmatter are listed', () async {
    final repo = await VaultRepository.connect(tmp.path);
    File('${tmp.path}/Todoz/todos/manual-note.md')
        .writeAsStringSync('Pay the electric bill!');
    // Wait for the initial background reload to complete, then reload again
    await waitForReload(repo);
    await repo.reload();
    expect(repo.todos, hasLength(1));
    expect(repo.todos.single.body, contains('electric bill'));
    repo.dispose();
  });

  test('spaces are discovered from todos on reload', () async {
    final repo = await VaultRepository.connect(tmp.path);
    await repo.create(title: 'Work task', space: 'Work');
    await repo.create(title: 'Gym task', space: 'Fitness');
    expect(repo.spaces, containsAll(['Private', 'Work', 'Fitness']));
    repo.dispose();
  });

  test('spaces discovered from disk on fresh connect', () async {
    final repo = await VaultRepository.connect(tmp.path);
    await repo.create(title: 'Design review', space: 'Design');
    repo.dispose();

    // Fresh connect should discover the 'Design' space from disk.
    final repo2 = await VaultRepository.connect(tmp.path);
    // connect() returns immediately; reload runs in the background.
    await waitForReload(repo2);
    expect(repo2.spaces, containsAll(['Private', 'Design']));
    repo2.dispose();
  });

  test('addSpace registers a new space', () async {
    final repo = await VaultRepository.connect(tmp.path);
    expect(repo.spaces, isNot(contains('Marketing')));
    repo.addSpace('Marketing');
    expect(repo.spaces, contains('Marketing'));
    repo.dispose();
  });

  test('removeSpace removes a space with no todos', () async {
    final repo = await VaultRepository.connect(tmp.path);
    repo.addSpace('Temp');
    expect(repo.spaces, contains('Temp'));
    expect(repo.removeSpace('Temp'), isTrue);
    expect(repo.spaces, isNot(contains('Temp')));
    repo.dispose();
  });

  test('removeSpace refuses to remove a space with todos', () async {
    final repo = await VaultRepository.connect(tmp.path);
    await repo.create(title: 'Important', space: 'Work');
    expect(repo.spaces, contains('Work'));
    expect(repo.removeSpace('Work'), isFalse);
    expect(repo.spaces, contains('Work'));
    repo.dispose();
  });

  test('spaceHasTodos reports correctly', () async {
    final repo = await VaultRepository.connect(tmp.path);
    await repo.create(title: 'Work task', space: 'Work');
    expect(repo.spaceHasTodos('Work'), isTrue);
    expect(repo.spaceHasTodos('Private'), isFalse);
    repo.dispose();
  });

  test('connect() also starts the shopping lists in Todoz/einkauf', () async {
    Directory('${tmp.path}/Todoz/einkauf').createSync(recursive: true);
    File('${tmp.path}/Todoz/einkauf/zuhause.md')
        .writeAsStringSync('---\ntitle: Zuhause\n---\n- [ ] Milch\n');
    final repo = await VaultRepository.connect(tmp.path);
    final shopping = repo.shopping;
    if (shopping.isLoading) {
      final done = Completer<void>();
      void listener() {
        if (!shopping.isLoading && !done.isCompleted) done.complete();
      }
      shopping.addListener(listener);
      await done.future;
      shopping.removeListener(listener);
    }
    expect(shopping.list('zuhause.md')!.contains('Milch'), isTrue);
    await shopping.markBought('zuhause.md', 'Milch');
    expect(File('${tmp.path}/Todoz/einkauf/zuhause.md').readAsStringSync(),
        contains('- [x] Milch'));
    repo.dispose();
  });
}

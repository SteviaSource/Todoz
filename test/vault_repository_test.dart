import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/services/vault_repository.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('listodo-vault-');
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
    await repo.reload();
    expect(repo.todos, hasLength(1));
    expect(repo.todos.single.body, contains('electric bill'));
    repo.dispose();
  });
}

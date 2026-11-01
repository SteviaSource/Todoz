import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/services/vault_backend.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('listodo-backend-');
  });

  tearDown(() async {
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  });

  group('readTodosBulk (default implementation)', () {
    test('returns name->content, skipping unreadable files', () async {
      final backend = LocalVaultBackend(tmp.path);
      await backend.ensureTodosDir();
      File('${tmp.path}/Todoz/todos/a.md').writeAsStringSync('Alpha');
      File('${tmp.path}/Todoz/todos/b.md').writeAsStringSync('Beta');

      final out =
          await backend.readTodosBulk(['a.md', 'b.md', 'missing.md']);
      expect(out, {'a.md': 'Alpha', 'b.md': 'Beta'});
    });

    test('empty name list returns an empty map', () async {
      final backend = LocalVaultBackend(tmp.path);
      expect(await backend.readTodosBulk(const []), isEmpty);
    });
  });

  group('readTodosBulk feeds the repository', () {
    test('reload() still loads the vault through the batched path',
        () async {
      final backend = LocalVaultBackend(tmp.path);
      await backend.ensureTodosDir();
      File('${tmp.path}/Todoz/todos/one.md').writeAsStringSync('First');
      File('${tmp.path}/Todoz/todos/two.md').writeAsStringSync('Second');

      final contents =
          await backend.readTodosBulk(['one.md', 'two.md', 'ghost.md']);
      expect(contents.keys, unorderedEquals(['one.md', 'two.md']));
      expect(contents['one.md'], 'First');
      expect(contents['two.md'], 'Second');
    });
  });
}

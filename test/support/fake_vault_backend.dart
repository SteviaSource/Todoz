import 'dart:async';

import 'package:todoz/services/vault_backend.dart';

/// In-memory [VaultBackend] for repository and widget tests: no dart:io,
/// so it works inside `testWidgets` without `runAsync`.
class FakeVaultBackend extends VaultBackend {
  FakeVaultBackend();

  /// `folder/name` → content.
  final Map<String, String> files = {};
  final Map<String, DateTime> mtimes = {};
  final Set<String> folders = {};
  int writes = 0;
  int reads = 0;

  /// Called right before each write (simulate a concurrent edit).
  void Function(String folder, String name)? beforeWrite;

  final _changes = StreamController<void>.broadcast();
  var _clock = DateTime(2026, 11, 29, 10);

  DateTime _tick() => _clock = _clock.add(const Duration(seconds: 1));

  /// Simulates an edit from another device / Obsidian.
  void externalWrite(String folder, String name, String content) {
    files['$folder/$name'] = content;
    mtimes['$folder/$name'] = _tick();
    _changes.add(null);
  }

  @override
  String get description => 'fake://vault';

  @override
  Future<void> ensureTodosDir() async => folders.add('Todoz/todos');

  @override
  Future<bool> looksLikeObsidian() async => true;

  @override
  Future<List<TodoEntry>> listTodoFiles() => listFolder('Todoz/todos');

  @override
  Future<String> readTodo(String fileName) => readFile('Todoz/todos', fileName);

  @override
  Future<void> writeTodo(String fileName, String content) =>
      writeFile('Todoz/todos', fileName, content);

  @override
  Future<void> deleteTodo(String fileName) => deleteFile('Todoz/todos', fileName);

  @override
  Future<void> writeAttachment({
    required String id,
    required String fileName,
    required List<int> bytes,
  }) async {}

  @override
  Future<List<String>> listAttachments(String id) async => const [];

  @override
  Future<List<int>> readAttachment(String id, String fileName) async => const [];

  @override
  Future<void> openAttachment(String id, String fileName) async {}

  @override
  Future<void> deleteAttachment(String id, String fileName) async {}

  @override
  Future<void> ensureFolder(String folder) async => folders.add(folder);

  @override
  Future<List<TodoEntry>> listFolder(String folder) async => [
        for (final key in files.keys)
          if (key.startsWith('$folder/') && !key.substring(folder.length + 1).contains('/'))
            TodoEntry(name: key.substring(folder.length + 1), modified: mtimes[key]!),
      ];

  @override
  Future<String> readFile(String folder, String name) async {
    reads++;
    final c = files['$folder/$name'];
    if (c == null) throw StateError('not found: $folder/$name');
    return c;
  }

  @override
  Future<void> writeFile(String folder, String name, String content) async {
    beforeWrite?.call(folder, name);
    writes++;
    files['$folder/$name'] = content;
    mtimes['$folder/$name'] = _tick();
  }

  @override
  Future<void> deleteFile(String folder, String name) async {
    files.remove('$folder/$name');
    mtimes.remove('$folder/$name');
  }

  @override
  Stream<void> watchFolder(String folder) => _changes.stream;
}

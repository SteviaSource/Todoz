import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/todo.dart';

/// Stores todos as Markdown files in `<vault>/Todoz/todos/`.
///
/// This is the whole backend: no database, no server. The Obsidian vault is
/// the source of truth, so picking the same vault on another device loads
/// the same todos (the vault travels via Obsidian Sync, git, Syncthing…).
class VaultRepository extends ChangeNotifier {
  VaultRepository(this.vaultPath)
      : rootDir = Directory('$vaultPath/Todoz'),
        todosDir = Directory('$vaultPath/Todoz/todos');

  final String vaultPath;
  final Directory rootDir;
  final Directory todosDir;

  List<Todo> _todos = const [];
  List<Todo> get todos => List.unmodifiable(_todos);

  Timer? _debounce;
  StreamSubscription<FileSystemEvent>? _watchSub;

  // ------------------------------------------------------------- connection

  /// Creates `Todoz/todos/` inside the vault, loads existing todos and starts
  /// watching the folder so external edits (another device, Obsidian, a git
  /// pull) show up in the UI automatically.
  static Future<VaultRepository> connect(String vaultPath) async {
    final repo = VaultRepository(vaultPath);
    await repo.todosDir.create(recursive: true);
    repo._startWatching();
    repo.reload();
    return repo;
  }

  bool get vaultExists => Directory(vaultPath).existsSync();

  // ------------------------------------------------------------------- read

  void reload() {
    final list = <Todo>[];
    if (todosDir.existsSync()) {
      for (final entity in todosDir.listSync()) {
        if (entity is File && entity.path.toLowerCase().endsWith('.md')) {
          try {
            list.add(Todo.fromFile(entity));
          } catch (e) {
            debugPrint('Skipping unreadable todo ${entity.path}: $e');
          }
        }
      }
    }
    list.sort(_sortTodos);
    _todos = list;
    notifyListeners();
  }

  static int _sortTodos(Todo a, Todo b) {
    if (a.completed != b.completed) return a.completed ? 1 : -1;
    final ad = a.due;
    final bd = b.due;
    if (ad != null && bd != null && ad != bd) return ad.compareTo(bd);
    if (ad != null && bd == null) return -1;
    if (ad == null && bd != null) return 1;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  // ------------------------------------------------------------------ writes

  Future<void> create({
    required String title,
    String body = '',
    String category = '',
    DateTime? due,
  }) async {
    final now = DateTime.now();
    final todo = Todo(
      id: Todo.newId(),
      title: title.trim(),
      body: body.trim(),
      category: category.trim(),
      due: due,
      completed: false,
      created: now,
      updated: now,
    );
    await _write(todo);
    reload();
  }

  Future<void> save(Todo updated) async {
    await _write(updated);
    reload();
  }

  Future<void> toggle(Todo todo) => save(todo.copyWith(
        completed: !todo.completed,
        updated: DateTime.now(),
      ));

  Future<void> delete(Todo todo) async {
    final file = File('${todosDir.path}/${todo.fileName}');
    if (file.existsSync()) {
      await file.delete();
    }
    reload();
  }

  Future<void> _write(Todo todo) async {
    await todosDir.create(recursive: true);
    final file = File('${todosDir.path}/${todo.fileName}');
    await file.writeAsString(todo.toMarkdown());
  }

  // --------------------------------------------------------------- watching

  void _startWatching() {
    if (!todosDir.existsSync()) return;
    _watchSub = todosDir
        .watch()
        .listen((_) => _scheduleReload(), onError: (Object e) {
      debugPrint('vault watch error: $e');
    });
  }

  void _scheduleReload() {
    _debounce?.cancel();
    // Debounce bursts (e.g. a sync tool touching several files at once).
    _debounce = Timer(const Duration(milliseconds: 350), reload);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _watchSub?.cancel();
    super.dispose();
  }
}

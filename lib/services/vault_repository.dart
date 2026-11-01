import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/todo.dart';
import 'vault_backend.dart';


/// Loads, saves and watches todos stored as `.md` notes in the vault.
///
/// Talks to a [VaultBackend] (plain filesystem or Android SAF), so the same
/// app code works on desktop and on privacy-focused Android builds like
/// GrapheneOS.
class VaultRepository extends ChangeNotifier {
  VaultRepository._(this.backend) {
    _startSyncing();
  }

  final VaultBackend backend;
  bool _isReloading = false;

  Timer? _changeDebounceTimer;


  List<Todo> _todos = const [];
  String? _lastError;
  bool _disposed = false;

  StreamSubscription<void>? _watchSub;
  Timer? _pollTimer;
  String _lastSnapshot = '';

  List<Todo> get todos => List.unmodifiable(_todos);

  /// Last access problem, if any (e.g. lost SAF permission on Android).
  String? get lastError => _lastError;

  /// Whether the vault is reached via Android SAF (content URI) or the
  /// plain filesystem.
  bool get isSaf => backend is SafVaultBackend;

  static Future<VaultRepository> connect(String vaultRef) async {
    final backend = _backendFor(vaultRef);
    final repo = VaultRepository._(backend);
    try {
      await backend.ensureTodosDir();
    } catch (e) {
      repo._lastError = 'Could not create the Todoz folder: $e';
    }
    await repo.reload();
    return repo;
  }

  static VaultBackend _backendFor(String vaultRef) =>
      vaultRef.startsWith('content://')
          ? SafVaultBackend(vaultRef)
          : LocalVaultBackend(vaultRef);



  /// Re-reads the vault with a single batched round-trip.
  ///
  /// On Android every platform-channel call is a blocking binder IPC on
  /// the platform thread, so N per-file reads would serialize into seconds
  /// of frozen input/rendering. [VaultBackend.readTodosBulk] collapses the
  /// whole load into one call, and the change snapshot is derived from the
  /// listing we already have (no second `listTodoFiles` round-trip).
  Future<void> reload() async {
    if (_isReloading || _disposed) return;
    _isReloading = true;

    final list = <Todo>[];
    String? error;
    var snapshot = '';
    try {
      final entries = await backend.listTodoFiles();
      snapshot = entries
          .map((e) => '${e.name}:${e.modified.millisecondsSinceEpoch}')
          .join('|');

      final contents =
          await backend.readTodosBulk(entries.map((e) => e.name).toList());
      for (final entry in entries) {
        final content = contents[entry.name];
        if (content == null) continue; // unreadable note — skip it
        try {
          list.add(Todo.parse(content, fallback: entry.modified));
        } catch (_) {
          // Skip malformed notes safely
        }
      }
    } catch (e) {
      error = '$e';
    } finally {
      _isReloading = false;
    }

    if (_disposed) return;
    list.sort(_sortTodos);
    _todos = list;
    _lastError = error;
    if (snapshot.isNotEmpty) _lastSnapshot = snapshot;
    notifyListeners();
  }

  Future<String> _snapshotSafely() async {
    try {
      final entries = await backend.listTodoFiles();
      return entries
          .map((e) => '${e.name}:${e.modified.millisecondsSinceEpoch}')
          .join('|');
    } catch (_) {
      return '';
    }
  }

  // ------------------------------------------------------------ mutations

  Future<Todo> create({
    required String title,
    String body = '',
    String category = '',
    DateTime? due,
  }) async {
    final now = DateTime.now();
    final todo = Todo(
      id: Todo.newId(),
      title: title.trim(),
      body: body,
      category: category,
      due: due,
      completed: false,
      created: now,
      updated: now,
    );
    _todos = [todo, ..._todos];
    notifyListeners();
    try {
      await backend.writeTodo(todo.fileName, todo.toMarkdown());
    } catch (e) {
      _lastError = 'Could not save "$todo": $e';
      notifyListeners();
      rethrow;
    }
    return todo;
  }

  Future<void> save(Todo todo) async {
    final updated = todo.copyWith(updated: DateTime.now());
    _todos = [
      for (final t in _todos) if (t.id == todo.id) updated else t,
    ];
    notifyListeners();
    try {
      await backend.writeTodo(updated.fileName, updated.toMarkdown());
    } catch (e) {
      _lastError = 'Could not save "$todo": $e';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> toggle(Todo todo) => save(todo.copyWith(completed: !todo.completed));

  Future<void> delete(Todo todo) async {
    _todos = [for (final t in _todos) if (t.id != todo.id) t];
    notifyListeners();
    try {
      await backend.deleteTodo(todo.fileName);
    } catch (e) {
      _lastError = 'Could not delete "$todo": $e';
      notifyListeners();
      rethrow;
    }
  }

  // ------------------------------------------------------------ sync loop


  void _startSyncing() {
    try {
      // Debounce incoming stream changes so file-read loops don't lock the thread
      _watchSub = backend.changes.listen(
        (_) {
          _changeDebounceTimer?.cancel();
          _changeDebounceTimer = Timer(const Duration(milliseconds: 1000), () {
            _poll();
          });
        },
        onError: (_) {},
      );
    } catch (_) {
      // No watch support here; polling covers it.
    }
    _pollTimer = Timer.periodic(const Duration(seconds: 15), (_) => _poll());
  }

  void _poll() {
    unawaited(_pollOnce());
  }

  Future<void> _pollOnce() async {
      if (_disposed) return;
      // Use compute or microtask delay to prevent blocking frame rendering
      final snapshot = await Future.microtask(() => _snapshotSafely());
      if (_disposed || snapshot.isEmpty || snapshot == _lastSnapshot) return;
      _lastSnapshot = snapshot;
      await reload();
    }

@override
  void dispose() {
    _pollTimer?.cancel();
    _changeDebounceTimer?.cancel();
    _watchSub?.cancel();
    _disposed = true;
    super.dispose();
  }

  static int _sortTodos(Todo a, Todo b) {
    if (a.completed != b.completed) {
      return a.completed ? 1 : -1; // open tasks first
    }
    if (a.due != null && b.due != null) {
      final byDue = a.due!.compareTo(b.due!);
      if (byDue != 0) return byDue;
    }
    return b.updated.compareTo(a.updated);
  }
}

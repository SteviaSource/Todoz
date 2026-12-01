import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/todo.dart';
import '../services/notification_service.dart';
import 'shopping_repository.dart';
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

  /// Shopping lists in `Todoz/einkauf/`, synced by the same poll loop.
  late final ShoppingRepository shopping = ShoppingRepository(backend);

  bool _isReloading = false;

  Timer? _changeDebounceTimer;

  List<Todo> _todos = const [];
  String? _lastError;
  bool _disposed = false;
  bool _isLoading = true;

  StreamSubscription<void>? _watchSub;
  Timer? _pollTimer;
  String _lastSnapshot = '';

  /// The spaces (e.g. `Private`, `Work`) todos can be filed under.
  /// Stored as a list to preserve user-defined tab order.
  final List<String> _spaces = ['Private'];

  List<Todo> get todos => List.unmodifiable(_todos);

  /// Whether the first reload has completed.
  /// Used to show a loading indicator on the home screen while todos load.
  bool get isLoading => _isLoading;

  /// Known spaces in user-defined tab order.
  List<String> get spaces => List.unmodifiable(_spaces);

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
    // Return the repo immediately — reload runs in the background.
    // The home screen appears instantly; ListenableBuilder rebuilds when
    // the first reload completes and notifyListeners() fires.
    unawaited(repo.reload());
    unawaited(repo.shopping.start());
    return repo;
  }

  /// A repository over an in-memory backend (widget tests): same start-up
  /// as [connect], minus the folder creation and backend choice.
  @visibleForTesting
  static VaultRepository forBackend(VaultBackend backend) {
    final repo = VaultRepository._(backend);
    unawaited(repo.reload());
    unawaited(repo.shopping.start());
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
    list.sort(Todo.compareForDisplay);
    _todos = list;
    _lastError = error;
    if (snapshot.isNotEmpty) _lastSnapshot = snapshot;
    _discoverSpaces(list);
    _isLoading = false;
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

  /// Discovers all unique spaces from the loaded todos and adds them to the list.
  void _discoverSpaces(List<Todo> todos) {
    for (final todo in todos) {
      if (todo.space.isNotEmpty && !_spaces.contains(todo.space)) {
        _spaces.add(todo.space);
      }
    }
  }

  /// Registers a new todo space (e.g. when a task is filed under one).
  void addSpace(String space) {
    final normalized = space.trim();
    if (normalized.isEmpty) return;
    if (!_spaces.contains(normalized)) {
      _spaces.add(normalized);
      notifyListeners();
    }
  }

  /// Removes a space if no todos are assigned to it.
  /// Returns `true` if the space was removed, `false` if it had todos assigned.
  bool removeSpace(String space) {
    final hasTodos = _todos.any((t) => t.space == space);
    if (hasTodos) return false;
    if (_spaces.remove(space)) {
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Reorders spaces so the tab bar reflects the user's preferred order.
  void reorderSpaces(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    if (newIndex >= _spaces.length) newIndex = _spaces.length - 1;
    final item = _spaces.removeAt(oldIndex);
    _spaces.insert(newIndex, item);
    notifyListeners();
  }

  /// Checks whether any todos are assigned to the given space.
  bool spaceHasTodos(String space) {
    return _todos.any((t) => t.space == space);
  }

  // ------------------------------------------------------------ mutations

  Future<Todo> create({
    required String title,
    String body = '',
    String category = '',
    DateTime? due,
    TodoPriority priority = TodoPriority.none,
    String space = 'Private',
    List<int> reminders = const [],
  }) async {
    final now = DateTime.now();
    final todo = Todo(
      id: Todo.newId(),
      title: title.trim(),
      body: body,
      category: category,
      due: due,
      priority: priority,
      space: space,
      reminders: reminders,
      completed: false,
      created: now,
      updated: now,
    );
    if (todo.space.isNotEmpty && !_spaces.contains(todo.space)) {
      _spaces.add(todo.space);
    }
    _todos = [todo, ..._todos];
    notifyListeners();
    try {
      await backend.writeTodo(todo.fileName, todo.toMarkdown());
    } catch (e) {
      _lastError = 'Could not save "$todo": $e';
      notifyListeners();
      rethrow;
    }
    unawaited(NotificationService.schedule(todo));
    return todo;
  }

  Future<void> save(Todo todo) async {
    final updated = todo.copyWith(updated: DateTime.now());
    if (updated.space.isNotEmpty && !_spaces.contains(updated.space)) {
      _spaces.add(updated.space);
    }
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
    unawaited(NotificationService.schedule(updated));
  }

  Future<void> toggle(Todo todo) async {
    final completed = !todo.completed;
    await save(todo.copyWith(completed: completed));
    if (completed) {
      unawaited(NotificationService.cancel(todo.id));
    } else {
      unawaited(NotificationService.schedule(todo));
    }
  }

  Future<void> delete(Todo todo) async {
    _todos = [for (final t in _todos) if (t.id != todo.id) t];
    notifyListeners();
    unawaited(NotificationService.cancel(todo.id));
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
      unawaited(shopping.pollOnce());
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
    shopping.dispose();
    super.dispose();
  }

  /// Sorts todos for the main list: open tasks first, then by priority
  /// (`TODAY` > `HIGH` > `MEDIUM` > `LOW` > `None`), then by due
  /// date/time; completed tasks sink to the bottom.
  static int compareTodos(Todo a, Todo b) => Todo.compareForDisplay(a, b);
}

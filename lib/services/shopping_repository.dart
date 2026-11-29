import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/shopping_catalogue.dart';
import '../models/shopping_list.dart';
import 'vault_backend.dart';

/// Loads, saves and watches the shopping lists in `<vault>/Todoz/einkauf/`.
///
/// Like [VaultRepository] it only talks to a [VaultBackend] (Local or SAF).
/// It's owned by the [VaultRepository] and driven by the same sync loop
/// ([VaultRepository] calls [pollOnce] on every 15 s tick), plus its own
/// debounced folder watch where the platform supports one.
///
/// **Concurrent edits:** every mutation is a pure, name-based operation on
/// a [ShoppingList]. It is applied optimistically to memory, then — inside
/// a per-file write queue — re-applied to a *fresh read* of the file
/// before writing. An Obsidian edit made in the meantime is merged instead
/// of clobbered.
class ShoppingRepository extends ChangeNotifier {
  ShoppingRepository(this.backend);

  final VaultBackend backend;

  static const folder = ShoppingList.folder;

  Map<String, ShoppingList> _lists = const {};
  bool _isLoading = true;
  bool _isReloading = false;
  bool _reloadAgain = false;
  bool _disposed = false;
  String? _lastError;
  String _lastSnapshot = '';
  int _pendingWrites = 0;
  final Map<String, Future<void>> _writeQueue = {};
  StreamSubscription<void>? _watchSub;
  Timer? _changeDebounce;

  /// Lists sorted by title.
  List<ShoppingList> get lists {
    final out = _lists.values.toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return out;
  }

  ShoppingList? list(String fileName) => _lists[fileName];

  bool get isLoading => _isLoading;
  String? get lastError => _lastError;

  /// Items the user made themselves (not in the catalogue), learnt from all
  /// lists, so they're suggested with their category next time.
  List<CatalogueItem> get ownItems {
    final seen = <String>{};
    final out = <CatalogueItem>[];
    for (final l in _lists.values) {
      for (final i in [...l.items, ...l.bought]) {
        if (ShoppingCatalogue.lookup(i.name) != null) continue;
        if (!seen.add(i.key)) continue;
        out.add(CatalogueItem(i.name, i.displayEmoji, i.effectiveCategory));
      }
    }
    return out;
  }

  /// Catalogue entry or own item for [name].
  CatalogueItem? lookup(String name) {
    final c = ShoppingCatalogue.lookup(name);
    if (c != null) return c;
    final key = ShoppingCatalogue.fold(name);
    for (final o in ownItems) {
      if (ShoppingCatalogue.fold(o.name) == key) return o;
    }
    return null;
  }

  // ------------------------------------------------------------ loading

  /// Prepares the folder and starts watching it. Call once after creation.
  Future<void> start() async {
    try {
      await backend.ensureFolder(folder);
    } catch (e) {
      _lastError = 'Could not create $folder: $e';
    }
    try {
      _watchSub = backend.watchFolder(folder).listen(
        (_) {
          _changeDebounce?.cancel();
          _changeDebounce = Timer(const Duration(milliseconds: 1000), () {
            unawaited(pollOnce());
          });
        },
        onError: (_) {},
      );
    } catch (_) {
      // No watch support; the poll loop covers it.
    }
    await reload();
  }

  /// Re-reads every list in one batched round-trip.
  Future<void> reload() async {
    if (_disposed) return;
    if (_isReloading || _pendingWrites > 0) {
      // A write is in flight: reading now could show the pre-write state
      // and make the UI flicker back. Reload once the writes are done.
      _reloadAgain = true;
      return;
    }
    _isReloading = true;
    final next = <String, ShoppingList>{};
    String? error;
    var snapshot = '';
    try {
      final entries = await backend.listFolder(folder);
      snapshot = _snapshotOf(entries);
      final contents =
          await backend.readFilesBulk(folder, entries.map((e) => e.name).toList());
      for (final e in entries) {
        final c = contents[e.name];
        if (c == null) continue;
        try {
          next[e.name] = ShoppingList.parse(c, fileName: e.name);
        } catch (_) {
          // Unparseable file: skip it, never crash the tab.
        }
      }
    } catch (e) {
      error = '$e';
    } finally {
      _isReloading = false;
    }
    if (_disposed) return;
    if (error == null) {
      _lists = next;
      _lastSnapshot = snapshot;
    }
    _lastError = error;
    _isLoading = false;
    notifyListeners();
    if (_reloadAgain && _pendingWrites == 0) {
      _reloadAgain = false;
      await reload();
    }
  }

  /// One tick of the sync loop: reload when the folder listing changed.
  Future<void> pollOnce() async {
    if (_disposed || _pendingWrites > 0) return;
    try {
      final snapshot = _snapshotOf(await backend.listFolder(folder));
      if (snapshot == _lastSnapshot) return;
    } catch (_) {
      return;
    }
    await reload();
  }

  static String _snapshotOf(List<TodoEntry> entries) {
    final sorted = [...entries]..sort((a, b) => a.name.compareTo(b.name));
    return sorted.map((e) => '${e.name}:${e.modified.millisecondsSinceEpoch}').join('|');
  }

  // ------------------------------------------------------------ list CRUD

  /// Creates a new list file and returns it.
  Future<ShoppingList> createList({
    required String title,
    String icon = ShoppingList.defaultIcon,
    List<String> itemNames = const [],
    List<ShoppingItem> items = const [],
  }) async {
    final base = ShoppingList.slugify(title);
    var fileName = '$base.md';
    var n = 2;
    while (_lists.containsKey(fileName)) {
      fileName = '$base-${n++}.md';
    }
    var list = ShoppingList(fileName: fileName, title: title.trim(), icon: icon);
    for (final i in items) {
      list = list.addItem(i.copyWith(bought: false));
    }
    for (final name in itemNames) {
      list = list.addItem(newItem(name));
    }
    _lists = {..._lists, fileName: list};
    notifyListeners();
    await _enqueue(fileName, () async {
      await backend.writeFile(folder, fileName, list.toMarkdown());
    });
    return list;
  }

  Future<void> deleteList(String fileName) async {
    _lists = {..._lists}..remove(fileName);
    notifyListeners();
    await _enqueue(fileName, () => backend.deleteFile(folder, fileName));
  }

  // ------------------------------------------------------------ item ops

  /// Builds an item for [input] (`Milch 2L`), using the catalogue/own
  /// items for the category; unknown → Sonstiges.
  ShoppingItem newItem(String input, {String? category}) {
    final parsed = ShoppingCatalogue.parseEntry(input);
    final known = lookup(parsed.name);
    return ShoppingItem(
      name: known?.name ?? parsed.name,
      spec: parsed.spec,
      category: category ?? known?.category ?? ShoppingCatalogue.fallbackCategory,
    );
  }

  Future<void> addItems(String fileName, List<ShoppingItem> items) =>
      mutate(fileName, (l) {
        var next = l;
        for (final i in items) {
          next = next.addItem(i);
        }
        return next;
      });

  Future<void> addItem(String fileName, ShoppingItem item) =>
      mutate(fileName, (l) => l.addItem(item));

  Future<void> markBought(String fileName, String name) =>
      mutate(fileName, (l) => l.markBought(name));

  Future<void> markOpen(String fileName, String name) =>
      mutate(fileName, (l) => l.markOpen(name));

  Future<void> removeItem(String fileName, String name) =>
      mutate(fileName, (l) => l.removeItem(name));

  Future<void> updateItem(String fileName, String originalName, ShoppingItem updated) =>
      mutate(fileName, (l) => l.updateItem(originalName, updated));

  /// Toggles a catalogue tile: on the list → removed, else added.
  Future<void> toggleItem(String fileName, ShoppingItem item) => mutate(
        fileName,
        (l) => l.contains(item.name) ? l.removeItem(item.name) : l.addItem(item),
      );

  Future<void> clearBought(String fileName) => mutate(fileName, (l) => l.clearBought());

  Future<void> updateMeta(
    String fileName, {
    String? title,
    String? icon,
    List<String>? order,
  }) =>
      mutate(fileName, (l) => l.copyWith(title: title, icon: icon, order: order));

  /// Applies [op] optimistically, then re-reads the file, re-applies [op]
  /// to the fresh content and writes the result (merge, don't clobber).
  Future<void> mutate(String fileName, ShoppingList Function(ShoppingList) op) async {
    final current = _lists[fileName];
    if (current == null) return;
    _lists = {..._lists, fileName: op(current)};
    notifyListeners();
    await _enqueue(fileName, () async {
      ShoppingList base;
      try {
        base = ShoppingList.parse(
          await backend.readFile(folder, fileName),
          fileName: fileName,
        );
      } catch (_) {
        // File gone or unreadable: fall back to what we have in memory.
        base = _lists[fileName] ?? current;
      }
      final merged = op(base);
      await backend.writeFile(folder, fileName, merged.toMarkdown());
      if (!_disposed && _lists.containsKey(fileName)) {
        _lists = {..._lists, fileName: merged};
        notifyListeners();
      }
    });
  }

  /// Serialises writes per file; errors surface as [lastError].
  Future<void> _enqueue(String fileName, Future<void> Function() job) {
    _pendingWrites++;
    final previous = _writeQueue[fileName] ?? Future<void>.value();
    final next = previous.then((_) => job()).catchError((Object e) {
      _lastError = 'Could not save $fileName: $e';
      if (!_disposed) notifyListeners();
    }).whenComplete(() {
      _pendingWrites--;
      if (_pendingWrites == 0 && _reloadAgain && !_disposed) {
        _reloadAgain = false;
        unawaited(reload());
      }
    });
    _writeQueue[fileName] = next;
    return next;
  }

  @override
  void dispose() {
    _disposed = true;
    _changeDebounce?.cancel();
    _watchSub?.cancel();
    super.dispose();
  }
}

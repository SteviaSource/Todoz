import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

/// A file inside the vault's todo folder.
class TodoEntry {
  const TodoEntry({required this.name, required this.modified});

  final String name;
  final DateTime modified;
}

/// How the app reaches the Obsidian vault on this device.
///
/// - [LocalVaultBackend]: plain filesystem (desktop, or any device where the
///   path is directly readable).
/// - [SafVaultBackend]: Android Storage Access Framework content URI — the
///   only way to touch shared storage on privacy-focused Android builds
///   (GrapheneOS has no "All files access" screen at all).
/// - [IosVaultBackend]: iOS security-scoped URL with bookmark persistence —
///   the only way to touch shared storage on iOS (sandboxed File Provider
///   paths from file_picker are not writable via dart:io).
abstract class VaultBackend {
  const VaultBackend();

  /// Human-friendly identifier of the vault (path or URI).
  String get description;

  /// Creates the `Todoz/todos` folder tree if needed.
  Future<void> ensureTodosDir();

  /// True when the vault root contains a `.obsidian` folder.
  Future<bool> looksLikeObsidian();

  /// Files in `Todoz/todos/` (name + mtime, for change detection).
  Future<List<TodoEntry>> listTodoFiles();

  Future<String> readTodo(String fileName);
  Future<void> writeTodo(String fileName, String content);
  Future<void> deleteTodo(String fileName);

  /// Write binary [bytes] into the vault's attachments folder
  /// for the given todo [id], storing it as [fileName].
  Future<void> writeAttachment({
    required String id,
    required String fileName,
    required List<int> bytes,
  });

  /// List attached files for the given todo [id].
  /// Returns a list of file names stored in the attachments folder.
  Future<List<String>> listAttachments(String id);

  /// Read the binary content of an attachment for the given todo [id].
  Future<List<int>> readAttachment(String id, String fileName);

  /// Open an attachment file with the default system app.
  Future<void> openAttachment(String id, String fileName);

  /// Delete an attachment file from the vault.
  Future<void> deleteAttachment(String id, String fileName);

  /// Reads [fileNames] from the todos folder, returning `name -> content`.
  ///
  /// Backends that cross a process boundary (Android SAF) should implement
  /// this as a single batched round-trip: each individual [readTodo] is a
  /// blocking platform-channel call, and N sequential ones freeze the
  /// platform thread while the vault loads. The default implementation
  /// reads the files concurrently.
  Future<Map<String, String>> readTodosBulk(List<String> fileNames) async {
    final contents = <String, String>{};
    await Future.wait(
      fileNames.map((name) async {
        try {
          contents[name] = await readTodo(name);
        } catch (_) {
          // Unreadable note: skip it, the batch still reports the rest.
        }
      }),
    );
    return contents;
  }

  /// Filesystem change events, when available. Polling covers the rest.
  Stream<void> get changes => const Stream.empty();
}

/// Direct filesystem access (Linux/macOS/Windows desktop).
class LocalVaultBackend extends VaultBackend {
  LocalVaultBackend(this.vaultPath);

  final String vaultPath;

  @override
  String get description => vaultPath;

  Directory get _todosDir => Directory('$vaultPath/Todoz/todos');

  @override
  Stream<void> get changes {
    final dir = _todosDir;
    if (!dir.existsSync()) return const Stream.empty();
    return dir.watch();
  }

  @override
  Future<void> ensureTodosDir() async {
    await _todosDir.create(recursive: true);
  }

  @override
  Future<bool> looksLikeObsidian() async {
    return Directory('$vaultPath/.obsidian').existsSync();
  }

  @override
  Future<List<TodoEntry>> listTodoFiles() async {
    final dir = _todosDir;
    if (!await dir.exists()) return const [];
    final entities = await dir.list().toList();
    final sep = Platform.pathSeparator;
    return [
      for (final e in entities)
        if (e is File && e.path.toLowerCase().endsWith('.md'))
          TodoEntry(
            name: e.path.split(sep).last,
            modified: (await e.stat()).modified,
          ),
    ];
  }

  @override
  Future<String> readTodo(String fileName) async {
    return File('$vaultPath/Todoz/todos/$fileName').readAsString();
  }

  @override
  Future<void> writeTodo(String fileName, String content) async {
    await File('$vaultPath/Todoz/todos/$fileName').writeAsString(content);
  }

  @override
  Future<void> deleteTodo(String fileName) async {
    await File('$vaultPath/Todoz/todos/$fileName').delete();
  }

  @override
  Future<void> writeAttachment({
    required String id,
    required String fileName,
    required List<int> bytes,
  }) async {
    final destDir = Directory('$vaultPath/Todoz/attachments/$id');
    await destDir.create(recursive: true);
    await File('${destDir.path}/$fileName').writeAsBytes(bytes);
  }

  @override
  Future<List<String>> listAttachments(String id) async {
    final dir = Directory('$vaultPath/Todoz/attachments/$id');
    if (!await dir.exists()) return const [];
    final entities = await dir.list().toList();
    return [
      for (final e in entities)
        if (e is File) e.path.split(Platform.pathSeparator).last,
    ];
  }

  @override
  Future<List<int>> readAttachment(String id, String fileName) async {
    return File('$vaultPath/Todoz/attachments/$id/$fileName').readAsBytes();
  }

  @override
  Future<void> openAttachment(String id, String fileName) async {
    // On desktop, opening a local file is handled by the platform
    // (e.g. url_launcher). For now, just return — the widget will
    // handle opening via url_launcher for local files.
    final file = File('$vaultPath/Todoz/attachments/$id/$fileName');
    if (!await file.exists()) throw StateError('attachment not found: $fileName');
    // Desktop: the file is directly accessible; the widget uses open_file or similar
  }

  @override
  Future<void> deleteAttachment(String id, String fileName) async {
    final file = File('$vaultPath/Todoz/attachments/$id/$fileName');
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Opens the native directory picker. Returns null when cancelled.
  static Future<LocalVaultBackend?> pick() async {
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Choose your Obsidian vault',
      initialDirectory: Directory.current.path,
    );
    if (path == null) return null;
    return LocalVaultBackend(path);
  }
}

/// Android SAF access through the `listodo/vault` method channel.
class SafVaultBackend extends VaultBackend {
  SafVaultBackend(this.uriString);

  /// The `content://…/tree/…` URI of the picked vault folder.
  final String uriString;

  static const MethodChannel _channel = MethodChannel('listodo/vault');

  /// Dedicated channel on which the native side *pushes* the picker's
  /// outcome. A MethodChannel.Result is one-shot: the plugin must not keep
  /// it and reply from onActivityResult, because Android can deliver the
  /// activity result after that reply was already closed (duplicate
  /// delivery, engine teardown) — replying again crashes with
  /// "IllegalStateException: Reply already submitted".
  static const MethodChannel _resultChannel =
      MethodChannel('listodo/vault_result');

  /// Resolved when the SAF picker reports back (URI, or null if cancelled).
  static Completer<String?>? _pendingOpen;
  /// Single-flight guard so a double-tap doesn't orphan a waiting future.
  static Future<SafVaultBackend?>? _pickInFlight;

  @override
  String get description => uriString;

  @override
  Future<void> ensureTodosDir() => _channel.invokeMethod('ensureDir', {
        'uri': uriString,
        'path': 'Todoz/todos',
      });

  @override
  Future<bool> looksLikeObsidian() async {
    try {
      return await _channel
              .invokeMethod<bool>('looksLikeObsidian', {'uri': uriString}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<TodoEntry>> listTodoFiles() async {
    final raw = await _channel.invokeMethod<List<dynamic>>(
      'listDir',
      {'uri': uriString, 'path': 'Todoz/todos'},
    );
    if (raw == null) return const [];
    return [
      for (final item in raw)
        if (item is Map && (item['isDir'] as bool? ?? false) == false)
          TodoEntry(
            name: item['name'] as String,
            modified: DateTime.fromMillisecondsSinceEpoch(
              (item['modified'] as num?)?.toInt() ?? 0,
            ),
          ),
    ];
  }

  @override
  Future<String> readTodo(String fileName) async {
    final content = await _channel.invokeMethod<String>(
      'read',
      {'uri': uriString, 'path': 'Todoz/todos/$fileName'},
    );
    if (content == null) throw StateError('read returned null for $fileName');
    return content;
  }

  /// One round-trip for the whole batch: the native side lists the folder
  /// once and opens each file, so loading N todos costs 1 channel call +
  /// 1 listing + N opens instead of N channel calls + 3N `findFile` IPCs.
  @override
  Future<Map<String, String>> readTodosBulk(List<String> fileNames) async {
    if (fileNames.isEmpty) return const {};
    final raw = await _channel.invokeMethod<dynamic>(
      'readAll',
      {'uri': uriString, 'path': 'Todoz/todos', 'names': fileNames},
    );
    if (raw is! Map) return const {};
    return {
      for (final e in raw.entries)
        if (e.key is String && e.value is String)
          e.key as String: e.value as String,
    };
  }

  @override
  Future<void> writeTodo(String fileName, String content) =>
      _channel.invokeMethod('write', {
        'uri': uriString,
        'path': 'Todoz/todos/$fileName',
        'content': content,
      });

  @override
  Future<void> deleteTodo(String fileName) => _channel.invokeMethod('delete',
      {'uri': uriString, 'path': 'Todoz/todos/$fileName'});

  @override
  Future<void> writeAttachment({
    required String id,
    required String fileName,
    required List<int> bytes,
  }) =>
      _channel.invokeMethod('copyFile', {
        'uri': uriString,
        'path': 'Todoz/attachments/$id/$fileName',
        'bytes': bytes,
      });

  @override
  Future<List<String>> listAttachments(String id) async {
    final raw = await _channel.invokeMethod<List<dynamic>>(
      'listAttachments',
      {'uri': uriString, 'id': id},
    );
    if (raw == null) return const [];
    return [for (final item in raw) if (item is String) item];
  }

  @override
  Future<List<int>> readAttachment(String id, String fileName) async {
    final raw = await _channel.invokeMethod<Uint8List>(
      'readAttachment',
      {'uri': uriString, 'id': id, 'fileName': fileName},
    );
    if (raw == null) throw StateError('readAttachment returned null for $fileName');
    return raw.toList();
  }

  @override
  Future<void> openAttachment(String id, String fileName) =>
      _channel.invokeMethod('openFile', {
        'uri': uriString,
        'id': id,
        'fileName': fileName,
      });

  @override
  Future<void> deleteAttachment(String id, String fileName) =>
      _channel.invokeMethod('deleteAttachment', {
        'uri': uriString,
        'id': id,
        'fileName': fileName,
      });

  /// Launches ACTION_OPEN_DOCUMENT_TREE. Returns null when cancelled.
  ///
  /// The picker's outcome arrives on [_resultChannel] whenever the user
  /// decides, so `openVault` itself reports back immediately and we wait on
  /// a completer.
  static Future<SafVaultBackend?> pick() {
    final existing = _pickInFlight;
    if (existing != null) return existing;

    final completer = Completer<String?>();
    _pendingOpen = completer;
    _resultChannel.setMethodCallHandler(_handleResult);

    final future = () async {
      try {
        await _channel.invokeMethod<void>('openVault');
      } catch (e) {
        _pendingOpen = null;
        _pickInFlight = null;
        rethrow;
      }
      final uri = await completer.future;
      _pickInFlight = null;
      if (uri == null) return null; // cancelled
      return SafVaultBackend(uri);
    }();

    _pickInFlight = future;
    return future;
  }

  /// Native -> Dart notification of the picker's outcome.
  static Future<void> _handleResult(MethodCall call) async {
    if (call.method != 'openVaultResult') return;
    final completer = _pendingOpen;
    if (completer == null) return; // stale or duplicate delivery
    _pendingOpen = null;
    final args = call.arguments;
    final uri = args is Map ? args['uri'] : null;
    completer.complete(uri is String ? uri : null);
  }

  /// Whether the persistable read+write grant is still in effect.
  static Future<bool> hasAccess(String uri) async {
    try {
      return await _channel.invokeMethod<bool>('hasAccess', {'uri': uri}) ??
          false;
    } catch (_) {
      return false;
    }
  }
}

/// iOS vault access through security-scoped URLs and bookmarks.
///
/// Works like [SafVaultBackend] but uses iOS UIDocumentPickerViewController
/// and bookmark data instead of Android SAF content URIs.
class IosVaultBackend extends VaultBackend {
  IosVaultBackend(this.uriString);

  /// The `ios-vault://<base64-bookmark>` URI of the picked vault folder.
  final String uriString;

  static const MethodChannel _channel = MethodChannel('listodo/vault');

  /// Dedicated channel on which the native side pushes the picker's outcome.
  static const MethodChannel _resultChannel =
      MethodChannel('listodo/vault_result');

  /// Resolved when the picker reports back (URI, or null if cancelled).
  static Completer<String?>? _pendingOpen;
  /// Single-flight guard so a double-tap doesn't orphan a waiting future.
  static Future<IosVaultBackend?>? _pickInFlight;

  /// Extract the base64 bookmark from the URI string.
  String get bookmark {
    if (uriString.startsWith('ios-vault://')) {
      return uriString.substring('ios-vault://'.length);
    }
    return uriString;
  }

  @override
  String get description => 'Vault (iOS)';

  Map<String, dynamic> _args() => {'bookmark': bookmark};

  @override
  Future<void> ensureTodosDir() => _channel.invokeMethod('ensureDir', _args());

  @override
  Future<bool> looksLikeObsidian() async {
    try {
      return await _channel
              .invokeMethod<bool>('looksLikeObsidian', _args()) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<TodoEntry>> listTodoFiles() async {
    final raw = await _channel.invokeMethod<List<dynamic>>(
      'listDir',
      {..._args(), 'path': 'Todoz/todos'},
    );
    if (raw == null) return const [];
    return [
      for (final item in raw)
        if (item is Map && (item['isDir'] as bool? ?? false) == false)
          TodoEntry(
            name: item['name'] as String,
            modified: DateTime.fromMillisecondsSinceEpoch(
              (item['modified'] as num?)?.toInt() ?? 0,
            ),
          ),
    ];
  }

  @override
  Future<String> readTodo(String fileName) async {
    final content = await _channel.invokeMethod<String>(
      'read',
      {..._args(), 'path': 'Todoz/todos/$fileName'},
    );
    if (content == null) throw StateError('read returned null for $fileName');
    return content;
  }

  @override
  Future<Map<String, String>> readTodosBulk(List<String> fileNames) async {
    if (fileNames.isEmpty) return const {};
    final raw = await _channel.invokeMethod<dynamic>(
      'readAll',
      {..._args(), 'path': 'Todoz/todos', 'names': fileNames},
    );
    if (raw is! Map) return const {};
    return {
      for (final e in raw.entries)
        if (e.key is String && e.value is String)
          e.key as String: e.value as String,
    };
  }

  @override
  Future<void> writeTodo(String fileName, String content) =>
      _channel.invokeMethod('write', {
        ..._args(),
        'path': 'Todoz/todos/$fileName',
        'content': content,
      });

  @override
  Future<void> deleteTodo(String fileName) => _channel.invokeMethod('delete',
      {..._args(), 'path': 'Todoz/todos/$fileName'});

  @override
  Future<void> writeAttachment({
    required String id,
    required String fileName,
    required List<int> bytes,
  }) =>
      _channel.invokeMethod('copyFile', {
        ..._args(),
        'path': 'Todoz/attachments/$id/$fileName',
        'bytes': bytes,
      });

  @override
  Future<List<String>> listAttachments(String id) async {
    final raw = await _channel.invokeMethod<List<dynamic>>(
      'listAttachments',
      {..._args(), 'id': id},
    );
    if (raw == null) return const [];
    return [for (final item in raw) if (item is String) item];
  }

  @override
  Future<List<int>> readAttachment(String id, String fileName) async {
    final raw = await _channel.invokeMethod<Uint8List>(
      'readAttachment',
      {..._args(), 'id': id, 'fileName': fileName},
    );
    if (raw == null) throw StateError('readAttachment returned null for $fileName');
    return raw.toList();
  }

  @override
  Future<void> openAttachment(String id, String fileName) =>
      _channel.invokeMethod('openFile', {
        ..._args(),
        'id': id,
        'fileName': fileName,
      });

  @override
  Future<void> deleteAttachment(String id, String fileName) =>
      _channel.invokeMethod('deleteAttachment', {
        ..._args(),
        'id': id,
        'fileName': fileName,
      });

  /// Launches the iOS directory picker. Returns null when cancelled.
  static Future<IosVaultBackend?> pick() {
    final existing = _pickInFlight;
    if (existing != null) return existing;

    final completer = Completer<String?>();
    _pendingOpen = completer;
    _resultChannel.setMethodCallHandler(_handleResult);

    final future = () async {
      try {
        await _channel.invokeMethod<void>('openVault');
      } catch (e) {
        _pendingOpen = null;
        _pickInFlight = null;
        rethrow;
      }
      final uri = await completer.future;
      _pickInFlight = null;
      if (uri == null) return null; // cancelled
      return IosVaultBackend(uri);
    }();

    _pickInFlight = future;
    return future;
  }

  /// Native -> Dart notification of the picker's outcome.
  static Future<void> _handleResult(MethodCall call) async {
    if (call.method != 'openVaultResult') return;
    final completer = _pendingOpen;
    if (completer == null) return; // stale or duplicate delivery
    _pendingOpen = null;
    final args = call.arguments;
    final uri = args is Map ? args['uri'] : null;
    completer.complete(uri is String ? uri : null);
  }

  /// Whether the bookmark is still valid and accessible.
  static Future<bool> hasAccess(String uri) async {
    try {
      final bookmark = uri.startsWith('ios-vault://')
          ? uri.substring('ios-vault://'.length)
          : uri;
      return await _channel.invokeMethod<bool>('hasAccess', {'bookmark': bookmark}) ??
          false;
    } catch (_) {
      return false;
    }
  }
}

/// Encodes a vault reference so it survives app restarts.
///
/// Local vaults are plain paths; Android vaults are content URIs (already
/// unique); iOS vaults are `ios-vault://` bookmark URIs.
class VaultRef {
  const VaultRef._(this.raw);

  /// The stored value: a filesystem path, a `content://` URI, or an `ios-vault://` bookmark.
  final String raw;

  static bool isSaf(String raw) => raw.startsWith('content://');
  static bool isIos(String raw) => raw.startsWith('ios-vault://');

  static String encode(String raw) {
    // content:// and ios-vault:// URIs are self-describing
    if (isSaf(raw) || isIos(raw)) return raw;
    return 'path:$raw';
  }

  static String? tryDecode(String? stored) {
    if (stored == null || stored.isEmpty) return null;
    if (stored.startsWith('content://')) return stored;
    if (stored.startsWith('ios-vault://')) return stored;
    if (stored.startsWith('path:')) return stored.substring(5);
    return stored; // legacy plain-path entries
  }
}

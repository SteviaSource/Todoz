import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/vault_backend.dart';
import '../theme/app_theme.dart';

enum VaultStatus { idle, picked, confirmed }

/// First-run screen: the user picks their Obsidian vault. The app then
/// creates `Todoz/` inside it and uses it as its backend.
///
/// On Android (including GrapheneOS) the folder is picked via the system
/// Storage Access Framework and the grant persists; everywhere else the
/// folder is used directly.
class VaultSelectionScreen extends StatefulWidget {
  const VaultSelectionScreen({super.key, required this.onConfirmed});

  /// Called with the chosen vault reference (path, or `content://` URI on
  /// Android) once setup is done.
  final void Function(String vaultPath) onConfirmed;

  @override
  State<VaultSelectionScreen> createState() => _VaultSelectionScreenState();
}

class _VaultSelectionScreenState extends State<VaultSelectionScreen> {
  VaultStatus _status = VaultStatus.idle;
  String? _pickedPath;
  bool _looksLikeObsidian = false;
  String? _error;
  bool _working = false;

  Future<void> _pickVault() async {
    setState(() {
      _working = true;
      _error = null;
      _status = VaultStatus.idle;
    });

    try {
      if (Platform.isAndroid) {
        await _pickViaSaf();
      } else {
        await _pickLocal();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _working = false;
      });
    }
  }

  /// Android: ACTION_OPEN_DOCUMENT_TREE via our plugin (works on GrapheneOS,
  /// which has no "All files access" screen at all).
  Future<void> _pickViaSaf() async {
    final backend = await SafVaultBackend.pick();
    if (backend == null) {
      if (mounted) setState(() => _working = false);
      return; // cancelled
    }

    final looksLikeObsidian = await backend.looksLikeObsidian();
    if (!looksLikeObsidian) {
      final ok = await _confirmNotObsidian(backend.description);
      if (ok != true) {
        if (mounted) setState(() => _working = false);
        return;
      }
    }

    // Create the app's folder inside the vault — this is the backend.
    await backend.ensureTodosDir();

    if (!mounted) return;
    setState(() {
      _pickedPath = backend.description;
      _looksLikeObsidian = looksLikeObsidian;
      _status = VaultStatus.confirmed;
      _working = false;
    });
  }

  /// Desktop: native folder picker + direct filesystem access.
  Future<void> _pickLocal() async {
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Choose your Obsidian vault',
      initialDirectory: Directory.current.path,
    );
    if (path == null) {
      if (mounted) setState(() => _working = false);
      return; // cancelled
    }

    final looksLikeObsidian =
        File('$path/.obsidian').existsSync() ||
            File('$path/.obsidian/app.json').existsSync();

    if (!looksLikeObsidian) {
      final ok = await _confirmNotObsidian(path);
      if (ok != true) {
        if (mounted) setState(() => _working = false);
        return;
      }
    }

    // Create the app's folder inside the vault — this is the backend.
    await Directory('$path/Todoz').create(recursive: true);
    await Directory('$path/Todoz/todos').create(recursive: true);

    if (!mounted) return;
    setState(() {
      _pickedPath = path;
      _looksLikeObsidian = looksLikeObsidian;
      _status = VaultStatus.confirmed;
      _working = false;
    });
  }

  Future<bool?> _confirmNotObsidian(String path) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: const Text('Not an Obsidian vault?'),
        content: Text(
          'No .obsidian folder was found in:\n$path\n\n'
          'You can still use any folder as your todo storage. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  const _Brand(),
                  const SizedBox(height: 32),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Your todos are plain Markdown',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: AppColors.text),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Pick the Obsidian vault they should live in. Listodo '
                          'stores every task as a .md note in a Todoz folder, '
                          'so your tasks stay editable in Obsidian and travel '
                          'with the vault to any device.',
                          style: TextStyle(
                            color: AppColors.textSoft,
                            height: 1.5,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _StatusPanel(
                          status: _status,
                          path: _pickedPath,
                          looksLikeObsidian: _looksLikeObsidian,
                          error: _error,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _working ? null : _pickVault,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26),
                            ),
                          ),
                          icon: _working
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.folder_open),
                          label: Text(
                            _status == VaultStatus.idle
                                ? 'Choose vault folder'
                                : 'Choose a different folder',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _status == VaultStatus.confirmed &&
                            _pickedPath != null
                        ? () => widget.onConfirmed(_pickedPath!)
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: const Color(0xFF101010),
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                    child: const Text(
                      'Open Listodo',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.background, width: 6),
          ),
          child: const Icon(Icons.checklist_rtl, size: 36, color: Colors.white),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Listodo',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'to-do',
                style: TextStyle(
                  color: Color(0xFF101010),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.status,
    required this.path,
    required this.looksLikeObsidian,
    required this.error,
  });

  final VaultStatus status;
  final String? path;
  final bool looksLikeObsidian;
  final String? error;

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Text(
        error!,
        style: const TextStyle(color: Colors.redAccent, fontSize: 13),
      );
    }
    if (status == VaultStatus.idle) return const SizedBox.shrink();
    return Row(
      children: [
        Icon(
          looksLikeObsidian ? Icons.verified : Icons.warning_amber_rounded,
          color: looksLikeObsidian
              ? Colors.greenAccent
              : AppColors.accent,
          size: 18,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            looksLikeObsidian
                ? 'Obsidian vault detected'
                : 'Folder selected (no .obsidian found)',
            style: const TextStyle(fontSize: 13, color: AppColors.textSoft),
          ),
        ),
      ],
    );
  }
}

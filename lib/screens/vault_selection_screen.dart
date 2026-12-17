import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/app_feedback.dart';
import '../services/vault_backend.dart';
import '../widgets/stv.dart';
import 'splash_screen.dart';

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
  /// Android) once setup is done. Returns a future that completes when the
  /// repo is connected and ready.
  final Future<void> Function(String vaultPath) onConfirmed;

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
    AppFeedback.medium();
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
    AppFeedback.medium();
    setState(() {
      _pickedPath = path;
      _looksLikeObsidian = looksLikeObsidian;
      _status = VaultStatus.confirmed;
      _working = false;
    });
  }

  /// Play a dramatic full-screen animation while the vault connects in the
  /// background. The animation pops only after the repo is ready, so the home
  /// screen appears immediately with no black screen.
  Future<void> _showEntranceAnimation(BuildContext context) async {
    AppFeedback.heartbeat();
    if (!mounted) return;

    // Start the vault connection immediately — it runs in the background while
    // the animation plays. The animation waits for the connection to complete
    // (with a minimum 4-second duration) before popping.
    final connectFuture = widget.onConfirmed(_pickedPath!);

    await Navigator.of(context).push<void>(
      // Cross-fade into the splash (no slide: it's the same ink screen).
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 200),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, _, _) => _EntranceAnimation(
          onBeat: () => AppFeedback.heartbeat(),
          connectFuture: connectFuture,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: CurvedAnimation(parent: animation, curve: Motion.easeOut), child: child),
      ),
    );
  }

  Future<bool?> _confirmNotObsidian(String path) {
    return showStvDialog<bool>(
      context,
      title: 'Not an Obsidian vault?',
      body: 'No .obsidian folder was found in\n$path\n\n'
          'You can still use any folder as your todo storage.',
      actions: const [
        StvAction('Cancel', false),
        StvAction('Continue', true, kind: StvActionKind.primary),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final picked = _status == VaultStatus.confirmed && _pickedPath != null;
    return Scaffold(
      backgroundColor: Stv.ink,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Stv.x),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 48),
                      Row(
                        children: [
                          const TodozMark(size: 48),
                          const SizedBox(width: 16),
                          Text('TODOZ', style: Stv.monoStyle(13, color: Stv.grey500, weight: FontWeight.w700, ls: 12)),
                        ],
                      ),
                      const SizedBox(height: 46),
                      Text('( 01 )', style: Stv.monoStyle(28, color: Stv.grey500)),
                      const SizedBox(height: 10),
                      Text(
                        'CONNECT\nYOUR\nVAULT',
                        style: Stv.monoStyle(44, color: Stv.paper, weight: FontWeight.w700, height: 50 / 44),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Todoz stores every task as a Markdown note. No server, no sync account. '
                        'Pick any folder (an Obsidian vault or a regular folder) and your tasks '
                        'travel with it to any device.',
                        style: Stv.sansStyle(15, color: Stv.grey300, height: 23 / 15),
                      ),
                      const SizedBox(height: 24),
                      const Seam(),
                      const SizedBox(height: 24),
                      if (_error != null) ...[
                        Text(_error!, style: Stv.monoStyle(12, color: Stv.signal)),
                        const SizedBox(height: 16),
                      ],
                      if (picked)
                        _PickedPanel(path: _pickedPath!, looksLikeObsidian: _looksLikeObsidian)
                      else
                        Text(
                          '1  Choose vault folder\n2  Grant folder access\n3  Open Todoz',
                          style: Stv.monoStyle(14, color: Stv.grey300, height: 26 / 14),
                        ),
                      const Spacer(),
                      const SizedBox(height: 24),
                      if (picked) ...[
                        StvButton(
                          'Choose a different folder',
                          kind: StvButtonKind.ghost,
                          glyph: StvGlyph.folder,
                          expand: true,
                          busy: _working,
                          onPressed: _pickVault,
                        ),
                        const SizedBox(height: 16),
                        StvButton(
                          'Open Todoz',
                          key: const Key('vault-open'),
                          height: 56,
                          expand: true,
                          onPressed: () => _showEntranceAnimation(context),
                        ),
                      ] else
                        StvButton(
                          'Choose vault folder',
                          glyph: StvGlyph.folder,
                          height: 56,
                          expand: true,
                          busy: _working,
                          onPressed: _pickVault,
                        ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The picked folder (design frame 03): check + "Obsidian vault detected",
/// the path and what gets created.
class _PickedPanel extends StatelessWidget {
  const _PickedPanel({required this.path, required this.looksLikeObsidian});

  final String path;
  final bool looksLikeObsidian;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Stv.raised,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StvIcon(looksLikeObsidian ? StvGlyph.check : StvGlyph.warn, size: 18, strokeWidth: 2),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Caps(looksLikeObsidian ? 'Obsidian vault detected' : 'Folder selected', size: 12),
                const SizedBox(height: 8),
                Text(path, style: Stv.monoStyle(13, color: Stv.grey300)),
                const SizedBox(height: 6),
                Text('CREATES Todoz/todos/', style: Stv.monoStyle(11, color: Stv.grey500, ls: 4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// First-setup entrance: the splash with the heartbeat (≈ 4 s minimum,
/// waits for [connectFuture] so the showcase notes are written meanwhile).
class _EntranceAnimation extends StatefulWidget {
  const _EntranceAnimation({required this.onBeat, required this.connectFuture});

  final VoidCallback onBeat;
  final Future<void> connectFuture;

  @override
  State<_EntranceAnimation> createState() => _EntranceAnimationState();
}

class _EntranceAnimationState extends State<_EntranceAnimation> with TickerProviderStateMixin {
  static const _minDuration = Duration(seconds: 4);
  late final AnimationController _beatController;
  late final AnimationController _progress;
  Timer? _heartbeatTimer;
  bool _isDisposed = false;
  final _start = DateTime.now();

  @override
  void initState() {
    super.initState();
    _beatController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
    // The bar fills to 90 % over the minimum time, the rest when connected.
    _progress = AnimationController(vsync: this, duration: _minDuration, upperBound: 1);
    unawaited(_progress.animateTo(0.9, curve: Curves.easeOut));

    widget.onBeat();
    _heartbeatTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) {
      if (mounted && !_isDisposed) widget.onBeat();
    });

    widget.connectFuture.whenComplete(() {
      if (!mounted || _isDisposed) return;
      final elapsed = DateTime.now().difference(_start);
      final wait = elapsed < _minDuration ? _minDuration - elapsed : Duration.zero;
      Future.delayed(wait, () {
        if (!mounted || _isDisposed) return;
        _progress
            .animateTo(1, duration: const Duration(milliseconds: 200), curve: Motion.easeOut)
            .whenComplete(_finish);
      });
    });

    _beatController.repeat();
  }

  void _finish() {
    if (!mounted || _isDisposed) return;
    _safeDispose();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  /// Prevents double-dispose when [_finish] already tore the controllers down.
  void _safeDispose() {
    if (!_isDisposed) {
      _isDisposed = true;
      _heartbeatTimer?.cancel();
      _beatController.dispose();
      _progress.dispose();
    }
  }

  @override
  void dispose() {
    _safeDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isDisposed) return const SplashScreen(caption: 'Loading tasks');
    return SplashScreen(beat: _beatController, progress: _progress, caption: 'Loading tasks');
  }
}

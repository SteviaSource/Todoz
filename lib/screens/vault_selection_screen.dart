import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/app_feedback.dart';
import '../services/vault_backend.dart';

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
      } else if (Platform.isIOS) {
        await _pickViaIos();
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

  /// iOS: UIDocumentPickerViewController with security-scoped URLs.
  Future<void> _pickViaIos() async {
    final backend = await IosVaultBackend.pick();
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

    // Create the app's folder inside the vault.
    await backend.ensureTodosDir();

    if (!mounted) return;
    AppFeedback.medium();
    setState(() {
      _pickedPath = backend.uriString;
      _looksLikeObsidian = looksLikeObsidian;
      _status = VaultStatus.confirmed;
      _working = false;
    });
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
      _pickedPath = backend.uriString;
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
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _EntranceAnimation(
          onBeat: () => AppFeedback.heartbeat(),
          connectFuture: connectFuture,
        ),
      ),
    );
  }

  Future<bool?> _confirmNotObsidian(String path) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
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
    final scheme = Theme.of(context).colorScheme;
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
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Connect your Obsidian vault',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: scheme.onSurface),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'TODOZ stores every task as a Markdown note — no '
                          'server, no sync account. Pick any folder (Obsidian '
                          'vault or just a regular folder) to get started, and '
                          'your tasks will travel with it to any device.',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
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
                            backgroundColor: scheme.primary,
                            foregroundColor: scheme.onPrimary,
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26),
                            ),
                          ),
                          icon: _working
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: scheme.onPrimary,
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
                        ? () => _showEntranceAnimation(context)
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.secondary,
                      foregroundColor: scheme.onSecondary,
                      minimumSize: const Size(120, 52),
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                    child: const Icon(Icons.arrow_forward_rounded, size: 28),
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
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3), width: 1),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF9B60F7).withValues(alpha: 0.4),
                blurRadius: 16,
                spreadRadius: 4,
              ),
            ],
          ),
          child: Icon(Icons.check_rounded, size: 40, color: Colors.white),
        ),
        const SizedBox(height: 16),
        Text(
          'TODOZ',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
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
    final scheme = Theme.of(context).colorScheme;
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
              : scheme.secondary,
          size: 18,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            looksLikeObsidian
                ? 'Obsidian vault detected'
                : 'Folder selected (no .obsidian found)',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// Full-screen entrance animation: checkmark beats like a heartbeat.
/// Waits for [connectFuture] (vault connection + showcase notes) to complete,
/// then pops — revealing the home screen immediately with no black screen.
class _EntranceAnimation extends StatefulWidget {
  const _EntranceAnimation({
    required this.onBeat,
    required this.connectFuture,
  });

  /// Called on each heartbeat cycle for haptic feedback.
  final VoidCallback onBeat;

  /// The vault connection future started before the animation.
  final Future<void> connectFuture;

  @override
  State<_EntranceAnimation> createState() => _EntranceAnimationState();
}

class _EntranceAnimationState extends State<_EntranceAnimation>
    with TickerProviderStateMixin {
  late final AnimationController _beatController;
  Timer? _heartbeatTimer;
  bool _isDisposed = false;

  @override
  void initState() {
    super.initState();

    _beatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    // Heartbeat vibration synced to the beat controller
    widget.onBeat();
    _heartbeatTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) {
      if (mounted && !_isDisposed) widget.onBeat();
    });

    // Wait for the vault connection to complete, then pop.
    // If the connection finishes before the animation's minimum duration
    // (4 seconds), we still wait so the animation plays fully.
    // If it takes longer, we wait for it — no black screen.
    widget.connectFuture.whenComplete(() {
      if (!mounted || _isDisposed) return;
      // Ensure at least 4 seconds of animation have played
      const minDuration = Duration(seconds: 4);
      final elapsed = DateTime.now().difference(_startTime);
      if (elapsed < minDuration) {
        Future.delayed(minDuration - elapsed, () {
          _finish();
        });
      } else {
        _finish();
      }
    });

    _beatController.repeat();
  }

  /// Tracks when the animation started to enforce minimum duration.
  DateTime get _startTime => _startTimeValue ??= DateTime.now();
  DateTime? _startTimeValue;

  void _finish() {
    if (!mounted || _isDisposed) return;
    _safeDispose();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _safeDispose() {
    if (!_isDisposed) {
      _isDisposed = true;
      _heartbeatTimer?.cancel();
      _beatController.dispose();
    }
  }

  @override
  void dispose() {
    _safeDispose();
    super.dispose();
  }

  /// Compute heartbeat scale: strong beat, small beat, rest
  /// Matches AppFeedback.heartbeat() timing: heavy impact, 180ms later medium impact
  double _getBeatScale(double t) {
    // t is 0.0-1.0 over 1200ms
    // Strong beat (lub): 0-8% → scale up to 1.35 (matches heavy impact)
    // Small beat (dub): 15-23% → scale up to 1.20 (matches medium impact at ~180ms)
    // Rest: 23-100% → back to 1.0
    if (t < 0.08) {
      return 1.0 + 0.35 * (t / 0.08);
    } else if (t < 0.15) {
      return 1.35 - 0.35 * ((t - 0.08) / 0.07);
    } else if (t < 0.20) {
      return 1.0 + 0.20 * ((t - 0.15) / 0.05);
    } else if (t < 0.25) {
      return 1.20 - 0.20 * ((t - 0.20) / 0.05);
    } else {
      return 1.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        color: scheme.surface,
        child: Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Heartbeat ripple rings
              AnimatedBuilder(
                animation: _beatController,
                builder: (context, child) {
                  final beatPhase = _beatController.value;
                  final scale = _getBeatScale(beatPhase);
                  final rippleSize = 180 + (scale - 1.0) * 200;
                  return Container(
                    width: rippleSize,
                    height: rippleSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF9B60F7).withValues(
                          alpha: 0.4 * (1.0 - beatPhase * 0.5),
                        ),
                        width: 2,
                      ),
                    ),
                  );
                },
              ),
              // Second ripple ring with delay
              AnimatedBuilder(
                animation: _beatController,
                builder: (context, child) {
                  final beatPhase = _beatController.value;
                  final scale = _getBeatScale(math.max(0.0, beatPhase - 0.05));
                  final rippleSize = 220 + (scale - 1.0) * 250;
                  return Container(
                    width: rippleSize,
                    height: rippleSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const RadialGradient(
                        colors: [
                          Color(0x269B60F7),
                          Color(0x009B60F7),
                        ],
                      ),
                    ),
                  );
                },
              ),
              // Checkmark icon with heartbeat scale
              AnimatedBuilder(
                animation: _beatController,
                builder: (context, child) {
                  final beatPhase = _beatController.value;
                  final scale = _getBeatScale(beatPhase);
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.3),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF9B60F7).withValues(alpha: 0.6),
                            blurRadius: 30 + (scale - 1.0) * 40,
                            spreadRadius: 8 + (scale - 1.0) * 16,
                          ),
                        ],
                      ),
                      child: Icon(Icons.check_rounded, size: 64, color: Colors.white),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

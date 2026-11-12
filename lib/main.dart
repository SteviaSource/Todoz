import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'screens/vault_selection_screen.dart';
import 'services/color_preferences.dart';
import 'services/notification_service.dart';
import 'services/showcase_notes.dart';
import 'services/vault_backend.dart';
import 'services/vault_repository.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize notifications with tap handler for foreground/background taps.
  unawaited(NotificationService.initialize(onTap: (response) {
    dev.log('Notification tapped: id=${response.id}', name: 'NotificationTap');
  }));
  
  // Check if the app was launched from a notification tap (cold start).
  final launchResponse = await NotificationService.getLaunchNotificationResponse();
  if (launchResponse != null) {
    dev.log('App launched from notification: id=${launchResponse.id}', name: 'NotificationTap');
  }
  
  runApp(const TodozApp());
}

class TodozApp extends StatelessWidget {
  const TodozApp({super.key});

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        // App is dark-mode only; we only need the dark dynamic scheme.
        return _TodozAppWithColor(darkSeedColor: darkDynamic?.primary);
      },
    );
  }
}

/// Resolves the effective seed color (user override > dynamic color > default)
/// and builds the MaterialApp.
class _TodozAppWithColor extends StatefulWidget {
  const _TodozAppWithColor({this.darkSeedColor});

  /// The device's dynamic color primary (Material You), or null if unavailable.
  final Color? darkSeedColor;

  @override
  State<_TodozAppWithColor> createState() => _TodozAppWithColorState();
}

class _TodozAppWithColorState extends State<_TodozAppWithColor> {
  Color? _seedColor;

  @override
  void initState() {
    super.initState();
    _loadSeed();
  }

  Future<void> _loadSeed() async {
    final userSeed = await ColorPreferences.getSeedColor();
    if (!mounted) return;
    setState(() {
      // User override takes precedence; fall back to dynamic color.
      _seedColor = userSeed ?? widget.darkSeedColor;
    });
  }

  /// Called from settings when the user picks a new color.
  void refresh() => _loadSeed();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TODOZ',
      debugShowCheckedModeBanner: false,
      theme: appTheme(seedColor: _seedColor),
      darkTheme: appTheme(seedColor: _seedColor),
      themeMode: ThemeMode.dark,
      home: VaultGate(onColorChanged: refresh),
    );
  }
}

/// Decides which screen to show: vault already configured → home,
/// otherwise → the vault picker.
///
/// Invariant: whenever [_vaultPath] is non-null, [_repo] is connected and
/// ready (todos loaded, change watching/polling started).
class VaultGate extends StatefulWidget {
  const VaultGate({super.key, this.onColorChanged});

  final VoidCallback? onColorChanged;

  @override
  State<VaultGate> createState() => _VaultGateState();
}

class _VaultGateState extends State<VaultGate> {
  String? _vaultPath;
  VaultRepository? _repo;
  bool _booting = true;

  static const _prefsKey = 'vault_path';
  static const _showcaseCreatedKey = 'showcase_notes_created';

  @override
  void initState() {
    super.initState();
    _boot();
  }

  /// Restore the previously selected vault.
  ///
  /// Local vaults: the folder must still exist. SAF vaults: the persistable
  /// grant must still be in effect (GrapheneOS/Android may revoke it).
  ///
  /// Optimized for fast boot: shows the home screen as soon as the vault
  /// is reachable, then loads todos in the background. The home screen
  /// displays a brief loading shimmer while the first reload completes.
  Future<void> _boot() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = VaultRef.tryDecode(prefs.getString(_prefsKey));
    if (stored != null) {
      bool reachable;
      if (VaultRef.isSaf(stored)) {
        reachable = await SafVaultBackend.hasAccess(stored);
        if (!reachable) {
          // Permission was revoked — fall through to the picker.
          await prefs.remove(_prefsKey);
        }
      } else if (VaultRef.isIos(stored)) {
        reachable = await IosVaultBackend.hasAccess(stored);
        if (!reachable) {
          // Bookmark was revoked — fall through to the picker.
          await prefs.remove(_prefsKey);
        }
      } else {
        reachable = Directory(stored).existsSync();
      }
      if (reachable) {
        // Set vault path immediately so the home screen appears.
        // The repo connects asynchronously in the background.
        setState(() {
          _vaultPath = stored;
          _booting = false;
        });
        // Connect repo and load todos in the background
        final repo = await VaultRepository.connect(stored);
        if (!mounted) {
          repo.dispose();
          return;
        }
        // Re-schedule reminders for all active todos — Android discards
        // pending notifications when the app process is killed.
        unawaited(NotificationService.rescheduleAll(repo.todos));
        setState(() => _repo = repo);
        return;
      }
    }
    if (!mounted) return;
    setState(() => _booting = false);
  }

  Future<void> _connectTo(String vaultPath) async {
    // Set _vaultPath immediately so VaultGate.build() renders HomeScreen
    // (or a loading indicator) instead of the vault selection screen.
    // The repo connection completes asynchronously.
    setState(() {
      _repo?.dispose();
      _repo = null;
      _vaultPath = vaultPath;
    });

    final repo = await VaultRepository.connect(vaultPath);
    if (!mounted) {
      repo.dispose();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, VaultRef.encode(vaultPath));

    // Create showcase notes on first setup only
    if (prefs.getBool(_showcaseCreatedKey) != true) {
      try {
        final notes = ShowcaseNotes.generate();
        for (final note in notes) {
          await repo.save(note);
          // Attach the showcase image to the Files & Links task
          if (note.title.contains('Files & Links')) {
            await repo.backend.writeAttachment(
              id: note.id,
              fileName: ShowcaseNotes.showcaseImageName,
              bytes: ShowcaseNotes.showcaseImageBytes,
            );
          }
        }
        await prefs.setBool(_showcaseCreatedKey, true);
        // Reload so showcase notes appear immediately in the home screen
        await repo.reload();
      } catch (e) {
        // If showcase notes fail, the app still works fine
      }
    }

    // Re-schedule reminders for all active todos.
    unawaited(NotificationService.rescheduleAll(repo.todos));
    setState(() {
      _repo = repo;
    });
  }

  Future<void> _switchVault() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    _repo?.dispose();
    if (!mounted) return;
    setState(() {
      _repo = null;
      _vaultPath = null;
    });
  }

  @override
  void dispose() {
    _repo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_booting) {
      // Still checking vault reachability — show nothing (transparent).
      return const Scaffold();
    }

    if (_vaultPath == null) {
      return VaultSelectionScreen(onConfirmed: _connectTo);
    }

    // Vault path set but repo not yet connected — show home screen with
    // loading state. This happens during normal boot (fast path) and during
    // first setup (entrance animation covers the screen).
    if (_repo == null) {
      return HomeScreen(
        repo: null,
        vaultPath: _vaultPath!,
        onSwitchVault: _switchVault,
        onColorChanged: widget.onColorChanged,
      );
    }

    return HomeScreen(
      repo: _repo!,
      vaultPath: _vaultPath!,
      onSwitchVault: _switchVault,
      onColorChanged: widget.onColorChanged,
    );
  }
}


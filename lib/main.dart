import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'screens/vault_selection_screen.dart';
import 'services/notification_service.dart';
import 'services/vault_backend.dart';
import 'services/vault_repository.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(NotificationService.initialize());
  runApp(const ListodoApp());
}

class ListodoApp extends StatelessWidget {
  const ListodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Listodo',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      darkTheme: appTheme(),
      themeMode: ThemeMode.dark,
      home: const VaultGate(),
    );
  }
}

/// Decides which screen to show: vault already configured → home,
/// otherwise → the vault picker.
///
/// Invariant: whenever [_vaultPath] is non-null, [_repo] is connected and
/// ready (todos loaded, change watching/polling started).
class VaultGate extends StatefulWidget {
  const VaultGate({super.key});

  @override
  State<VaultGate> createState() => _VaultGateState();
}

class _VaultGateState extends State<VaultGate> {
  String? _vaultPath;
  VaultRepository? _repo;
  bool _booting = true;

  static const _prefsKey = 'vault_path';

  @override
  void initState() {
    super.initState();
    _boot();
  }

  /// Restore the previously selected vault.
  ///
  /// Local vaults: the folder must still exist. SAF vaults: the persistable
  /// grant must still be in effect (GrapheneOS/Android may revoke it).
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
      } else {
        reachable = Directory(stored).existsSync();
      }
      if (reachable) {
        final repo = await VaultRepository.connect(stored);
        if (!mounted) {
          repo.dispose();
          return;
        }
        setState(() {
          _repo = repo;
          _vaultPath = stored;
          _booting = false;
        });
        return;
      }
    }
    if (!mounted) return;
    setState(() => _booting = false);
  }

  Future<void> _connectTo(String vaultPath) async {
    final repo = await VaultRepository.connect(vaultPath);
    if (!mounted) {
      repo.dispose();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, VaultRef.encode(vaultPath));
    setState(() {
      _repo?.dispose();
      _repo = repo;
      _vaultPath = vaultPath;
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
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_vaultPath == null || _repo == null) {
      return VaultSelectionScreen(onConfirmed: _connectTo);
    }

    return HomeScreen(
      repo: _repo!,
      vaultPath: _vaultPath!,
      onSwitchVault: _switchVault,
    );
  }
}

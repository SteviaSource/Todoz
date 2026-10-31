import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'screens/vault_selection_screen.dart';
import 'services/vault_repository.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
/// ready (todos loaded, directory watching).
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

  /// Restore the previously selected vault (if it still exists on disk).
  Future<void> _boot() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_prefsKey);
    if (stored != null &&
        Directory(stored).existsSync() &&
        Directory('$stored/Todoz').existsSync()) {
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
    } else {
      if (!mounted) return;
      setState(() => _booting = false);
    }
  }

  Future<void> _connectTo(String vaultPath) async {
    final repo = await VaultRepository.connect(vaultPath);
    if (!mounted) {
      repo.dispose();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, vaultPath);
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

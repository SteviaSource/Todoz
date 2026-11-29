import 'package:flutter/material.dart';

import '../services/vault_repository.dart';
import 'home_screen.dart';
import 'shopping_screen.dart';

/// Top-level navigation: a Material 3 [NavigationBar] (Tasks · Shopping)
/// over an [IndexedStack], so each tab keeps its state (scroll position,
/// selected space/list) while the other one is shown.
///
/// The bar is handed to each tab's own Scaffold as `bottomNavigationBar`,
/// so FABs and SnackBars stay above it.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.repo,
    required this.vaultPath,
    required this.onSwitchVault,
    this.onColorChanged,
  });

  /// Null while the vault is still connecting.
  final VaultRepository? repo;
  final String vaultPath;
  final VoidCallback onSwitchVault;
  final VoidCallback? onColorChanged;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final nav = NavigationBar(
      height: 80,
      selectedIndex: _index,
      onDestinationSelected: (i) => setState(() => _index = i),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.checklist),
          label: 'Tasks',
        ),
        NavigationDestination(
          icon: Icon(Icons.shopping_basket_outlined),
          selectedIcon: Icon(Icons.shopping_basket),
          label: 'Shopping',
        ),
      ],
    );
    return IndexedStack(
      index: _index,
      children: [
        HomeScreen(
          repo: widget.repo,
          vaultPath: widget.vaultPath,
          onSwitchVault: widget.onSwitchVault,
          onColorChanged: widget.onColorChanged,
          bottomNavigationBar: nav,
        ),
        ShoppingScreen(
          repo: widget.repo?.shopping,
          bottomNavigationBar: nav,
        ),
      ],
    );
  }
}

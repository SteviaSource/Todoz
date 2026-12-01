import 'package:flutter/material.dart';

import '../services/app_feedback.dart';
import '../services/vault_repository.dart';
import 'home_screen.dart';
import 'shopping_screen.dart';

/// Top-level navigation: a Material 3 [NavigationBar] (Tasks · Shopping)
/// over an [IndexedStack], so each tab keeps its state (scroll position,
/// selected space/list) while the other one is shown.
///
/// The bar is handed to each tab's own Scaffold as `bottomNavigationBar`,
/// so FABs and SnackBars stay above it.
///
/// Swiping is continuous with the space tabs: a left swipe on the last
/// Tasks tab opens Shopping, a right swipe on the first shopping list
/// comes back. The bar follows [_index] either way.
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

  void _go(int i) {
    if (i == _index) return;
    setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    final nav = NavigationBar(
      height: 80,
      selectedIndex: _index,
      onDestinationSelected: _go,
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
          onSwipePastEnd: () {
            AppFeedback.selection();
            _go(1);
          },
        ),
        ShoppingScreen(
          repo: widget.repo?.shopping,
          bottomNavigationBar: nav,
          onSwipeBack: () {
            AppFeedback.selection();
            _go(0);
          },
        ),
      ],
    );
  }
}

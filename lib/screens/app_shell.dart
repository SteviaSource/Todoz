import 'package:flutter/material.dart';

import '../services/app_feedback.dart';
import '../services/vault_repository.dart';
import '../widgets/stv.dart';
import 'home_screen.dart';
import 'shopping_screen.dart';

/// Top-level navigation: the SteviaSource [StvTabBar] ("01 TASKS · 02 SHOPPING")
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

class _AppShellState extends State<AppShell> with SingleTickerProviderStateMixin {
  int _index = 0;
  late final AnimationController _enter = AnimationController(vsync: this, duration: Motion.tab, value: 1);

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (i == _index) return;
    setState(() => _index = i);
    if (Motion.reduced(context)) return;
    _enter.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final nav = StvTabBar(index: _index, onSelect: _go);
    // Tab switch: the incoming tab fades in and slides 12 dp from the side
    // it comes from (Shopping is "right" of Tasks), 200 ms ease-out. The
    // outgoing tab leaves at once (exits are faster than entrances).
    // Reduced motion: instant.
    // The bars stay put; each screen wraps its body in [TabEnter].
    return TabEnterScope(animation: _enter, fromRight: _index == 1, child: _stack(nav));
  }

  Widget _stack(Widget nav) {
    return IndexedStack(
      key: const Key('app-shell-stack'),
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

/// Provides the tab-switch entrance to the tab bodies (see [TabEnter]).
class TabEnterScope extends InheritedWidget {
  const TabEnterScope({super.key, required this.animation, required this.fromRight, required super.child});

  final Animation<double> animation;
  final bool fromRight;

  static TabEnterScope? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TabEnterScope>();

  @override
  bool updateShouldNotify(TabEnterScope old) => old.animation != animation || old.fromRight != fromRight;
}

/// Fades a tab body in and slides it 12 dp from the side it comes from.
/// A no-op outside an [AppShell].
class TabEnter extends StatelessWidget {
  const TabEnter({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = TabEnterScope.of(context);
    if (scope == null) return child;
    return AnimatedBuilder(
      animation: scope.animation,
      builder: (context, child) {
        final t = Motion.easeOut.transform(scope.animation.value);
        // Always the same wrappers, so the body's state survives.
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset((1 - t) * (scope.fromRight ? 12 : -12), 0), child: child),
        );
      },
      child: child,
    );
  }
}

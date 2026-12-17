import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dialogs/shopping_add_overlay.dart';
import '../dialogs/shopping_sheets.dart';
import '../models/shopping_catalogue.dart';
import '../models/shopping_list.dart';
import '../services/app_feedback.dart';
import '../services/shopping_repository.dart';
import '../widgets/shopping_illustration.dart';
import '../widgets/shopping_tile.dart';
import '../widgets/stv.dart';
import 'app_shell.dart' show TabEnter;

/// The Shopping tab (design frames 18, 19, 27, 28).
///
/// Buying and re-adding items is silent (no SnackBars): the tile's own
/// pressed state is the feedback. Save errors show as `lastError` text.
///
/// Horizontal swipes move between lists like the Tasks space tabs; a
/// right swipe on the first list calls [onSwipeBack] (back to Tasks).
class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({
    super.key,
    required this.repo,
    this.bottomNavigationBar,
    this.onSwipeBack,
  });

  /// Null while the vault is still connecting.
  final ShoppingRepository? repo;
  final Widget? bottomNavigationBar;

  /// Right swipe on the first list (or with no list yet).
  final VoidCallback? onSwipeBack;

  /// Fling speed (px/s) that counts as a page swipe, same as the Tasks tabs.
  static const swipeVelocity = 300.0;

  static const selectedListPrefsKey = 'shopping_selected_list';

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  String? _selected;
  int _templateIndex = 0;

  @override
  void initState() {
    super.initState();
    _restoreSelection();
  }

  Future<void> _restoreSelection() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(ShoppingScreen.selectedListPrefsKey);
      if (mounted && stored != null && _selected == null) {
        setState(() => _selected = stored);
      }
    } catch (_) {
      // Prefs unavailable: just start with the first list.
    }
  }

  Future<void> _select(String fileName) async {
    setState(() => _selected = fileName);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(ShoppingScreen.selectedListPrefsKey, fileName);
    } catch (_) {}
  }

  ShoppingList? _current(ShoppingRepository repo) {
    final lists = repo.lists;
    if (lists.isEmpty) return null;
    return repo.list(_selected ?? '') ?? lists.first;
  }

  // ------------------------------------------------------------ actions

  void _markBought(ShoppingRepository repo, ShoppingList list, ShoppingItem item) =>
      unawaited(repo.markBought(list.fileName, item.name));

  void _reAdd(ShoppingRepository repo, ShoppingList list, ShoppingItem item) =>
      unawaited(repo.markOpen(list.fileName, item.name));

  /// Page swipe: next/previous list, or back to Tasks from the first one.
  void _onHorizontalDragEnd(DragEndDetails details) {
    final dx = details.velocity.pixelsPerSecond.dx;
    if (dx.abs() <= ShoppingScreen.swipeVelocity) return;
    final repo = widget.repo;
    final lists = repo == null || repo.isLoading ? const <ShoppingList>[] : repo.lists;
    final current = repo == null ? null : _current(repo);
    final i = current == null ? -1 : lists.indexWhere((l) => l.fileName == current.fileName);
    if (dx < 0) {
      // Swipe left → next list.
      if (i >= 0 && i < lists.length - 1) {
        AppFeedback.selection();
        _select(lists[i + 1].fileName);
      }
    } else {
      // Swipe right → previous list, or back to Tasks.
      if (i > 0) {
        AppFeedback.selection();
        _select(lists[i - 1].fileName);
      } else {
        widget.onSwipeBack?.call();
      }
    }
  }

  Future<void> _openSwitcher(ShoppingRepository repo, ShoppingList current) async {
    final result = await showShoppingListSwitcher(
      context,
      repo: repo,
      selected: current.fileName,
    );
    if (!mounted || result == null) return;
    switch (result) {
      case SwitcherSelect(:final fileName):
        await _select(fileName);
      case SwitcherNewList():
        await _newList(repo, current);
      case SwitcherManage():
        await _openSettings(repo, current);
    }
  }

  Future<void> _openSettings(ShoppingRepository repo, ShoppingList list) async {
    final deleted = await showShoppingListSettings(
      context,
      repo: repo,
      fileName: list.fileName,
      vaultDescription: repo.backend.description,
    );
    if (deleted == true && mounted) {
      setState(() => _selected = null);
    }
  }

  Future<void> _newList(ShoppingRepository repo, ShoppingList? current) async {
    final req = await showNewShoppingListDialog(context, current: current);
    if (req == null || !mounted) return;
    final source = req.copyFrom == null ? null : repo.list(req.copyFrom!);
    final created = await repo.createList(
      title: req.title,
      icon: req.icon,
      items: source?.items ?? const [],
      itemNames: req.template?.items ?? const [],
    );
    if (mounted) await _select(created.fileName);
  }

  Future<void> _createFromTemplate(ShoppingRepository repo, ShoppingTemplate t) async {
    AppFeedback.light();
    final created = await repo.createList(title: t.title, icon: t.icon, itemNames: t.items);
    if (mounted) await _select(created.fileName);
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;
    return repo == null
        ? _scaffold(
            header: const StvHeader(title: 'Shopping', mark: false),
            body: const StvLoading(label: 'Loading lists'),
          )
        : ListenableBuilder(
            listenable: repo,
            builder: (context, _) => _build(context, repo),
          );
  }

  /// Wraps a body so horizontal flings switch lists / go back to Tasks.
  /// Opaque so empty areas swipe too; inner horizontal drags win.
  Widget _swipeable(Widget child) => GestureDetector(
        key: const Key('shopping-swipe-area'),
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: _onHorizontalDragEnd,
        child: child,
      );

  Widget _scaffold({required Widget header, required Widget body, Widget? fab}) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              header,
              Expanded(child: TabEnter(child: _swipeable(body))),
            ],
          ),
        ),
        floatingActionButton: fab,
        bottomNavigationBar: widget.bottomNavigationBar,
      );

  Widget _build(BuildContext context, ShoppingRepository repo) {
    if (repo.isLoading) {
      return _scaffold(
        header: const StvHeader(title: 'Shopping', mark: false),
        body: const StvLoading(label: 'Loading lists'),
      );
    }
    final list = _current(repo);
    if (list == null) {
      return _scaffold(
        header: const StvHeader(title: 'Shopping', mark: false),
        body: _firstUse(context, repo),
      );
    }
    return _scaffold(
      header: StvHeader(
        mark: false,
        titleWidget: _ListTitle(list: list, onTap: () => _openSwitcher(repo, list)),
        actions: [
          StvIconButton(
            StvGlyph.sliders,
            tooltip: 'List settings',
            onPressed: () => _openSettings(repo, list),
          ),
        ],
      ),
      body: _listBody(context, repo, list),
      fab: Padding(
        padding: const EdgeInsets.only(right: 8, bottom: 8),
        child: StvFab(
          'Add items',
          onPressed: () => showShoppingAddOverlay(context, repo: repo, fileName: list.fileName),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ list

  Widget _listBody(BuildContext context, ShoppingRepository repo, ShoppingList list) {
    final categories = list.categories;
    const pad = EdgeInsets.symmetric(horizontal: Stv.x);

    Widget grid(List<ShoppingItem> items, {required bool bought}) => SliverPadding(
          padding: pad,
          sliver: SliverGrid.builder(
            gridDelegate: ShoppingTile.gridDelegate,
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i];
              return RepaintBoundary(
                child: ShoppingTile(
                  key: ValueKey('${bought ? 'b' : 'o'}-${item.key}'),
                  name: item.name,
                  emoji: item.displayEmoji,
                  spec: item.spec,
                  hasNote: item.hasNote,
                  state: bought ? ShoppingTileState.bought : ShoppingTileState.open,
                  onTap: bought
                      ? () => _reAdd(repo, list, item)
                      : () => _markBought(repo, list, item),
                  onLongPress: bought
                      ? null
                      : () => showShoppingItemEditor(context, repo: repo, list: list, item: item),
                ),
              );
            },
          ),
        );

    final slivers = <Widget>[
      if (repo.lastError != null)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Stv.x, 12, Stv.x, 0),
            child: Text(repo.lastError!, style: Stv.monoStyle(12, color: Stv.signal), maxLines: 3),
          ),
        ),
    ];

    if (categories.isEmpty && list.bought.isEmpty) {
      slivers.add(SliverFillRemaining(
        hasScrollBody: false,
        child: _emptyList(context, list),
      ));
    } else if (categories.isEmpty) {
      // Empty list with history: a compact "All done" so the bought
      // tiles sit near the top, ready to tap back onto the list.
      slivers.add(SliverToBoxAdapter(child: _AllDoneBanner(list: list)));
    } else {
      slivers.add(SliverPadding(
        padding: const EdgeInsets.fromLTRB(Stv.x, 16, Stv.x, 14),
        sliver: SliverToBoxAdapter(
          child: Text('TAP = BOUGHT · HOLD = EDIT', style: Stv.monoStyle(11, color: Stv.grey500, ls: 6)),
        ),
      ));
      for (final c in categories) {
        final items = list.itemsIn(c);
        slivers
          ..add(SliverPadding(
            padding: pad,
            sliver: SliverToBoxAdapter(
              child: ShoppingCategoryHeader(category: c, count: items.length),
            ),
          ))
          ..add(grid(items, bought: false))
          ..add(const SliverToBoxAdapter(child: SizedBox(height: 22)));
      }
    }

    if (list.bought.isNotEmpty) {
      slivers
        ..add(SliverToBoxAdapter(
          child: _RecentlyBoughtHeader(count: list.bought.length),
        ))
        ..add(grid(list.bought, bought: true));
    }
    // Room for the FAB.
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 104)));

    return RefreshIndicator(
      onRefresh: repo.reload,
      child: CustomScrollView(slivers: slivers),
    );
  }

  /// Empty state for a list that has never been used.
  Widget _emptyList(BuildContext context, ShoppingList list) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ShoppingIllustration(size: 112),
            const SizedBox(height: 28),
            Text(
              'NOTHING ON\nTHE LIST YET',
              textAlign: TextAlign.center,
              style: Stv.monoStyle(26, color: Stv.paper, weight: FontWeight.w700, ls: 4, height: 1.25),
            ),
            const SizedBox(height: 12),
            Text(
              'Tap “Add items” to fill ${list.title}.',
              textAlign: TextAlign.center,
              style: Stv.sansStyle(15, color: Stv.grey300, height: 22 / 15),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ first use

  Widget _firstUse(BuildContext context, ShoppingRepository repo) {
    final templates = ShoppingCatalogue.templates;
    final t = templates[_templateIndex];
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Stv.x, 30, Stv.x, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 54),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('( 01 )', style: Stv.monoStyle(28, color: Stv.grey500)),
                const SizedBox(height: 10),
                Text(
                  'YOUR FIRST\nSHOPPING LIST',
                  style: Stv.monoStyle(34, color: Stv.paper, weight: FontWeight.w700, height: 40 / 34),
                ),
                const SizedBox(height: 14),
                Text(
                  "Tap tiles to fill it, tap again when it's in the cart. Lists are "
                  'Markdown notes in your vault, so Obsidian can open them too.',
                  style: Stv.sansStyle(15, color: Stv.grey300, height: 22 / 15),
                ),
                const SizedBox(height: 26),
                const FieldLabel('Pick a start'),
                const SizedBox(height: 2),
                for (var i = 0; i < templates.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _TemplateCard(
                      template: templates[i],
                      selected: i == _templateIndex,
                      onTap: () {
                        AppFeedback.selection();
                        setState(() => _templateIndex = i);
                      },
                    ),
                  ),
                const Spacer(),
                const SizedBox(height: 24),
                StvButton(
                  'Create ${t.title}',
                  key: const Key('shopping-create-first'),
                  glyph: StvGlyph.plus,
                  height: 56,
                  expand: true,
                  onPressed: () => _createFromTemplate(repo, t),
                ),
                const SizedBox(height: 18),
                Text(
                  'Saved as ${ShoppingList.folder}/${ShoppingList.slugify(t.title)}.md',
                  textAlign: TextAlign.center,
                  style: Stv.monoStyle(12, color: Stv.grey500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Header title: list emoji, caps name, chevron, "N OPEN".
class _ListTitle extends StatelessWidget {
  const _ListTitle({required this.list, required this.onTap});

  final ShoppingList list;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        button: true,
        label: 'Switch list, current ${list.title}',
        excludeSemantics: true,
        child: GestureDetector(
          key: const Key('shopping-list-title'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            AppFeedback.selection();
            onTap();
          },
          child: SizedBox(
            height: 48,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(list.icon, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 12),
                Flexible(child: Caps(list.title, size: 15)),
                const SizedBox(width: 6),
                const StvIcon(StvGlyph.chev, size: 16, color: Stv.paper),
                const SizedBox(width: 8),
                Text('${list.openCount} OPEN', style: Stv.monoStyle(12, color: Stv.grey500, ls: 4)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Seam + "RECENTLY BOUGHT n · TAP TO ADD AGAIN" (always expanded).
class _RecentlyBoughtHeader extends StatelessWidget {
  const _RecentlyBoughtHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('shopping-recently-bought'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Seam(),
        Padding(
          padding: const EdgeInsets.fromLTRB(Stv.x, 16, Stv.x, 14),
          child: Row(
            children: [
              const StvIcon(StvGlyph.undo, size: 16, color: Stv.grey300),
              const SizedBox(width: 10),
              const Caps('Recently bought', size: 12, color: Stv.grey300),
              const SizedBox(width: 8),
              Text('$count', style: Stv.monoStyle(12, color: Stv.grey500)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'TAP TO ADD AGAIN',
                  maxLines: 1,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: Stv.monoStyle(11, color: Stv.grey500, ls: 6),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Compact "All done" block above "Recently bought" when every item on a
/// used list is in the bag.
class _AllDoneBanner extends StatelessWidget {
  const _AllDoneBanner({required this.list});

  final ShoppingList list;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('shopping-all-done'),
      padding: const EdgeInsets.fromLTRB(Stv.x, 22, Stv.x, 20),
      child: Column(
        children: [
          const TodozMark(size: 48),
          const SizedBox(height: 16),
          Text('ALL DONE', style: Stv.monoStyle(28, color: Stv.paper, weight: FontWeight.w700, ls: 8)),
          const SizedBox(height: 8),
          Text(
            'Everything on ${list.title} is in the bag.',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Stv.sansStyle(15, color: Stv.grey300),
          ),
        ],
      ),
    );
  }
}

/// First-use template row: paper when picked (with an ink check square).
class _TemplateCard extends StatelessWidget {
  const _TemplateCard({required this.template, required this.selected, required this.onTap});

  final ShoppingTemplate template;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = template.items.length;
    return Semantics(
      selected: selected,
      button: true,
      label: template.title,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.press,
          curve: Motion.easeOut,
          height: 76,
          color: selected ? Stv.paper : Stv.raised,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Text(template.icon, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      template.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Stv.sansStyle(17, color: selected ? Stv.ink : Stv.paper, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${template.subtitle} · $n items',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Stv.monoStyle(12, color: selected ? Stv.grey700 : Stv.grey500),
                    ),
                  ],
                ),
              ),
              if (selected)
                Container(
                  width: 24,
                  height: 24,
                  color: Stv.ink,
                  alignment: Alignment.center,
                  child: const StvIcon(StvGlyph.check, size: 16, color: Stv.paper, strokeWidth: 2),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

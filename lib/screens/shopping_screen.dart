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

/// The Shopping tab (frames 01, 02, 10, 11).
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
        ? Scaffold(
            appBar: AppBar(title: const Text('Shopping')),
            body: _swipeable(const Center(child: CircularProgressIndicator())),
            bottomNavigationBar: widget.bottomNavigationBar,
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

  Widget _build(BuildContext context, ShoppingRepository repo) {
    if (repo.isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Shopping')),
        body: _swipeable(const Center(child: CircularProgressIndicator())),
        bottomNavigationBar: widget.bottomNavigationBar,
      );
    }
    final list = _current(repo);
    if (list == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Shopping')),
        body: _swipeable(_firstUse(context, repo)),
        bottomNavigationBar: widget.bottomNavigationBar,
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: _ListTitle(list: list, onTap: () => _openSwitcher(repo, list)),
        actions: [
          IconButton(
            tooltip: 'List settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _openSettings(repo, list),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(child: _swipeable(_listBody(context, repo, list))),
      floatingActionButton: FloatingActionButton.extended(
        elevation: 0,
        onPressed: () {
          AppFeedback.light();
          showShoppingAddOverlay(context, repo: repo, fileName: list.fileName);
        },
        icon: const Icon(Icons.add),
        label: const Text('Add items', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      bottomNavigationBar: widget.bottomNavigationBar,
    );
  }

  // ------------------------------------------------------------ 01 / 02 / 10

  Widget _listBody(BuildContext context, ShoppingRepository repo, ShoppingList list) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final categories = list.categories;
    const pad = EdgeInsets.symmetric(horizontal: 16);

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
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(repo.lastError!,
                style: TextStyle(color: scheme.error, fontSize: 12), maxLines: 3),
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
      slivers.add(SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        sliver: SliverToBoxAdapter(child: _AllDoneBanner(list: list)),
      ));
    } else {
      final n = list.openCount;
      slivers.add(SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        sliver: SliverToBoxAdapter(
          child: Row(
            children: [
              Text(
                '$n ${n == 1 ? 'item' : 'items'} · ${categories.length} '
                '${categories.length == 1 ? 'category' : 'categories'}',
                style: text.bodyMedium!.copyWith(color: scheme.outline),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Tap = bought · hold = edit',
                  maxLines: 1,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium!.copyWith(color: scheme.outline),
                ),
              ),
            ],
          ),
        ),
      ));
      for (final c in categories) {
        final items = list.itemsIn(c);
        slivers
          ..add(SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            sliver: SliverToBoxAdapter(
              child: ShoppingCategoryHeader(category: c, count: items.length),
            ),
          ))
          ..add(grid(items, bought: false))
          ..add(const SliverToBoxAdapter(child: SizedBox(height: 14)));
      }
    }

    if (list.bought.isNotEmpty) {
      slivers
        ..add(SliverPadding(
          padding: pad,
          sliver: SliverToBoxAdapter(
            child: _RecentlyBoughtHeader(
              count: list.bought.length,
              divider: categories.isNotEmpty,
            ),
          ),
        ))
        ..add(grid(list.bought, bought: true));
    }
    // Room for the FAB.
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 96)));

    return RefreshIndicator(
      onRefresh: repo.reload,
      child: CustomScrollView(slivers: slivers),
    );
  }

  /// Big empty state for a list that has never been used.
  Widget _emptyList(BuildContext context, ShoppingList list) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ShoppingIllustration(),
            const SizedBox(height: 24),
            const Text(
              'Nothing on the list yet',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap “Add items” to fill ${list.title}.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ 11 first use

  Widget _firstUse(BuildContext context, ShoppingRepository repo) {
    final scheme = Theme.of(context).colorScheme;
    final templates = ShoppingCatalogue.templates;
    final t = templates[_templateIndex];
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        children: [
          const Center(child: ShoppingIllustration()),
          const SizedBox(height: 24),
          const Text(
            'Your first shopping list',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            "Tap tiles to fill it, tap again when it's in the cart. Lists are "
            'Markdown notes in your vault, so Obsidian can open them too.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 24),
          Text(
            'Pick a start',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700, color: scheme.outline),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < templates.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _TemplateCard(
                    template: templates[i],
                    selected: i == _templateIndex,
                    onTap: () {
                      AppFeedback.selection();
                      setState(() => _templateIndex = i);
                    },
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('shopping-create-first'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () => _createFromTemplate(repo, t),
            icon: const Icon(Icons.add),
            label: Text('Create “${t.title}”',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          ),
          const SizedBox(height: 12),
          Text(
            'Saved as ${ShoppingList.folder}/${ShoppingList.slugify(t.title)}.md',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: scheme.outline),
          ),
        ],
      ),
    );
  }
}

class _ListTitle extends StatelessWidget {
  const _ListTitle({required this.list, required this.onTap});

  final ShoppingList list;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Switch list, current ${list.title}',
      child: InkWell(
        key: const Key('shopping-list-title'),
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          AppFeedback.selection();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(list.icon, style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  list.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.expand_more),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentlyBoughtHeader extends StatelessWidget {
  const _RecentlyBoughtHeader({required this.count, this.divider = true});

  final int count;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      key: const Key('shopping-recently-bought'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (divider) Divider(height: 1, color: scheme.outlineVariant),
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 10),
          child: Row(
            children: [
              Icon(Icons.history_rounded, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 10),
              const Text('Recently bought',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(width: 10),
              Text('$count', style: TextStyle(color: scheme.outline, fontSize: 15)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Tap to add again',
                  maxLines: 1,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: scheme.outline, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Compact "All done" header shown above "Recently bought" when every
/// item on a used list is in the bag.
class _AllDoneBanner extends StatelessWidget {
  const _AllDoneBanner({required this.list});

  final ShoppingList list;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('shopping-all-done'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle_rounded, size: 32, color: scheme.onSecondaryContainer),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('All done!',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSecondaryContainer)),
                const SizedBox(height: 2),
                Text(
                  'Everything on ${list.title} is in the bag.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14,
                      color: scheme.onSecondaryContainer.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({required this.template, required this.selected, required this.onTap});

  final ShoppingTemplate template;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          child: Column(
            children: [
              Text(template.icon, style: const TextStyle(fontSize: 30)),
              const SizedBox(height: 6),
              Text(template.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text(template.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

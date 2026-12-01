import 'package:flutter/material.dart';

import '../models/shopping_catalogue.dart';
import '../models/shopping_list.dart';
import '../services/app_feedback.dart';
import '../services/shopping_repository.dart';
import '../widgets/shopping_tile.dart';
import 'shopping_sheets.dart';

Future<void> showShoppingAddOverlay(
  BuildContext context, {
  required ShoppingRepository repo,
  required String fileName,
}) {
  return showShoppingOverlay<void>(
    context,
    child: ShoppingAddOverlay(repo: repo, fileName: fileName),
  );
}

/// One overlay for adding items (frames 03–05):
/// - empty query → "Recently bought" quick suggestions (tap = back on the
///   list), then the catalogue with category jump chips, tiles toggle on/off;
/// - a query → best match (Enter adds it, with the parsed spec), other
///   matches, and "Create" for an own item;
/// - a comma list → quick-add preview with per-item category pickers.
class ShoppingAddOverlay extends StatefulWidget {
  const ShoppingAddOverlay({super.key, required this.repo, required this.fileName});

  final ShoppingRepository repo;
  final String fileName;

  @override
  State<ShoppingAddOverlay> createState() => _ShoppingAddOverlayState();
}

class _ShoppingAddOverlayState extends State<ShoppingAddOverlay> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final Map<String, GlobalKey> _categoryKeys = {};
  String? _jumpedTo;

  /// Quick-add: names the user dismissed with ×, and chosen categories.
  final Set<String> _dismissed = {};
  final Map<String, String> _pickedCategory = {};

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  ShoppingRepository get repo => widget.repo;

  void _onChanged(String _) => setState(() {});

  void _clear() {
    _query.clear();
    _dismissed.clear();
    _pickedCategory.clear();
    setState(() {});
    _focus.requestFocus();
  }

  void _toggle(ShoppingList list, CatalogueItem item, {String spec = ''}) {
    AppFeedback.light();
    repo.toggleItem(
      list.fileName,
      ShoppingItem(name: item.name, spec: spec, category: item.category),
    );
  }

  Future<void> _addOne(String name, String spec, String category) async {
    AppFeedback.light();
    await repo.addItem(
      widget.fileName,
      ShoppingItem(name: name, spec: spec, category: category),
    );
    _clear();
  }

  void _jumpTo(String? category) {
    setState(() => _jumpedTo = category);
    if (category == null) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      return;
    }
    final ctx = _categoryKeys[category]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final list = repo.list(widget.fileName);
        if (list == null) return const SizedBox.shrink();
        final q = _query.text;
        final Widget body;
        if (q.trim().isEmpty) {
          body = _catalogue(context, list);
        } else if (q.contains(',')) {
          body = _quickAdd(context, list);
        } else {
          body = _suggestions(context, list);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle('Add to ${list.title}'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: TextField(
                key: const Key('shopping-add-field'),
                controller: _query,
                focusNode: _focus,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: _onChanged,
                onSubmitted: (_) => _submit(list),
                decoration: InputDecoration(
                  hintText: 'Item, e.g. Milch 2L, Eier',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: q.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close),
                          onPressed: _clear,
                        ),
                ),
              ),
            ),
            Expanded(child: body),
            if (q.trim().isEmpty) _doneBar(context, list),
          ],
        );
      },
    );
  }

  void _submit(ShoppingList list) {
    final q = _query.text;
    if (q.trim().isEmpty) return;
    if (q.contains(',')) {
      _addQuickAdd(list);
      return;
    }
    final s = _suggest(list);
    _addOne(s.name, s.spec, s.category);
    _focus.requestFocus();
  }

  // ------------------------------------------------------------ 03 catalogue

  Widget _catalogue(BuildContext context, ShoppingList list) {
    final scheme = Theme.of(context).colorScheme;
    final own = repo.ownItems;
    final categories = list.sortCategories(<String>{
      for (final c in ShoppingCatalogue.categories)
        if (c.name != ShoppingCatalogue.fallbackCategory ||
            own.any((o) => o.category == c.name))
          c.name,
      for (final o in own)
        if (ShoppingCatalogue.category(o.category) == null) o.category,
    });

    List<CatalogueItem> itemsOf(String c) => [
          ...ShoppingCatalogue.itemsIn(c),
          ...own.where((o) => ShoppingCatalogue.fold(o.category) == ShoppingCatalogue.fold(c)),
        ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              FilterChip(
                label: const Text('All'),
                selected: _jumpedTo == null,
                selectedColor: scheme.secondaryContainer,
                onSelected: (_) => _jumpTo(null),
              ),
              for (final c in categories)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: FilterChip(
                    avatar: Text(ShoppingCatalogue.categoryEmoji(c)),
                    label: Text(ShoppingCatalogue.categoryLabel(c)),
                    selected: _jumpedTo == c,
                    showCheckmark: false,
                    selectedColor: scheme.secondaryContainer,
                    onSelected: (_) => _jumpTo(c),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              if (list.bought.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: SizedBox(
                      key: const Key('shopping-add-recent'),
                      height: 30,
                      child: Row(
                        children: [
                          Icon(Icons.history_rounded, size: 16, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Text('Recently bought',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid.builder(
                    gridDelegate: ShoppingTile.gridDelegate,
                    itemCount: list.bought.length,
                    itemBuilder: (context, i) {
                      final item = list.bought[i];
                      return RepaintBoundary(
                        child: ShoppingTile(
                          key: ValueKey('recent-${item.key}'),
                          name: item.name,
                          emoji: item.displayEmoji,
                          spec: item.spec,
                          state: ShoppingTileState.catalogueOff,
                          onTap: () => repo.markOpen(list.fileName, item.name),
                        ),
                      );
                    },
                  ),
                ),
              ],
              for (final c in categories) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: ShoppingCategoryHeader(
                      key: _categoryKeys.putIfAbsent(c, GlobalKey.new),
                      category: c,
                      trailing: () {
                        final n = itemsOf(c).where((i) => list.contains(i.name)).length;
                        return n == 0
                            ? null
                            : Text('$n on list',
                                style: TextStyle(color: scheme.primary, fontSize: 13));
                      }(),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid.builder(
                    gridDelegate: ShoppingTile.gridDelegate,
                    itemCount: itemsOf(c).length,
                    itemBuilder: (context, i) {
                      final item = itemsOf(c)[i];
                      final on = list.openItem(item.name);
                      return RepaintBoundary(
                        child: ShoppingTile(
                          key: ValueKey('cat-${item.name}'),
                          name: item.name,
                          emoji: on?.displayEmoji ?? item.emoji,
                          spec: on?.spec ?? '',
                          state: on != null
                              ? ShoppingTileState.catalogueOn
                              : ShoppingTileState.catalogueOff,
                          onTap: () => _toggle(list, item),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _doneBar(BuildContext context, ShoppingList list) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${list.openCount} on ${list.title}',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text('Tap a tile to add or remove',
                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(112, 48)),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ 04 suggestions

  _Suggestion _suggest(ShoppingList list) {
    final parsed = ShoppingCatalogue.parseEntry(_query.text);
    // Room for broad queries like "vegan" (tag matches).
    final matches = ShoppingCatalogue.search(parsed.name, extra: repo.ownItems, limit: 40);
    final top = matches.isNotEmpty && matches.first.isStrong ? matches.first : null;
    final key = ShoppingCatalogue.fold(parsed.name);
    if (top != null) {
      return _Suggestion(
        name: top.item.name,
        emoji: top.item.emoji,
        spec: parsed.spec,
        category: top.item.category,
        custom: false,
        others: [for (final m in matches.skip(1).take(30)) m.item],
        typedName: parsed.name,
      );
    }
    return _Suggestion(
      name: parsed.name,
      emoji: ShoppingCatalogue.fallbackEmoji,
      spec: parsed.spec,
      category: _pickedCategory[key] ?? ShoppingCatalogue.fallbackCategory,
      custom: true,
      others: [for (final m in matches.take(30)) m.item],
      typedName: parsed.name,
    );
  }

  Widget _suggestions(BuildContext context, ShoppingList list) {
    final scheme = Theme.of(context).colorScheme;
    final s = _suggest(list);
    final onList = list.openItem(s.name);
    final categories = pickableCategories(list);
    final typedKey = ShoppingCatalogue.fold(s.typedName);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Material(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            key: const Key('shopping-best-match'),
            borderRadius: BorderRadius.circular(16),
            onTap: () => _addOne(s.name, s.spec, s.category),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  EmojiSquare(
                    emoji: s.emoji,
                    size: 44,
                    color: scheme.surfaceContainerHigh.withValues(alpha: 0.35),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: s.name,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                            ),
                            if (s.spec.isNotEmpty)
                              TextSpan(
                                text: '  · ${s.spec}',
                                style: TextStyle(color: scheme.onPrimaryContainer, fontSize: 14),
                              ),
                          ]),
                          style: TextStyle(color: scheme.onPrimaryContainer),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        if (s.custom)
                          Row(
                            children: [
                              Flexible(
                                child: CategoryMenuChip(
                                  category: s.category,
                                  categories: categories,
                                  onSelected: (c) =>
                                      setState(() => _pickedCategory[typedKey] = c),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text('Enter adds it',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: scheme.onPrimaryContainer.withValues(alpha: 0.72))),
                            ],
                          )
                        else
                          Text(
                            onList != null
                                ? 'Already on the list'
                                : '${ShoppingCatalogue.categoryLabel(s.category)} · Enter adds it',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                color: scheme.onPrimaryContainer.withValues(alpha: 0.72)),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.keyboard_return, size: 20, color: scheme.onPrimaryContainer),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (s.others.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 10),
            child: Text('Also matching',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant, fontSize: 14)),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: ShoppingTile.gridDelegate,
            itemCount: s.others.length,
            itemBuilder: (context, i) {
              final item = s.others[i];
              final on = list.openItem(item.name);
              return ShoppingTile(
                key: ValueKey('match-${item.name}'),
                name: item.name,
                emoji: on?.displayEmoji ?? item.emoji,
                spec: on?.spec ?? '',
                state: on != null ? ShoppingTileState.catalogueOn : ShoppingTileState.catalogueOff,
                onTap: () => _toggle(list, item),
              );
            },
          ),
        ],
        if (!s.custom) ...[
          const SizedBox(height: 16),
          MenuAnchor(
            menuChildren: [
              for (final c in categories)
                MenuItemButton(
                  leadingIcon: Text(ShoppingCatalogue.categoryEmoji(c)),
                  onPressed: () => _addOne(s.typedName, s.spec, c),
                  child: Text(ShoppingCatalogue.categoryLabel(c)),
                ),
            ],
            builder: (context, controller, _) => OutlinedButton(
              key: const Key('shopping-create-own'),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                side: BorderSide(color: scheme.outlineVariant),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () => controller.isOpen ? controller.close() : controller.open(),
              child: Row(
                children: [
                  Icon(Icons.add, color: scheme.primary),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Something else? Create “${_query.text.trim()}”',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: scheme.onSurface, fontSize: 15)),
                        Text('Own item · you pick the category',
                            style: TextStyle(color: scheme.outline, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------ 05 quick-add

  List<_QuickEntry> _quickEntries(ShoppingList list) {
    final seen = <String>{};
    final out = <_QuickEntry>[];
    for (final part in _query.text.split(',')) {
      if (part.trim().isEmpty) continue;
      final parsed = ShoppingCatalogue.parseEntry(part);
      final known = repo.lookup(parsed.name);
      final name = known?.name ?? parsed.name;
      final key = ShoppingCatalogue.fold(name);
      if (!seen.add(key) || _dismissed.contains(key)) continue;
      final existing = list.openItem(name);
      out.add(_QuickEntry(
        key: key,
        name: name,
        spec: existing != null && parsed.spec.isEmpty ? existing.spec : parsed.spec,
        emoji: existing?.displayEmoji ?? known?.emoji ?? ShoppingCatalogue.fallbackEmoji,
        category: _pickedCategory[key] ?? known?.category ?? ShoppingCatalogue.fallbackCategory,
        custom: known == null,
        onList: existing != null,
      ));
    }
    return out;
  }

  Future<void> _addQuickAdd(ShoppingList list) async {
    final entries = _quickEntries(list).where((e) => !e.onList).toList();
    if (entries.isEmpty) return;
    AppFeedback.light();
    await repo.addItems(list.fileName, [
      for (final e in entries) ShoppingItem(name: e.name, spec: e.spec, category: e.category),
    ]);
    _clear();
  }

  Widget _quickAdd(BuildContext context, ShoppingList list) {
    final scheme = Theme.of(context).colorScheme;
    final entries = _quickEntries(list);
    final fresh = entries.where((e) => !e.onList).length;
    final dupes = entries.length - fresh;
    final categories = pickableCategories(list);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            '$fresh new${dupes > 0 ? ' · $dupes already on the list' : ''}',
            style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant),
          ),
        ),
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Opacity(
              opacity: e.onList ? 0.55 : 1,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    EmojiSquare(
                      emoji: e.emoji,
                      size: 44,
                      color: e.onList ? scheme.surfaceContainerHigh : scheme.primaryContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(children: [
                              TextSpan(
                                  text: e.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                              if (e.spec.isNotEmpty)
                                TextSpan(text: '  · ${e.spec}', style: const TextStyle(fontSize: 14)),
                            ]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          if (e.onList)
                            Text('Already on list · skipped',
                                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant))
                          else if (e.custom)
                            CategoryMenuChip(
                              category: e.category,
                              categories: categories,
                              onSelected: (c) => setState(() => _pickedCategory[e.key] = c),
                            )
                          else
                            Text(ShoppingCatalogue.categoryLabel(e.category),
                                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Skip',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _dismissed.add(e.key)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('shopping-quick-add'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: fresh == 0 ? null : () => _addQuickAdd(list),
          icon: const Icon(Icons.add),
          label: Text('Add $fresh ${fresh == 1 ? 'item' : 'items'}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

class _Suggestion {
  const _Suggestion({
    required this.name,
    required this.emoji,
    required this.spec,
    required this.category,
    required this.custom,
    required this.others,
    required this.typedName,
  });

  final String name;
  final String emoji;
  final String spec;
  final String category;
  final bool custom;
  final List<CatalogueItem> others;
  final String typedName;
}

class _QuickEntry {
  const _QuickEntry({
    required this.key,
    required this.name,
    required this.spec,
    required this.emoji,
    required this.category,
    required this.custom,
    required this.onList,
  });

  final String key;
  final String name;
  final String spec;
  final String emoji;
  final String category;
  final bool custom;
  final bool onList;
}

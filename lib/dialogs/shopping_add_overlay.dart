import 'package:flutter/material.dart';

import '../models/shopping_catalogue.dart';
import '../models/shopping_list.dart';
import '../services/app_feedback.dart';
import '../services/shopping_repository.dart';
import '../widgets/shopping_tile.dart';
import '../widgets/stv.dart';
import 'shopping_sheets.dart';

Future<void> showShoppingAddOverlay(
  BuildContext context, {
  required ShoppingRepository repo,
  required String fileName,
}) {
  final title = repo.list(fileName)?.title ?? 'list';
  return showShoppingOverlay<void>(
    context,
    title: 'Add to $title',
    child: ShoppingAddOverlay(repo: repo, fileName: fileName),
  );
}

/// One sheet for adding items:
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
      _scroll.animateTo(0, duration: Motion.sheetIn, curve: Motion.easeOut);
      return;
    }
    final ctx = _categoryKeys[category]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: Motion.sheetIn, curve: Motion.easeOut);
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
            Padding(
              padding: const EdgeInsets.fromLTRB(Stv.x, 14, Stv.x, 14),
              child: TextField(
                key: const Key('shopping-add-field'),
                controller: _query,
                focusNode: _focus,
                autofocus: true,
                style: Stv.sansStyle(16),
                textInputAction: TextInputAction.done,
                onChanged: _onChanged,
                onSubmitted: (_) => _submit(list),
                decoration: InputDecoration(
                  hintText: 'Item, e.g. Milch 2L, Eier',
                  prefixIcon: const SizedBox(
                    width: 46,
                    height: 44,
                    child: Center(child: StvIcon(StvGlyph.search, size: 18, color: Stv.grey500)),
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 44),
                  suffixIcon: q.isEmpty
                      ? null
                      : StvIconButton(
                          StvGlyph.x,
                          tooltip: 'Clear',
                          size: 16,
                          color: Stv.grey300,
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

  // ------------------------------------------------------------ catalogue

  Widget _catalogue(BuildContext context, ShoppingList list) {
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

    const gridPad = EdgeInsets.symmetric(horizontal: Stv.x);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Stv.x),
            children: [
              StvChip('All', on: _jumpedTo == null, onTap: () => _jumpTo(null)),
              for (final c in categories)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: StvChip(
                    ShoppingCatalogue.categoryLabel(c),
                    emoji: ShoppingCatalogue.categoryEmoji(c),
                    on: _jumpedTo == c,
                    onTap: () => _jumpTo(c),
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
                  padding: const EdgeInsets.fromLTRB(Stv.x, 10, Stv.x, 0),
                  sliver: SliverToBoxAdapter(
                    child: SizedBox(
                      key: const Key('shopping-add-recent'),
                      height: 28,
                      child: Row(
                        children: [
                          const Caps('Recently bought', size: 12, color: Stv.grey300),
                          const SizedBox(width: 8),
                          Text('${list.bought.length}', style: Stv.monoStyle(12, color: Stv.grey500)),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: gridPad,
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
                  padding: const EdgeInsets.fromLTRB(Stv.x, 20, Stv.x, 0),
                  sliver: SliverToBoxAdapter(
                    child: ShoppingCategoryHeader(
                      key: _categoryKeys.putIfAbsent(c, GlobalKey.new),
                      category: c,
                      count: itemsOf(c).length,
                      trailing: () {
                        final n = itemsOf(c).where((i) => list.contains(i.name)).length;
                        return n == 0
                            ? null
                            : Text('$n ON LIST', style: Stv.monoStyle(11, color: Stv.grey500, ls: 6));
                      }(),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: gridPad,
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
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _doneBar(BuildContext context, ShoppingList list) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Seam(),
        Padding(
          padding: EdgeInsets.fromLTRB(Stv.x, 14, Stv.x, 14 + MediaQuery.viewPaddingOf(context).bottom),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Caps('${list.openCount} on ${list.title}', size: 12),
                    const SizedBox(height: 4),
                    Text('Tap a tile to add or remove', style: Stv.monoStyle(12, color: Stv.grey500)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              StvButton('Done', height: 52, padding: 32, onPressed: () => Navigator.of(context).pop()),
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ suggestions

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
    final s = _suggest(list);
    final onList = list.openItem(s.name);
    final categories = pickableCategories(list);
    final typedKey = ShoppingCatalogue.fold(s.typedName);
    final accent = Stv.accent(context);
    final onAccent = Stv.onAccent(context);
    final metaOnAccent = onAccent.withValues(alpha: 0.72);

    return ListView(
      padding: const EdgeInsets.fromLTRB(Stv.x, 6, Stv.x, 24),
      children: [
        const FieldLabel('Best match'),
        Semantics(
          button: true,
          label: 'Add ${s.name}',
          child: GestureDetector(
            key: const Key('shopping-best-match'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _addOne(s.name, s.spec, s.category),
            child: PressFeedback(
              scale: true,
              child: Container(
                color: accent,
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                constraints: const BoxConstraints(minHeight: 72),
                child: Row(
                  children: [
                    Text(s.emoji, style: const TextStyle(fontSize: 26)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Stv.sansStyle(17, color: onAccent, weight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          if (s.custom)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: CategoryMenu(
                                categories: categories,
                                onSelected: (c) => setState(() => _pickedCategory[typedKey] = c),
                                builder: (open) => GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: open,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(ShoppingCatalogue.categoryEmoji(s.category),
                                          style: const TextStyle(fontSize: 12)),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          [if (s.spec.isNotEmpty) s.spec, ShoppingCatalogue.categoryLabel(s.category)]
                                              .join(' · ')
                                              .toUpperCase(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Stv.monoStyle(11, color: metaOnAccent, ls: 6),
                                        ),
                                      ),
                                      StvIcon(StvGlyph.chev, size: 14, color: metaOnAccent),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          else
                            Text(
                              onList != null
                                  ? 'ALREADY ON THE LIST'
                                  : [if (s.spec.isNotEmpty) s.spec, ShoppingCatalogue.categoryLabel(s.category)]
                                      .join(' · ')
                                      .toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Stv.monoStyle(11, color: metaOnAccent, ls: 6),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(border: Border.all(color: onAccent, width: Stv.outline)),
                      child: Text('ENTER ADDS IT', style: Stv.capsStyle(10, color: onAccent, ls: 6)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (s.others.isNotEmpty) ...[
          const SizedBox(height: 24),
          const FieldLabel('Also matching'),
          for (final item in s.others)
            _MatchRow(
              key: ValueKey('match-${item.name}'),
              item: item,
              onList: list.openItem(item.name),
              onTap: () => _toggle(list, item),
            ),
        ],
        if (!s.custom) ...[
          const SizedBox(height: 14),
          CategoryMenu(
            categories: categories,
            onSelected: (c) => _addOne(s.typedName, s.spec, c),
            builder: (open) => Semantics(
              button: true,
              label: 'Create ${_query.text.trim()}',
              child: GestureDetector(
                key: const Key('shopping-create-own'),
                behavior: HitTestBehavior.opaque,
                onTap: open,
                child: PressFeedback(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 64),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(border: Border.all(color: Stv.line, width: Stv.outline)),
                    child: Row(
                      children: [
                        Text('( + )', style: Stv.monoStyle(13, color: Stv.paper)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Something else? Create “${_query.text.trim()}”',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Stv.sansStyle(15),
                              ),
                              const SizedBox(height: 2),
                              Text('Own item · you pick the category', style: Stv.monoStyle(11, color: Stv.grey500)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------ quick-add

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
    final entries = _quickEntries(list);
    final fresh = entries.where((e) => !e.onList).length;
    final dupes = entries.length - fresh;
    final categories = pickableCategories(list);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Stv.x, 6, Stv.x, 24),
      children: [
        FieldLabel(
          '$fresh new${dupes > 0 ? ' · $dupes already on the list' : ''}',
          // The hint only fits next to a short count.
          trailing: dupes > 0
              ? null
              : Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text('SEPARATE WITH COMMAS', style: Stv.monoStyle(11, color: Stv.grey500, ls: 6)),
                ),
        ),
        const SizedBox(height: 2),
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.fromLTRB(16, 8, 0, 8),
              decoration: BoxDecoration(
                color: e.onList ? null : Stv.raised,
                border: e.onList ? Border.all(color: Stv.hair) : null,
              ),
              child: Row(
                children: [
                  Opacity(
                    opacity: e.onList ? 0.35 : 1,
                    child: Text(e.emoji, style: const TextStyle(fontSize: 20)),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.spec.isEmpty ? e.name : '${e.name} · ${e.spec}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Stv.sansStyle(16, color: e.onList ? Stv.grey500 : Stv.paper),
                        ),
                        const SizedBox(height: 2),
                        if (e.onList)
                          Text('ALREADY ON LIST · SKIPPED', style: Stv.monoStyle(11, color: Stv.grey500, ls: 4))
                        else if (e.custom)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: CategoryMenuChip(
                              category: e.category,
                              categories: categories,
                              onSelected: (c) => setState(() => _pickedCategory[e.key] = c),
                            ),
                          )
                        else
                          Text(ShoppingCatalogue.categoryLabel(e.category),
                              style: Stv.monoStyle(11, color: Stv.grey500)),
                      ],
                    ),
                  ),
                  if (!e.onList)
                    StvIconButton(
                      StvGlyph.x,
                      tooltip: 'Skip',
                      size: 16,
                      color: Stv.grey300,
                      onPressed: () => setState(() => _dismissed.add(e.key)),
                    ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 16),
          child: Text(
            'Own items need a category, so they land under the right heading in ${list.fileName}.',
            style: Stv.monoStyle(12, color: Stv.grey500, height: 1.5),
          ),
        ),
        StvButton(
          'Add $fresh ${fresh == 1 ? 'item' : 'items'}',
          key: const Key('shopping-quick-add'),
          glyph: StvGlyph.plus,
          height: 56,
          expand: true,
          onPressed: fresh == 0 ? null : () => _addQuickAdd(list),
        ),
      ],
    );
  }
}

/// "Also matching" row: emoji, name, category; plus or ON LIST tag.
class _MatchRow extends StatelessWidget {
  const _MatchRow({super.key, required this.item, required this.onList, required this.onTap});

  final CatalogueItem item;
  final ShoppingItem? onList;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: () {
        AppFeedback.light();
        onTap();
      },
      semanticLabel: onList != null ? '${item.name}, on list' : 'Add ${item.name}',
      child: SizedBox(
        height: 60,
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Text(onList?.displayEmoji ?? item.emoji, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          onList == null || onList!.spec.isEmpty ? item.name : '${item.name} · ${onList!.spec}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Stv.sansStyle(16),
                        ),
                        Text(
                          Stv.caps(ShoppingCatalogue.categoryLabel(item.category)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Stv.monoStyle(11, color: Stv.grey500, ls: 6),
                        ),
                      ],
                    ),
                  ),
                  if (onList != null)
                    const StvTag('On list')
                  else
                    const StvIcon(StvGlyph.plus, size: 18, color: Stv.grey300),
                ],
              ),
            ),
            const Hairline(inset: 0),
          ],
        ),
      ),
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

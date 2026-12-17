import 'dart:async';

import 'package:flutter/material.dart';

import '../models/shopping_catalogue.dart';
import '../models/shopping_list.dart';
import '../services/app_feedback.dart';
import '../services/shopping_repository.dart';
import '../widgets/shopping_tile.dart';
import '../widgets/stv.dart';

// ---------------------------------------------------------------- overlay

/// Shows [child] as a SteviaSource sheet (paper top edge, handle, caps
/// title on a seam, drag-down-to-close). [title] null = [child] draws
/// its own head. [fullHeight] = false sizes the sheet to its content.
Future<T?> showShoppingOverlay<T>(
  BuildContext context, {
  required Widget child,
  String? title,
  String? meta,
  Widget? trailing,
  bool close = true,
  bool fullHeight = true,
  double? topGap,
}) {
  return showStvSheet<T>(
    context,
    fullHeight: fullHeight,
    topGap: topGap,
    builder: (_) => title == null
        ? Material(color: Stv.sheet, child: child)
        : StvSheetFrame(
            title: title,
            meta: meta,
            trailing: trailing,
            close: close,
            expand: fullHeight,
            child: child,
          ),
  );
}

/// Grey Hack label above a field, with an optional right-aligned hint.
class _Label extends StatelessWidget {
  const _Label(this.text, {this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: FieldLabel(
        text,
        trailing: trailing == null
            ? null
            : Text(Stv.caps(trailing!), style: Stv.monoStyle(11, color: Stv.grey500, ls: 6)),
      ),
    );
  }
}

/// Every category a user can pick: built-ins + ones used in [list].
List<String> pickableCategories(ShoppingList? list) =>
    list?.allCategories ??
    [for (final c in ShoppingCatalogue.categories) c.name];

/// Small square outlined chip with a category menu (quick-add rows).
class CategoryMenuChip extends StatelessWidget {
  const CategoryMenuChip({
    super.key,
    required this.category,
    required this.categories,
    required this.onSelected,
  });

  final String category;
  final List<String> categories;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return CategoryMenu(
      categories: categories,
      onSelected: onSelected,
      builder: (open) => StvChip(
        ShoppingCatalogue.categoryLabel(category),
        emoji: ShoppingCatalogue.categoryEmoji(category),
        height: 36,
        size: 11,
        onTap: open,
        trailing: const StvIcon(StvGlyph.chev, size: 14, color: Stv.grey300),
      ),
    );
  }
}

/// Square menu of every pickable category around [builder]'s anchor.
class CategoryMenu extends StatelessWidget {
  const CategoryMenu({
    super.key,
    required this.categories,
    required this.onSelected,
    required this.builder,
  });

  final List<String> categories;
  final ValueChanged<String> onSelected;
  final Widget Function(VoidCallback open) builder;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Stv.raised),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(side: BorderSide(color: Stv.line, width: Stv.outline)),
        ),
        maximumSize: WidgetStatePropertyAll(Size(360, 420)),
      ),
      menuChildren: [
        for (final c in categories)
          MenuItemButton(
            leadingIcon: Text(ShoppingCatalogue.categoryEmoji(c), style: const TextStyle(fontSize: 16)),
            onPressed: () {
              AppFeedback.selection();
              onSelected(c);
            },
            child: Text(ShoppingCatalogue.categoryLabel(c), style: Stv.sansStyle(15)),
          ),
      ],
      builder: (context, controller, _) =>
          builder(() => controller.isOpen ? controller.close() : controller.open()),
    );
  }
}

/// Two buttons side by side (Remove / Save, Clear bought / Delete list).
class _ButtonPair extends StatelessWidget {
  const _ButtonPair(this.left, this.right);
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: left),
          const SizedBox(width: 12),
          Expanded(child: right),
        ],
      );
}

// ---------------------------------------------------------------- 06 edit

Future<void> showShoppingItemEditor(
  BuildContext context, {
  required ShoppingRepository repo,
  required ShoppingList list,
  required ShoppingItem item,
}) {
  return showShoppingOverlay<void>(
    context,
    title: 'Edit item',
    fullHeight: false,
    child: ShoppingItemEditor(repo: repo, list: list, item: item),
  );
}

/// Edit item: name, spec + quick chips, note, category, Remove / Save.
class ShoppingItemEditor extends StatefulWidget {
  const ShoppingItemEditor({
    super.key,
    required this.repo,
    required this.list,
    required this.item,
  });

  final ShoppingRepository repo;
  final ShoppingList list;
  final ShoppingItem item;

  @override
  State<ShoppingItemEditor> createState() => _ShoppingItemEditorState();
}

class _ShoppingItemEditorState extends State<ShoppingItemEditor> {
  late final _name = TextEditingController(text: widget.item.name);
  late final _spec = TextEditingController(text: widget.item.spec);
  late final _note = TextEditingController(text: widget.item.note);
  late String _category = widget.item.effectiveCategory;
  bool _editingName = false;

  @override
  void dispose() {
    _name.dispose();
    _spec.dispose();
    _note.dispose();
    super.dispose();
  }

  List<String> get _specChips {
    final chips = <String>[...?widget.repo.lookup(widget.item.name)?.specs];
    final current = widget.item.spec.trim();
    if (current.isNotEmpty && !chips.contains(current)) {
      chips.insert(0, current);
    }
    return chips;
  }

  Future<void> _save() async {
    AppFeedback.light();
    final name = _name.text.trim().isEmpty
        ? widget.item.name
        : _name.text.trim();
    final updated = widget.item.copyWith(
      name: name,
      spec: _spec.text.trim(),
      note: _note.text.trim(),
      category: _category,
    );
    Navigator.of(context).pop();
    await widget.repo.updateItem(
      widget.list.fileName,
      widget.item.name,
      updated,
    );
  }

  Future<void> _remove() async {
    AppFeedback.heavy();
    Navigator.of(context).pop();
    await widget.repo.removeItem(widget.list.fileName, widget.item.name);
  }

  @override
  Widget build(BuildContext context) {
    final categories = pickableCategories(widget.list);
    if (!categories.contains(_category)) categories.add(_category);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        Stv.x,
        18,
        Stv.x,
        24 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(widget.item.displayEmoji, style: const TextStyle(fontSize: 30)),
              const SizedBox(width: 16),
              Expanded(
                child: _editingName
                    ? TextField(
                        key: const Key('shopping-edit-name'),
                        controller: _name,
                        autofocus: true,
                        style: Stv.sansStyle(20, weight: FontWeight.w600),
                        decoration: const InputDecoration(isDense: true),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Stv.sansStyle(22, weight: FontWeight.w600),
                          ),
                          Text(
                            Stv.caps('${ShoppingCatalogue.categoryLabel(_category)} · on ${widget.list.title}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Stv.monoStyle(11, color: Stv.grey500, ls: 6),
                          ),
                        ],
                      ),
              ),
              StvIconButton(
                StvGlyph.edit,
                tooltip: 'Rename',
                size: 16,
                color: Stv.grey300,
                onPressed: () => setState(() => _editingName = !_editingName),
              ),
            ],
          ),
          const _Label('Amount / spec'),
          TextField(
            key: const Key('shopping-edit-spec'),
            controller: _spec,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'e.g. 2 L, 500 g, Bio',
              suffixIcon: _spec.text.isEmpty
                  ? null
                  : StvIconButton(
                      StvGlyph.x,
                      tooltip: 'Clear',
                      size: 16,
                      color: Stv.grey300,
                      onPressed: () => setState(_spec.clear),
                    ),
            ),
          ),
          if (_specChips.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in _specChips)
                  StvChip(
                    s,
                    on: _spec.text.trim() == s,
                    height: 32,
                    size: 11,
                    onTap: () {
                      AppFeedback.selection();
                      final on = _spec.text.trim() != s;
                      setState(() => _spec.text = on ? s : '');
                    },
                  ),
              ],
            ),
          ],
          const _Label('Note'),
          TextField(
            key: const Key('shopping-edit-note'),
            controller: _note,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(hintText: 'Add a note'),
          ),
          const _Label('Category'),
          CategoryMenu(
            key: const Key('shopping-edit-category'),
            categories: categories,
            onSelected: (c) => setState(() => _category = c),
            builder: (open) => Tap(
              onTap: open,
              semanticLabel: 'Category: ${ShoppingCatalogue.categoryLabel(_category)}',
              fill: Stv.selected,
              child: Container(
                height: 48,
                color: Stv.raised,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Text(ShoppingCatalogue.categoryEmoji(_category), style: const TextStyle(fontSize: 16)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        ShoppingCatalogue.categoryLabel(_category),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Stv.sansStyle(16),
                      ),
                    ),
                    const StvIcon(StvGlyph.chev, size: 16, color: Stv.grey300),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          _ButtonPair(
            StvButton('Remove', kind: StvButtonKind.danger, glyph: StvGlyph.trash, height: 52, onPressed: _remove),
            StvButton('Save', height: 52, onPressed: _save),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 07 switcher

/// What the user picked in the list switcher.
sealed class SwitcherResult {
  const SwitcherResult();
}

class SwitcherSelect extends SwitcherResult {
  const SwitcherSelect(this.fileName);
  final String fileName;
}

class SwitcherNewList extends SwitcherResult {
  const SwitcherNewList();
}

class SwitcherManage extends SwitcherResult {
  const SwitcherManage();
}

Future<SwitcherResult?> showShoppingListSwitcher(
  BuildContext context, {
  required ShoppingRepository repo,
  required String? selected,
}) {
  return showShoppingOverlay<SwitcherResult>(
    context,
    title: 'Shopping lists',
    close: false,
    fullHeight: false,
    trailing: Builder(
      builder: (context) => Tap(
        onTap: () => Navigator.of(context).pop(const SwitcherManage()),
        semanticLabel: 'Manage',
        child: SizedBox(
          height: 48,
          child: Center(child: Text('MANAGE  ( → )', style: Stv.monoStyle(12, color: Stv.grey300, ls: 6))),
        ),
      ),
    ),
    child: ShoppingListSwitcher(repo: repo, selected: selected),
  );
}

/// All lists with counts, New list, folder hint.
class ShoppingListSwitcher extends StatelessWidget {
  const ShoppingListSwitcher({
    super.key,
    required this.repo,
    required this.selected,
  });

  final ShoppingRepository repo;
  final String? selected;

  @override
  Widget build(BuildContext context) {
    final lists = repo.lists;
    return SingleChildScrollView(
      padding: EdgeInsets.only(top: 2, bottom: 20 + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final l in lists)
            _SwitcherRow(
              list: l,
              selected: l.fileName == selected,
              onTap: () {
                AppFeedback.selection();
                Navigator.of(context).pop(SwitcherSelect(l.fileName));
              },
            ),
          const SizedBox(height: 4),
          const Seam(),
          Tap(
            onTap: () => Navigator.of(context).pop(const SwitcherNewList()),
            semanticLabel: 'New list',
            child: SizedBox(
              height: 60,
              child: Row(
                children: [
                  const SizedBox(width: Stv.x + 4),
                  Text('( + )', style: Stv.monoStyle(14, color: Stv.paper)),
                  const SizedBox(width: 18),
                  const Caps('New list', size: 13),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Stv.x, 6, Stv.x, 0),
            child: Text(
              '${lists.length} ${lists.length == 1 ? 'list' : 'lists'} · '
              'Markdown files in ${ShoppingList.folder}/',
              style: Stv.monoStyle(12, color: Stv.grey500),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitcherRow extends StatelessWidget {
  const _SwitcherRow({
    required this.list,
    required this.selected,
    required this.onTap,
  });

  final ShoppingList list;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = list.openCount;
    return Semantics(
      selected: selected,
      child: Tap(
        onTap: onTap,
        child: Container(
          height: 68,
          color: selected ? Stv.selected : null,
          padding: const EdgeInsets.symmetric(horizontal: Stv.x),
          child: Row(
            children: [
              EmojiSquare(emoji: list.icon, size: 44, color: selected ? Stv.ink : Stv.raised),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      list.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Stv.sansStyle(16, weight: selected ? FontWeight.w600 : FontWeight.w400),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      n == 0 ? 'EMPTY' : '$n ${n == 1 ? 'ITEM' : 'ITEMS'}',
                      style: Stv.monoStyle(11, color: Stv.grey500, ls: 6),
                    ),
                  ],
                ),
              ),
              if (selected) StvIcon(StvGlyph.check, size: 20, color: Stv.accent(context), strokeWidth: 2),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- 08 settings

const shoppingSettingsIcons = ['🏠', '🛒', '🧴', '🎉', '🌿', '🍷', '🐾', '🧺'];
const shoppingNewListIcons = ['🎉', '🏠', '🧴', '🌿', '🍷', '🛒'];

/// Square emoji cells; the selected one has a 2 px paper outline.
class EmojiPickerRow extends StatelessWidget {
  const EmojiPickerRow({
    super.key,
    required this.icons,
    required this.selected,
    required this.onSelected,
    this.size = 44,
    this.fitOneRow = false,
    this.fill = Stv.raised,
  });

  final List<String> icons;
  final String selected;
  final ValueChanged<String> onSelected;
  final double size;
  final Color fill;

  /// Shrinks the cells so all icons fit one row on narrow phones. Uses a
  /// LayoutBuilder, so keep it off inside dialogs (intrinsic sizing).
  final bool fitOneRow;

  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    if (!fitOneRow) return _wrap(size);
    return LayoutBuilder(
      builder: (context, c) {
        final fit = c.maxWidth.isFinite
            ? (c.maxWidth - _gap * (icons.length - 1)) / icons.length
            : size;
        return _wrap(fit < size ? fit : size);
      },
    );
  }

  Widget _wrap(double size) {
    return Wrap(
      spacing: _gap,
      runSpacing: _gap,
      children: [
        for (final e in icons)
          Semantics(
            selected: e == selected,
            button: true,
            label: e,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                AppFeedback.selection();
                onSelected(e);
              },
              child: AnimatedContainer(
                duration: Motion.press,
                curve: Motion.easeOut,
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fill,
                  border: Border.all(color: e == selected ? Stv.paper : fill, width: 2),
                ),
                child: Text(e, style: TextStyle(fontSize: size * 0.48)),
              ),
            ),
          ),
      ],
    );
  }
}

/// Opens list settings. Resolves to true when the list was deleted.
Future<bool?> showShoppingListSettings(
  BuildContext context, {
  required ShoppingRepository repo,
  required String fileName,
  required String vaultDescription,
}) {
  return showShoppingOverlay<bool>(
    context,
    title: 'List settings',
    topGap: 16,
    child: ShoppingListSettings(
      repo: repo,
      fileName: fileName,
      vaultDescription: vaultDescription,
    ),
  );
}

/// List settings: name, icon, category order, storage box, Clear / Delete.
class ShoppingListSettings extends StatefulWidget {
  const ShoppingListSettings({
    super.key,
    required this.repo,
    required this.fileName,
    required this.vaultDescription,
  });

  final ShoppingRepository repo;
  final String fileName;
  final String vaultDescription;

  @override
  State<ShoppingListSettings> createState() => _ShoppingListSettingsState();
}

class _ShoppingListSettingsState extends State<ShoppingListSettings> {
  late final TextEditingController _name = TextEditingController(
    text: widget.repo.list(widget.fileName)?.title ?? '',
  );
  bool _showAll = false;
  bool _deleted = false;
  static const _collapsedCount = 6;

  @override
  void dispose() {
    _saveName();
    _name.dispose();
    super.dispose();
  }

  void _saveName() {
    if (_deleted) return;
    final list = widget.repo.list(widget.fileName);
    final name = _name.text.trim();
    if (list != null && name.isNotEmpty && name != list.title) {
      // Deferred: called from dispose(), when the tree is locked and the
      // repository's notifyListeners() must not rebuild synchronously.
      final repo = widget.repo;
      final fileName = widget.fileName;
      unawaited(Future(() => repo.updateMeta(fileName, title: name)));
    }
  }

  Future<void> _delete(ShoppingList list) async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete list?',
      body: 'Delete "${list.title}" and its file ${list.path}? This cannot be undone.',
    );
    if (!ok || !mounted) return;
    AppFeedback.heavy();
    _deleted = true;
    Navigator.of(context).pop(true);
    await widget.repo.deleteList(list.fileName);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.repo,
      builder: (context, _) {
        final list = widget.repo.list(widget.fileName);
        if (list == null) {
          return Center(
            child: Text('This list no longer exists.', style: Stv.sansStyle(15, color: Stv.grey300)),
          );
        }
        return _buildBody(context, list);
      },
    );
  }

  Widget _buildBody(BuildContext context, ShoppingList list) {
    final all = list.allCategories;
    final visible = _showAll ? all : all.take(_collapsedCount).toList();
    final hidden = all.length - visible.length;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        0,
        0,
        0,
        24 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Stv.x),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Label('Name'),
              TextField(
                key: const Key('shopping-settings-name'),
                controller: _name,
                textInputAction: TextInputAction.done,
                style: Stv.sansStyle(16),
                onSubmitted: (_) => _saveName(),
              ),
              const _Label('Icon'),
              EmojiPickerRow(
                icons: shoppingSettingsIcons.contains(list.icon)
                    ? shoppingSettingsIcons
                    : [list.icon, ...shoppingSettingsIcons.take(7)],
                selected: list.icon,
                fitOneRow: true,
                onSelected: (e) =>
                    widget.repo.updateMeta(list.fileName, icon: e),
              ),
              const _Label('Category order', trailing: 'Drag to sort'),
            ],
          ),
        ),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          proxyDecorator: (child, _, _) => Material(color: Stv.selected, child: child),
          onReorderItem: (oldIndex, newIndex) {
            final next = [...visible];
            next.insert(newIndex, next.removeAt(oldIndex));
            AppFeedback.selection();
            widget.repo.updateMeta(
              list.fileName,
              order: [...next, ...all.skip(visible.length)],
            );
          },
          children: [
            for (var i = 0; i < visible.length; i++)
              ReorderableDragStartListener(
                key: ValueKey('cat-${visible[i]}'),
                index: i,
                child: SizedBox(
                  height: 48,
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Stv.x),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 32,
                              child: Text(
                                (i + 1).toString().padLeft(2, '0'),
                                style: Stv.monoStyle(12, color: Stv.grey500),
                              ),
                            ),
                            Text(ShoppingCatalogue.categoryEmoji(visible[i]), style: const TextStyle(fontSize: 16)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                ShoppingCatalogue.categoryLabel(visible[i]),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Stv.sansStyle(15),
                              ),
                            ),
                            const StvIcon(StvGlyph.drag, size: 18, color: Stv.grey500),
                          ],
                        ),
                      ),
                      const Positioned(left: 0, right: 0, bottom: 0, child: Hairline()),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (hidden > 0 || _showAll)
          Align(
            alignment: Alignment.centerLeft,
            child: Tap(
              onTap: () => setState(() => _showAll = !_showAll),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Stv.x, vertical: 14),
                child: Text(
                  _showAll ? 'SHOW LESS' : '+ $hidden MORE',
                  style: Stv.monoStyle(11, color: Stv.grey300, ls: 6),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Stv.x, 8, Stv.x, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                decoration: BoxDecoration(border: Border.all(color: Stv.line, width: Stv.outline)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StvIcon(StvGlyph.check, size: 16, color: Stv.paper, strokeWidth: 2),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Caps('Saved in vault · offline', size: 11),
                          const SizedBox(height: 8),
                          Text(list.path, style: Stv.monoStyle(13, color: Stv.grey300)),
                          const SizedBox(height: 6),
                          Text(
                            'Syncs like your tasks (Obsidian Sync, Syncthing)',
                            style: Stv.monoStyle(11, color: Stv.grey500),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _ButtonPair(
                StvButton(
                  'Clear bought',
                  kind: StvButtonKind.ghost,
                  height: 52,
                  padding: 12,
                  onPressed: list.bought.isEmpty
                      ? null
                      : () {
                          AppFeedback.light();
                          widget.repo.clearBought(list.fileName);
                        },
                ),
                StvButton(
                  'Delete list',
                  kind: StvButtonKind.danger,
                  glyph: StvGlyph.trash,
                  height: 52,
                  padding: 12,
                  onPressed: () => _delete(list),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- 09 new list

/// Result of the "New list" dialog.
class NewListRequest {
  const NewListRequest({
    required this.title,
    required this.icon,
    this.copyFrom,
    this.template,
  });

  final String title;
  final String icon;
  final String? copyFrom;
  final ShoppingTemplate? template;
}

Future<NewListRequest?> showNewShoppingListDialog(
  BuildContext context, {
  ShoppingList? current,
}) {
  return showDialog<NewListRequest>(
    context: context,
    useRootNavigator: true,
    barrierColor: Stv.dialogScrim,
    builder: (_) => NewShoppingListDialog(current: current),
  );
}

/// Frame 09: name, icon, start with (empty / copy / template).
class NewShoppingListDialog extends StatefulWidget {
  const NewShoppingListDialog({super.key, this.current});

  final ShoppingList? current;

  @override
  State<NewShoppingListDialog> createState() => _NewShoppingListDialogState();
}

class _NewShoppingListDialogState extends State<NewShoppingListDialog> {
  final _name = TextEditingController();
  String _icon = shoppingNewListIcons.first;

  /// 'empty', 'copy', or a template title.
  String _start = 'empty';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _onNameChanged(String v) {
    // Typing a template's name suggests it (and its icon), like "Party".
    final t = ShoppingCatalogue.templates
        .where(
          (t) => ShoppingCatalogue.fold(t.title) == ShoppingCatalogue.fold(v),
        )
        .firstOrNull;
    setState(() {
      if (t != null) {
        _start = t.title;
        _icon = t.icon;
      }
    });
  }

  void _create() {
    final title = _name.text.trim();
    if (title.isEmpty) return;
    AppFeedback.light();
    Navigator.of(context).pop(
      NewListRequest(
        title: title,
        icon: _icon,
        copyFrom: _start == 'copy' ? widget.current?.fileName : null,
        template: ShoppingCatalogue.templates
            .where((t) => t.title == _start)
            .firstOrNull,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.current;
    Widget chip(String value, String label, {String? emoji}) => StvChip(
          label,
          emoji: emoji,
          on: _start == value,
          height: 34,
          size: 11,
          onTap: () {
            AppFeedback.selection();
            setState(() => _start = value);
          },
        );
    return StvDialog<NewListRequest?>(
      title: 'New list',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Name'),
          TextField(
            key: const Key('shopping-new-list-name'),
            controller: _name,
            autofocus: true,
            style: Stv.sansStyle(16),
            onChanged: _onNameChanged,
            onSubmitted: (_) => _create(),
            decoration: const InputDecoration(hintText: 'e.g. Baumarkt'),
          ),
          const _Label('Icon'),
          EmojiPickerRow(
            icons: shoppingNewListIcons,
            selected: _icon,
            size: 36,
            fill: Stv.selected,
            onSelected: (e) => setState(() => _icon = e),
          ),
          const _Label('Start with'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip('empty', 'Empty'),
              if (current != null) chip('copy', 'Copy ${current.title}'),
              for (final t in ShoppingCatalogue.templates)
                chip(t.title, t.title, emoji: t.icon),
            ],
          ),
        ],
      ),
      actions: [
        const StvAction<NewListRequest?>('Cancel', null),
        StvAction<NewListRequest?>('Create', null, kind: StvActionKind.primary, onPressed: _create),
      ],
    );
  }
}

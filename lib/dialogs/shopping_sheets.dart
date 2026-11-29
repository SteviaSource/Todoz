import 'dart:async';

import 'package:flutter/material.dart';

import '../models/shopping_catalogue.dart';
import '../models/shopping_list.dart';
import '../services/app_feedback.dart';
import '../services/shopping_repository.dart';
import '../widgets/shopping_tile.dart';

// ---------------------------------------------------------------- overlay

/// Shows [child] in the app's full-screen overlay pattern: `showDialog`,
/// 20 px rounded top corners, a 40×5 drag pill and swipe-down-to-close.
///
/// [fullHeight] = false sizes the sheet to its content (frames 06/07).
Future<T?> showShoppingOverlay<T>(
  BuildContext context, {
  required Widget child,
  bool fullHeight = true,
}) {
  return showDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    builder: (_) => ShoppingOverlayFrame(fullHeight: fullHeight, child: child),
  );
}

class ShoppingOverlayFrame extends StatelessWidget {
  const ShoppingOverlayFrame({
    super.key,
    required this.child,
    this.fullHeight = true,
  });

  final Widget child;
  final bool fullHeight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sheet = ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: Material(
        color: scheme.surface,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: fullHeight ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.center,
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              if (fullHeight)
                Expanded(child: child)
              else
                Flexible(child: child),
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: GestureDetector(
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) > 300) Navigator.of(context).pop();
          },
          child: Column(
            children: [
              if (fullHeight)
                const SizedBox(height: 12)
              else
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
              if (fullHeight) Expanded(child: sheet) else sheet,
            ],
          ),
        ),
      ),
    );
  }
}

/// Sheet title row: big title + close button (frames 03, 08).
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
          trailing ??
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                trailing!,
                maxLines: 1,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: scheme.outline),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Every category a user can pick: built-ins + ones used in [list].
List<String> pickableCategories(ShoppingList? list) =>
    list?.allCategories ??
    [for (final c in ShoppingCatalogue.categories) c.name];

/// Small `secondaryContainer` chip with a category menu (frame 05).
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
    final scheme = Theme.of(context).colorScheme;
    return MenuAnchor(
      menuChildren: [
        for (final c in categories)
          MenuItemButton(
            leadingIcon: Text(ShoppingCatalogue.categoryEmoji(c)),
            onPressed: () => onSelected(c),
            child: Text(ShoppingCatalogue.categoryLabel(c)),
          ),
      ],
      builder: (context, controller, _) => Material(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () =>
              controller.isOpen ? controller.close() : controller.open(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ShoppingCatalogue.categoryEmoji(category),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    ShoppingCatalogue.categoryLabel(category),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
                Icon(
                  Icons.expand_more,
                  size: 16,
                  color: scheme.onSecondaryContainer,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
    fullHeight: false,
    child: ShoppingItemEditor(repo: repo, list: list, item: item),
  );
}

/// Frame 06: spec + quick chips, note, category, Remove / Save.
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
    final scheme = Theme.of(context).colorScheme;
    final categories = pickableCategories(widget.list);
    if (!categories.contains(_category)) categories.add(_category);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              EmojiSquare(
                emoji: widget.item.displayEmoji,
                size: 64,
                radius: 16,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_editingName)
                      TextField(
                        key: const Key('shopping-edit-name'),
                        controller: _name,
                        autofocus: true,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: const InputDecoration(isDense: true),
                      )
                    else
                      Text(
                        widget.item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      '${ShoppingCatalogue.categoryLabel(_category)} · on ${widget.list.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Rename',
                icon: const Icon(Icons.edit_outlined),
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
                  : IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close),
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
                  ChoiceChip(
                    label: Text(s),
                    selected: _spec.text.trim() == s,
                    selectedColor: scheme.secondaryContainer,
                    onSelected: (on) {
                      AppFeedback.selection();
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
            decoration: const InputDecoration(
              hintText: 'Add a note',
              prefixIcon: Icon(Icons.description_outlined),
            ),
          ),
          const _Label('Category'),
          DropdownMenu<String>(
            key: const Key('shopping-edit-category'),
            initialSelection: _category,
            expandedInsets: EdgeInsets.zero,
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: scheme.surfaceContainer,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
            leadingIcon: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                ShoppingCatalogue.categoryEmoji(_category),
                style: const TextStyle(fontSize: 18),
              ),
            ),
            onSelected: (c) {
              if (c != null) setState(() => _category = c);
            },
            dropdownMenuEntries: [
              for (final c in categories)
                DropdownMenuEntry(
                  value: c,
                  label: ShoppingCatalogue.categoryLabel(c),
                  leadingIcon: Text(ShoppingCatalogue.categoryEmoji(c)),
                ),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                    side: BorderSide(color: scheme.error),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _remove,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _save,
                  icon: const Icon(Icons.check),
                  label: const Text('Save'),
                ),
              ),
            ],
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
    fullHeight: false,
    child: ShoppingListSwitcher(repo: repo, selected: selected),
  );
}

/// Frame 07: all lists with counts, New list, Manage, folder hint.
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
    final scheme = Theme.of(context).colorScheme;
    final lists = repo.lists;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(
            'Shopping lists',
            trailing: TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(const SwitcherManage()),
              child: const Text(
                'Manage',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          for (final l in lists)
            _SwitcherRow(
              list: l,
              selected: l.fileName == selected,
              onTap: () {
                AppFeedback.selection();
                Navigator.of(context).pop(SwitcherSelect(l.fileName));
              },
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Divider(color: scheme.outlineVariant, height: 1),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outline),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.add, color: scheme.primary),
            ),
            title: Text(
              'New list',
              style: TextStyle(color: scheme.primary, fontSize: 16),
            ),
            onTap: () => Navigator.of(context).pop(const SwitcherNewList()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Icon(Icons.folder_outlined, size: 18, color: scheme.outline),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${lists.length} ${lists.length == 1 ? 'list' : 'lists'} · '
                    'Markdown files in ${ShoppingList.folder}/',
                    style: TextStyle(fontSize: 13, color: scheme.outline),
                  ),
                ),
              ],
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
    final scheme = Theme.of(context).colorScheme;
    final n = list.openCount;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected ? scheme.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                EmojiSquare(
                  emoji: list.icon,
                  color: selected
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHigh,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        list.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                      Text(
                        n == 0 ? 'Empty' : '$n ${n == 1 ? 'item' : 'items'}',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Icon(Icons.check, color: scheme.onSecondaryContainer)
                else if (n > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$n',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- 08 settings

const shoppingSettingsIcons = ['🏠', '🛒', '🧴', '🎉', '🌿', '🍷', '🐾', '🧺'];
const shoppingNewListIcons = ['🎉', '🏠', '🧴', '🌿', '🍷', '🛒'];

/// Emoji square picker; the selected one is `primaryContainer` + 2 px
/// `primary` ring.
class EmojiPickerRow extends StatelessWidget {
  const EmojiPickerRow({
    super.key,
    required this.icons,
    required this.selected,
    required this.onSelected,
    this.size = 44,
    this.fitOneRow = false,
  });

  final List<String> icons;
  final String selected;
  final ValueChanged<String> onSelected;
  final double size;

  /// Shrinks the squares so all icons fit one row on narrow phones. Uses a
  /// LayoutBuilder, so keep it off inside AlertDialog (intrinsic sizing).
  final bool fitOneRow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!fitOneRow) return _wrap(scheme, size);
    return LayoutBuilder(
      builder: (context, c) {
        final fit = c.maxWidth.isFinite
            ? (c.maxWidth - 8 * (icons.length - 1)) / icons.length
            : size;
        return _wrap(scheme, fit < size ? fit : size);
      },
    );
  }

  Widget _wrap(ColorScheme scheme, double size) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in icons)
          Semantics(
            selected: e == selected,
            button: true,
            label: e,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                AppFeedback.selection();
                onSelected(e);
              },
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: e == selected
                      ? scheme.primaryContainer
                      : scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: e == selected
                      ? Border.all(color: scheme.primary, width: 2)
                      : null,
                ),
                child: Text(e, style: TextStyle(fontSize: size * 0.5)),
              ),
            ),
          ),
      ],
    );
  }
}

/// Opens frame 08. Resolves to true when the list was deleted.
Future<bool?> showShoppingListSettings(
  BuildContext context, {
  required ShoppingRepository repo,
  required String fileName,
  required String vaultDescription,
}) {
  return showShoppingOverlay<bool>(
    context,
    child: ShoppingListSettings(
      repo: repo,
      fileName: fileName,
      vaultDescription: vaultDescription,
    ),
  );
}

/// Frame 08: name, icon, category order, storage card, Clear / Delete.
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete list?'),
        content: Text(
          'Delete "${list.title}" and its file ${list.path}? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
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
          return const Center(child: Text('This list no longer exists.'));
        }
        return _buildBody(context, list);
      },
    );
  }

  Widget _buildBody(BuildContext context, ShoppingList list) {
    final scheme = Theme.of(context).colorScheme;
    final all = list.allCategories;
    final visible = _showAll ? all : all.take(_collapsedCount).toList();
    final hidden = all.length - visible.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('List settings'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              const _Label('Name'),
              TextField(
                key: const Key('shopping-settings-name'),
                controller: _name,
                textInputAction: TextInputAction.done,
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
              const _Label(
                'Category order',
                trailing: 'like your walk through the shop',
              ),
              Container(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  padding: const EdgeInsets.symmetric(vertical: 4),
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
                      ListTile(
                        key: ValueKey('cat-${visible[i]}'),
                        dense: true,
                        leading: Text(
                          ShoppingCatalogue.categoryEmoji(visible[i]),
                          style: const TextStyle(fontSize: 18),
                        ),
                        title: Text(
                          ShoppingCatalogue.categoryLabel(visible[i]),
                          style: const TextStyle(fontSize: 16),
                        ),
                        trailing: ReorderableDragStartListener(
                          index: i,
                          child: Icon(Icons.drag_handle, color: scheme.outline),
                        ),
                      ),
                  ],
                ),
              ),
              if (hidden > 0 || _showAll)
                Center(
                  child: TextButton(
                    onPressed: () => setState(() => _showAll = !_showAll),
                    child: Text(
                      _showAll ? 'Show less' : '+ $hidden more',
                      style: TextStyle(color: scheme.outline),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.cloud_done_outlined, color: scheme.primary),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Saved in vault · offline',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            list.path,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Syncs like your tasks (Obsidian Sync, Syncthing)',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: list.bought.isEmpty
                          ? null
                          : () {
                              AppFeedback.light();
                              widget.repo.clearBought(list.fileName);
                            },
                      icon: const Icon(Icons.undo_rounded),
                      label: const Text('Clear bought'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                        side: BorderSide(color: scheme.error),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () => _delete(list),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete list'),
                    ),
                  ),
                ],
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
    final scheme = Theme.of(context).colorScheme;
    final current = widget.current;
    Widget chip(String value, String label) => ChoiceChip(
      label: Text(label),
      selected: _start == value,
      selectedColor: scheme.secondaryContainer,
      onSelected: (_) => setState(() => _start = value),
    );
    return AlertDialog(
      title: const Text('New list'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            TextField(
              key: const Key('shopping-new-list-name'),
              controller: _name,
              autofocus: true,
              onChanged: _onNameChanged,
              onSubmitted: (_) => _create(),
              decoration: InputDecoration(
                labelText: 'Name',
                filled: false,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: scheme.outline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: scheme.primary, width: 2),
                ),
              ),
            ),
            const _Label('Icon'),
            EmojiPickerRow(
              icons: shoppingNewListIcons,
              selected: _icon,
              size: 40,
              onSelected: (e) => setState(() => _icon = e),
            ),
            const _Label('Start with'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                chip('empty', 'Empty'),
                if (current != null) chip('copy', 'Copy “${current.title}”'),
                for (final t in ShoppingCatalogue.templates)
                  chip(t.title, '${t.title} basics'),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _create, child: const Text('Create')),
      ],
    );
  }
}

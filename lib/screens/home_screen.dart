import 'dart:async';

import 'package:flutter/material.dart';
import 'package:todoz/services/vault_repository.dart';

import '../dialogs/create_task_sheet.dart';
import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../services/color_preferences.dart';
import '../services/notification_service.dart';
import '../widgets/stv.dart';
import '../widgets/task_card.dart';
import '../widgets/task_detail_sheet.dart';
import '../widgets/undo_delete.dart';
import 'app_shell.dart';

/// Tasks tab (design frames 05–07, 11–17): header with the mark, category
/// tabs, search, the task rows, the "+ NEW TASK" square and the settings
/// sheets.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repo,
    required this.vaultPath,
    required this.onSwitchVault,
    this.onColorChanged,
    this.bottomNavigationBar,
    this.onSwipePastEnd,
  });

  final VaultRepository? repo;

  /// Left swipe on the last space tab (AppShell: go to Shopping).
  final VoidCallback? onSwipePastEnd;

  /// Bottom tab bar from [AppShell]; replaced by the selection toolbar in
  /// multi-select mode.
  final Widget? bottomNavigationBar;
  final String vaultPath;
  final VoidCallback onSwitchVault;
  final VoidCallback? onColorChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  Timer? _debounce;
  int _tabIndex = 0;

  // Multi-select state
  bool _multiSelectMode = false;
  final _selectedIds = <String>{};

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _enterMultiSelectMode(String todoId) {
    setState(() {
      _multiSelectMode = true;
      _selectedIds.add(todoId);
    });
  }

  void _toggleSelection(String todoId) {
    AppFeedback.selection();
    setState(() {
      if (_selectedIds.contains(todoId)) {
        _selectedIds.remove(todoId);
        if (_selectedIds.isEmpty) {
          _multiSelectMode = false;
        }
      } else {
        _selectedIds.add(todoId);
      }
    });
  }

  void _selectAll(List<Todo> todos) {
    setState(() {
      _multiSelectMode = true;
      _selectedIds
        ..clear()
        ..addAll(todos.map((t) => t.id));
    });
  }

  void _deselectAll() {
    setState(() {
      _selectedIds.clear();
      _multiSelectMode = false;
    });
  }

  /// Complete all selected tasks.
  Future<void> _completeSelected(List<Todo> todos) async {
    if (widget.repo == null) return;
    final selected = todos.where((t) => _selectedIds.contains(t.id)).toList();
    for (final t in selected) {
      if (!t.completed) {
        await widget.repo!.toggle(t);
      }
    }
    _deselectAll();
  }

  /// Delete all selected tasks (with confirmation).
  Future<void> _deleteSelected(List<Todo> todos) async {
    if (widget.repo == null) return;
    final selected = todos.where((t) => _selectedIds.contains(t.id)).toList();
    final ok = await confirmDestructive(
      context,
      title: 'Delete tasks?',
      body: '${selected.length} task(s) will be removed from your vault.',
    );
    if (!ok) return;

    for (final t in selected) {
      await widget.repo!.delete(t);
    }

    if (!mounted) return;
    _deselectAll();
    ScaffoldMessenger.of(context).showSnackBar(stvSnackBar('Deleted ${selected.length} task(s)'));
  }

  void _onTabChanged(int index) {
    if (_tabIndex != index) {
      AppFeedback.selection();
      setState(() => _tabIndex = index);
    }
  }

  void _onSearchChanged(String v) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () {
      if (mounted) setState(() => _query = v);
    });
  }

  /// Todos for the currently selected space, filtered by the search query
  /// and sorted for display.
  List<Todo> _filtered(List<String> spaces) {
    if (spaces.isEmpty) return const [];
    final q = _query.trim().toLowerCase();
    final clampedIndex = _tabIndex.clamp(0, spaces.length - 1);
    final space = spaces[clampedIndex];
    final matches = widget.repo!.todos
        .where((t) => t.space == space)
        .where((t) =>
            q.isEmpty ||
            t.title.toLowerCase().contains(q) ||
            t.body.toLowerCase().contains(q) ||
            t.category.toLowerCase().contains(q))
        .toList();
    matches.sort(Todo.compareForDisplay);
    return matches;
  }

  /// Dismissible.confirmDismiss: true only once the task is deleted, so the
  /// row leaves the tree after the data is gone.
  Future<bool> _confirmDelete(Todo t) async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete task?',
      body: '“${t.title}” will be removed from your vault.',
    );
    if (!ok) return false;
    await widget.repo!.delete(t);
    if (!mounted) return false;
    showUndoDelete(ScaffoldMessenger.of(context), widget.repo!, t);
    return true;
  }

  Widget _header() {
    if (_multiSelectMode && widget.repo != null) {
      return StvHeader(
        leading: StvIconButton(StvGlyph.x, tooltip: 'Exit selection', onPressed: _deselectAll),
        title: '${_selectedIds.length} selected',
        sub: 'of ${widget.repo!.todos.length}',
      );
    }
    return StvHeader(
      title: 'Todoz',
      actions: [
        StvIconButton(StvGlyph.sliders, tooltip: 'Settings', onPressed: _showSettings),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;
    if (repo == null) {
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [_header(), const Expanded(child: StvLoading(label: 'Loading tasks'))],
          ),
        ),
        bottomNavigationBar: widget.bottomNavigationBar,
      );
    }

    return PopScope(
      canPop: !_multiSelectMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _multiSelectMode) {
          _deselectAll();
        }
      },
      child: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final loading = repo.isLoading;
          final spaces = repo.spaces;
          if (spaces.isEmpty) {
            _tabIndex = 0;
          } else if (_tabIndex >= spaces.length) {
            _tabIndex = spaces.length - 1;
          }
          // Empty category / no categories / error carry their own action.
          final spaceHasTasks = spaces.isNotEmpty && repo.todos.any((t) => t.space == spaces[_tabIndex]);
          final showFab = !_multiSelectMode && !loading && spaceHasTasks && repo.lastError == null;
          return Scaffold(
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _header(),
                  Expanded(
                    child: TabEnter(
                      child: loading
                          ? const StvLoading(label: 'Loading tasks')
                          : _TabbedBody(
                              spaces: spaces,
                              tabIndex: _tabIndex,
                              onTabChanged: _onTabChanged,
                              searchCtrl: _searchCtrl,
                              onSearchChanged: _onSearchChanged,
                              query: _query,
                              repo: repo,
                              onRetry: repo.reload,
                              onSwitchVault: widget.onSwitchVault,
                              filtered: _filtered(spaces),
                              onToggle: (todo) => repo.toggle(todo),
                              onDelete: _confirmDelete,
                              onTap: _showTaskDetail,
                              onAdd: _openCreate,
                              onManageCategories: _showManageSpaces,
                              multiSelectMode: _multiSelectMode,
                              selectedIds: _selectedIds,
                              onLongPress: _enterMultiSelectMode,
                              onToggleSelection: _toggleSelection,
                              onSwipePastEnd: widget.onSwipePastEnd,
                            ),
                    ),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: _multiSelectMode
                ? _MultiSelectToolbar(
                    selectedCount: _selectedIds.length,
                    totalCount: repo.todos.length,
                    onSelectAll: () => _selectAll(repo.todos),
                    onDeselectAll: _deselectAll,
                    onCompleteSelected: () => _completeSelected(repo.todos),
                    onDeleteSelected: () => _deleteSelected(repo.todos),
                  )
                : widget.bottomNavigationBar,
            floatingActionButton: showFab
                ? Padding(
                    // 24 dp from the edges, like the design (Scaffold adds 16).
                    padding: const EdgeInsets.only(right: 8, bottom: 8),
                    child: StvFab('New task', onPressed: _openCreate),
                  )
                : null,
          );
        },
      ),
    );
  }

  void _showTaskDetail(Todo todo) {
    if (widget.repo == null) return;
    showTaskDetailSheet(context, widget.repo!, todo);
  }

  void _openCreate() {
    if (widget.repo == null) return;
    AppFeedback.light();
    showCreateTaskSheet(context, widget.repo!);
  }

  void _showSettings() {
    if (widget.repo == null) return;
    showStvSheet<void>(
      context,
      builder: (ctx) => _SettingsSheet(
        repo: widget.repo!,
        vaultPath: widget.vaultPath,
        onManageCategories: () {
          Navigator.pop(ctx);
          _showManageSpaces();
        },
        onThemeColor: () {
          Navigator.pop(ctx);
          _showThemeColor();
        },
        onSwitchVault: () {
          Navigator.pop(ctx);
          Future.microtask(widget.onSwitchVault);
        },
      ),
    );
  }

  void _showManageSpaces() {
    if (widget.repo == null) return;
    showStvSheet<void>(context, builder: (_) => _ManageSpacesSheet(repo: widget.repo!));
  }

  void _showThemeColor() {
    showStvSheet<void>(context, builder: (_) => _ThemeColorSheet(onColorChanged: widget.onColorChanged));
  }
}

/// Category tabs, search and the list. Owns the TabController so it is
/// rebuilt with the right length whenever the spaces change.
class _TabbedBody extends StatefulWidget {
  const _TabbedBody({
    required this.spaces,
    required this.tabIndex,
    required this.onTabChanged,
    required this.searchCtrl,
    required this.onSearchChanged,
    required this.query,
    required this.repo,
    required this.onRetry,
    required this.onSwitchVault,
    required this.filtered,
    required this.onToggle,
    required this.onDelete,
    required this.onTap,
    required this.onAdd,
    required this.onManageCategories,
    required this.multiSelectMode,
    required this.selectedIds,
    required this.onLongPress,
    required this.onToggleSelection,
    this.onSwipePastEnd,
  });

  final List<String> spaces;
  final int tabIndex;
  final ValueChanged<int> onTabChanged;
  final TextEditingController searchCtrl;
  final ValueChanged<String> onSearchChanged;
  final String query;
  final VaultRepository repo;
  final VoidCallback onRetry;
  final VoidCallback onSwitchVault;
  final List<Todo> filtered;
  final ValueChanged<Todo> onToggle;
  final Future<bool> Function(Todo todo) onDelete;
  final ValueChanged<Todo> onTap;
  final VoidCallback onAdd;
  final VoidCallback onManageCategories;
  final bool multiSelectMode;
  final Set<String> selectedIds;
  final ValueChanged<String> onLongPress;
  final ValueChanged<String> onToggleSelection;
  final VoidCallback? onSwipePastEnd;

  @override
  State<_TabbedBody> createState() => _TabbedBodyState();
}

class _TabbedBodyState extends State<_TabbedBody> with TickerProviderStateMixin {
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = _makeController();
  }

  TabController _makeController() {
    final index = widget.spaces.isEmpty ? 0 : widget.tabIndex.clamp(0, widget.spaces.length - 1);
    return TabController(
      length: widget.spaces.length,
      initialIndex: index,
      vsync: this,
      animationDuration: Motion.tab,
    )..addListener(_onTabTick);
  }

  @override
  void didUpdateWidget(covariant _TabbedBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spaces.length != widget.spaces.length) {
      _tabs.dispose();
      _tabs = _makeController();
    } else if (oldWidget.tabIndex != widget.tabIndex) {
      _tabs.index = widget.tabIndex;
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _onTabTick() {
    if (_tabs.indexIsChanging || _tabs.index != widget.tabIndex) {
      widget.onTabChanged(_tabs.index);
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (widget.multiSelectMode) return;
    final dx = details.velocity.pixelsPerSecond.dx;
    final last = widget.spaces.length - 1;
    if (dx > 300 && widget.spaces.isNotEmpty) {
      _tabs.animateTo((_tabs.index - 1).clamp(0, last));
    } else if (dx < -300) {
      if (widget.spaces.isEmpty || _tabs.index >= last) {
        widget.onSwipePastEnd?.call();
      } else {
        _tabs.animateTo(_tabs.index + 1);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final swipeArea = GestureDetector(
      key: const Key('tasks-swipe-area'),
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      child: _buildList(),
    );
    if (widget.spaces.isEmpty) return swipeArea;
    final error = widget.repo.lastError != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SpaceTabs(controller: _tabs, spaces: widget.spaces, repo: widget.repo),
        if (!error) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Stv.x),
            child: _SearchField(
              controller: widget.searchCtrl,
              query: widget.query,
              onChanged: widget.onSearchChanged,
            ),
          ),
          const SizedBox(height: 16),
        ],
        const Seam(),
        Expanded(child: swipeArea),
      ],
    );
  }

  Widget _buildList() {
    final error = widget.repo.lastError;
    if (error != null) {
      return _AccessError(error: error, onRetry: widget.onRetry, onSwitchVault: widget.onSwitchVault);
    }
    if (widget.spaces.isEmpty) {
      return _NoCategories(onManage: widget.onManageCategories);
    }
    final items = widget.filtered;
    final space = widget.spaces[_tabs.index.clamp(0, widget.spaces.length - 1)];
    final inSpace = widget.repo.todos.any((t) => t.space == space);
    if (!inSpace) return _EmptyState(onAdd: widget.onAdd);
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Stv.x),
          child: Text(
            'No tasks match “${widget.query}”.',
            textAlign: TextAlign.center,
            style: Stv.monoStyle(13, color: Stv.grey500),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 104),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return RepaintBoundary(
          child: TaskCard(
            key: ValueKey('card-${item.id}'),
            todo: item,
            onToggle: () => widget.onToggle(item),
            onDelete: (todo) => widget.onDelete(todo),
            onTap: () => widget.onTap(item),
            backend: widget.repo.backend,
            multiSelectMode: widget.multiSelectMode,
            isSelected: widget.selectedIds.contains(item.id),
            onLongPress: () => widget.onLongPress(item.id),
            onToggleSelection: () => widget.onToggleSelection(item.id),
          ),
        );
      },
    );
  }
}

/// Category tabs: caps, count in grey, the active one underlined in the
/// accent (the underline slides between tabs, 200 ms ease-out).
class _SpaceTabs extends StatelessWidget {
  const _SpaceTabs({required this.controller, required this.spaces, required this.repo});

  final TabController controller;
  final List<String> spaces;
  final VaultRepository repo;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final t in repo.todos) {
      counts[t.space] = (counts[t.space] ?? 0) + 1;
    }
    return SizedBox(
      height: 48,
      child: TabBar(
        controller: controller,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        padding: const EdgeInsets.symmetric(horizontal: Stv.x - 14),
        labelPadding: const EdgeInsets.symmetric(horizontal: 14),
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: Stv.accent(context), width: 2),
          borderRadius: BorderRadius.zero,
        ),
        splashFactory: NoSplash.splashFactory,
        tabs: [
          for (final s in spaces)
            Tab(
              height: 48,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(Stv.caps(s)),
                  const SizedBox(width: 6),
                  Text('${counts[s] ?? 0}', style: Stv.monoStyle(13, color: Stv.grey500)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.query, required this.onChanged});

  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: Stv.sansStyle(16),
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: 'Find a task',
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
          prefixIcon: const SizedBox(
            width: 46,
            height: 44,
            child: Center(child: StvIcon(StvGlyph.search, size: 18, color: Stv.grey500)),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 44),
          suffixIcon: query.isEmpty
              ? null
              : StvIconButton(
                  StvGlyph.x,
                  tooltip: 'Clear search',
                  size: 14,
                  color: Stv.grey300,
                  box: 44,
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------- settings

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({
    required this.repo,
    required this.vaultPath,
    required this.onManageCategories,
    required this.onThemeColor,
    required this.onSwitchVault,
  });

  final VaultRepository repo;
  final String vaultPath;
  final VoidCallback onManageCategories;
  final VoidCallback onThemeColor;
  final VoidCallback onSwitchVault;

  @override
  Widget build(BuildContext context) {
    final lists = repo.shopping.lists.length;
    final stats = '${repo.todos.length} tasks · ${repo.spaces.length} categories · '
        '$lists ${lists == 1 ? 'list' : 'lists'}';
    return StvSheetFrame(
      title: 'Settings',
      child: SingleChildScrollView(
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Stv.x, 20, Stv.x, 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: StvIcon(StvGlyph.folder, size: 20, color: Stv.paper),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('Obsidian vault',
                                    style: Stv.sansStyle(17, weight: FontWeight.w600)),
                              ),
                              const StvTag('Connected', glyph: StvGlyph.check),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(vaultPath, style: Stv.monoStyle(12, color: Stv.grey300)),
                          const SizedBox(height: 6),
                          Text(Stv.caps(stats), style: Stv.monoStyle(11, color: Stv.grey500, ls: 4)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Seam(),
              _SettingsRow(
                glyph: StvGlyph.tag,
                label: 'Manage categories',
                meta: '${repo.spaces.length}',
                nav: true,
                onTap: onManageCategories,
              ),
              FutureBuilder<AccentChoice>(
                future: ColorPreferences.getAccent(),
                builder: (context, snap) => _SettingsRow(
                  glyph: StvGlyph.swatch,
                  label: 'Theme color',
                  meta: _accentName(snap.data),
                  nav: true,
                  onTap: onThemeColor,
                ),
              ),
              _SettingsRow(
                glyph: StvGlyph.bell,
                label: 'Test notification',
                meta: 'Sends now',
                onTap: () {
                  NotificationService.showTestNotification();
                  Navigator.pop(context);
                },
              ),
              _SettingsRow(glyph: StvGlyph.swap, label: 'Switch vault', nav: true, onTap: onSwitchVault),
              Padding(
                padding: const EdgeInsets.fromLTRB(Stv.x, 22, Stv.x, 24),
                child: Text('TODOZ · YOUR VAULT IS THE APP', style: Stv.monoStyle(11, color: Stv.grey500, ls: 6)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _accentName(AccentChoice? c) {
    if (c == null) return '';
    return switch (c.mode) {
      AccentMode.paper => 'Paper',
      AccentMode.auto => 'Auto',
      AccentMode.swatch => _ThemeColorSheet.swatches
              .where((s) => s.$2.toARGB32() == c.color!.toARGB32())
              .map((s) => s.$1)
              .firstOrNull ??
          'Custom',
    };
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.glyph,
    required this.label,
    required this.onTap,
    this.meta,
    this.nav = false,
  });

  final StvGlyph glyph;
  final String label;
  final String? meta;
  final bool nav;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      semanticLabel: label,
      child: SizedBox(
        height: 64,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Stv.x),
              child: Row(
                children: [
                  StvIcon(glyph, size: 20, color: Stv.grey300),
                  const SizedBox(width: 14),
                  Expanded(child: Text(label, style: Stv.sansStyle(16))),
                  if (meta != null && meta!.isNotEmpty)
                    Text(Stv.caps(meta!), style: Stv.monoStyle(12, color: Stv.grey500, ls: 6)),
                  if (nav) ...[const SizedBox(width: 12), const LinkMarker(color: Stv.grey300)],
                ],
              ),
            ),
            const Positioned(left: 0, right: 0, bottom: 0, child: Hairline()),
          ],
        ),
      ),
    );
  }
}

class _ManageSpacesSheet extends StatefulWidget {
  const _ManageSpacesSheet({required this.repo});

  final VaultRepository repo;

  @override
  State<_ManageSpacesSheet> createState() => _ManageSpacesSheetState();
}

class _ManageSpacesSheetState extends State<_ManageSpacesSheet> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _addSpace() {
    final name = _ctrl.text.trim();
    if (name.isEmpty) return;
    if (widget.repo.spaces.contains(name)) {
      setState(() => _error = '“$name” already exists.');
      return;
    }
    setState(() => _error = null);
    widget.repo.addSpace(name);
    _ctrl.clear();
  }

  Future<void> _confirmRemove(String space) async {
    final ok = await confirmDestructive(
      context,
      title: 'Remove category?',
      body: '“$space” will be removed. Tasks in this category will remain unchanged.',
      action: 'Remove',
    );
    if (ok && mounted) {
      final removed = widget.repo.removeSpace(space);
      setState(() => _error = removed ? null : 'Cannot remove “$space”, it has tasks assigned.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return StvSheetFrame(
      title: 'Categories',
      meta: 'Drag to sort',
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: bottom),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListenableBuilder(
                listenable: widget.repo,
                builder: (context, _) {
                  final spaces = widget.repo.spaces;
                  final counts = <String, int>{};
                  for (final t in widget.repo.todos) {
                    counts[t.space] = (counts[t.space] ?? 0) + 1;
                  }
                  return ReorderableListView(
                    shrinkWrap: true,
                    buildDefaultDragHandles: false,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    proxyDecorator: (child, _, _) => Material(color: Stv.selected, child: child),
                    onReorderItem: (oldIndex, newIndex) => widget.repo.reorderSpaces(oldIndex, newIndex),
                    children: [
                      for (int i = 0; i < spaces.length; i++)
                        _SpaceRow(
                          key: ValueKey('${spaces[i]}-$i'),
                          index: i,
                          name: spaces[i],
                          count: counts[spaces[i]] ?? 0,
                          onRemove: () => _confirmRemove(spaces[i]),
                        ),
                    ],
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Stv.x, 14, Stv.x, 14),
                child: Text(
                  _error ?? "Categories with tasks can't be removed.",
                  style: Stv.monoStyle(12, color: _error != null ? Stv.signal : Stv.grey500),
                ),
              ),
              const Seam(),
              Padding(
                padding: const EdgeInsets.fromLTRB(Stv.x, 22, Stv.x, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FieldLabel('New category'),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            textCapitalization: TextCapitalization.words,
                            style: Stv.sansStyle(16),
                            decoration: const InputDecoration(hintText: 'Category name'),
                            onSubmitted: (_) => _addSpace(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 96,
                          child: StvButton('Add', kind: StvButtonKind.ghost, expand: true, onPressed: _addSpace),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpaceRow extends StatelessWidget {
  const _SpaceRow({
    super.key,
    required this.index,
    required this.name,
    required this.count,
    required this.onRemove,
  });

  final int index;
  final String name;
  final int count;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: Stack(
        children: [
          Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: const SizedBox(
                  width: Stv.x + 34,
                  height: 60,
                  child: Padding(
                    padding: EdgeInsets.only(left: Stv.x),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: StvIcon(StvGlyph.drag, size: 18, color: Stv.grey500, semanticLabel: 'Drag to sort'),
                    ),
                  ),
                ),
              ),
              Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Stv.sansStyle(16))),
              const SizedBox(width: 12),
              Text(count > 0 ? '$count TASKS' : 'EMPTY', style: Stv.monoStyle(11, color: Stv.grey500, ls: 4)),
              const Spacer(),
              if (count > 0)
                const SizedBox(
                  width: 48,
                  child: Center(child: StvIcon(StvGlyph.lock, size: 16, color: Stv.grey500, semanticLabel: 'Has tasks')),
                )
              else
                StvIconButton(StvGlyph.trash, tooltip: 'Remove', size: 18, color: Stv.signal, onPressed: onRemove),
              const SizedBox(width: Stv.x - 8),
            ],
          ),
          const Positioned(left: 0, right: 0, bottom: 0, child: Hairline()),
        ],
      ),
    );
  }
}

/// Theme color (design frame 17): Auto (device colour) switch + 8 accent
/// swatches. Paper = SteviaSource mono (default).
class _ThemeColorSheet extends StatefulWidget {
  const _ThemeColorSheet({this.onColorChanged});

  final VoidCallback? onColorChanged;

  static const swatches = <(String, Color)>[
    ('Paper', Color(0xFFFFFFFF)),
    ('Violet', Color(0xFF9B60F7)),
    ('Blue', Color(0xFF4D9CF9)),
    ('Amber', Color(0xFFF8CD7A)),
    ('Orange', Color(0xFFFFA940)),
    ('Mint', Color(0xFF5ED3A8)),
    ('Rose', Color(0xFFF27BA6)),
    ('Grey', Color(0xFFA3A3A3)),
  ];

  @override
  State<_ThemeColorSheet> createState() => _ThemeColorSheetState();
}

class _ThemeColorSheetState extends State<_ThemeColorSheet> {
  AccentChoice? _choice;

  @override
  void initState() {
    super.initState();
    ColorPreferences.getAccent().then((c) {
      if (mounted) setState(() => _choice = c);
    });
  }

  Future<void> _pick(AccentChoice c) async {
    AppFeedback.selection();
    setState(() => _choice = c);
    await ColorPreferences.setAccent(c);
    widget.onColorChanged?.call();
  }

  bool _isSelected(int i) {
    final c = _choice;
    if (c == null) return false;
    if (i == 0) return c.mode == AccentMode.paper;
    return c.mode == AccentMode.swatch && c.color!.toARGB32() == _ThemeColorSheet.swatches[i].$2.toARGB32();
  }

  @override
  Widget build(BuildContext context) {
    final auto = _choice?.mode == AccentMode.auto;
    return StvSheetFrame(
      title: 'Theme color',
      child: SingleChildScrollView(
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Tap(
                onTap: () => _pick(auto ? const AccentChoice.paper() : const AccentChoice.auto()),
                semanticLabel: 'Auto (device color)',
                child: SizedBox(
                  height: 68,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Stv.x),
                    child: Row(
                      children: [
                        const StvIcon(StvGlyph.swatch, size: 20, color: Stv.grey300),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Auto (device color)', style: Stv.sansStyle(16)),
                              const SizedBox(height: 4),
                              Text('Use your phone wallpaper color', style: Stv.monoStyle(12, color: Stv.grey500)),
                            ],
                          ),
                        ),
                        _SquareSwitch(on: auto),
                      ],
                    ),
                  ),
                ),
              ),
              const Seam(),
              Padding(
                padding: const EdgeInsets.fromLTRB(Stv.x, 22, Stv.x, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FieldLabel(
                      'Accent',
                      trailing: Text('PAPER = STEVIASOURCE MONO', style: Stv.monoStyle(11, color: Stv.grey500, ls: 6)),
                    ),
                    const SizedBox(height: 4),
                    LayoutBuilder(builder: (context, c) {
                      final sz = (c.maxWidth - 3 * 12) / 4;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          for (var i = 0; i < _ThemeColorSheet.swatches.length; i++)
                            _Swatch(
                              name: _ThemeColorSheet.swatches[i].$1,
                              color: _ThemeColorSheet.swatches[i].$2,
                              size: sz,
                              selected: _isSelected(i),
                              onTap: () => _pick(i == 0
                                  ? const AccentChoice.paper()
                                  : AccentChoice.swatch(_ThemeColorSheet.swatches[i].$2)),
                            ),
                        ],
                      );
                    }),
                    const SizedBox(height: 14),
                    Text(
                      'The accent fills checkboxes, the active tab\nand the primary button. Lines stay grey.',
                      style: Stv.monoStyle(12, color: Stv.grey500, height: 18 / 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SquareSwitch extends StatelessWidget {
  const _SquareSwitch({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final accent = Stv.accent(context);
    return Semantics(
      toggled: on,
      child: AnimatedContainer(
        duration: Motion.press,
        curve: Motion.easeOut,
        width: 44,
        height: 24,
        decoration: BoxDecoration(
          color: on ? accent : Colors.transparent,
          border: Border.all(color: on ? accent : Stv.grey300, width: Stv.outline),
        ),
        child: AnimatedAlign(
          duration: Motion.press,
          curve: Motion.easeOut,
          alignment: on ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.all(3.5),
            child: Container(width: 14, height: 14, color: on ? Stv.onAccent(context) : Stv.grey300),
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.name,
    required this.color,
    required this.size,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final double size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: size,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: size,
                height: size,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  border: Border.all(color: selected ? Stv.paper : Colors.transparent, width: 2),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: color,
                    border: color == Stv.paper ? Border.all(color: Stv.line) : null,
                  ),
                  child: selected
                      ? const Center(child: StvIcon(StvGlyph.check, size: 22, color: Stv.ink, strokeWidth: 2.4))
                      : null,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                Stv.caps(name),
                style: Stv.monoStyle(
                  11,
                  color: selected ? Stv.paper : Stv.grey300,
                  weight: selected ? FontWeight.w700 : FontWeight.w400,
                  ls: 6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------- states

class _AccessError extends StatelessWidget {
  const _AccessError({required this.error, required this.onRetry, required this.onSwitchVault});

  final String error;
  final VoidCallback onRetry;
  final VoidCallback onSwitchVault;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Stv.x),
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: Stv.signal, width: Stv.outline)),
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StvIcon(StvGlyph.lock, size: 28, color: Stv.signal),
              const SizedBox(height: 20),
              const Caps('Vault not reachable', size: 14),
              const SizedBox(height: 12),
              Text(
                'Todoz lost access to the vault folder. Grant access again or pick another folder.',
                style: Stv.sansStyle(15, color: Stv.grey300, height: 22 / 15),
              ),
              const SizedBox(height: 12),
              Text(error, maxLines: 3, overflow: TextOverflow.ellipsis, style: Stv.monoStyle(11, color: Stv.grey500, ls: 4)),
              const SizedBox(height: 20),
              Row(
                children: [
                  StvButton('Retry', onPressed: onRetry),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StvButton('Switch vault', kind: StvButtonKind.ghost, expand: true, onPressed: onSwitchVault),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Stv.x),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TodozMark(size: 96, color: Stv.line),
            const SizedBox(height: 32),
            const Caps('No tasks yet', size: 16),
            const SizedBox(height: 14),
            Text(
              'Add your first task. It becomes a Markdown\nnote in your Obsidian vault.',
              textAlign: TextAlign.center,
              style: Stv.sansStyle(15, color: Stv.grey300, height: 22 / 15),
            ),
            const SizedBox(height: 24),
            SizedBox(width: 180, child: StvButton('New task', glyph: StvGlyph.plus, expand: true, onPressed: onAdd)),
          ],
        ),
      ),
    );
  }
}

class _NoCategories extends StatelessWidget {
  const _NoCategories({required this.onManage});
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Stv.x),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('( 00 )', style: Stv.monoStyle(28, color: Stv.line)),
            const SizedBox(height: 24),
            const Caps('No categories yet', size: 16),
            const SizedBox(height: 14),
            Text(
              'Add a category to start organizing\nyour tasks.',
              textAlign: TextAlign.center,
              style: Stv.sansStyle(15, color: Stv.grey300, height: 22 / 15),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 260,
              child: StvButton('Manage categories', kind: StvButtonKind.ghost, expand: true, onPressed: onManage),
            ),
          ],
        ),
      ),
    );
  }
}

/// Selection toolbar (replaces the tab bar in multi-select mode):
/// "ALL n" / "NONE" · DONE (accent) · red delete square.
class _MultiSelectToolbar extends StatelessWidget {
  const _MultiSelectToolbar({
    required this.selectedCount,
    required this.totalCount,
    required this.onSelectAll,
    required this.onDeselectAll,
    required this.onCompleteSelected,
    required this.onDeleteSelected,
  });

  final int selectedCount;
  final int totalCount;
  final VoidCallback onSelectAll;
  final VoidCallback onDeselectAll;
  final VoidCallback onCompleteSelected;
  final VoidCallback onDeleteSelected;

  @override
  Widget build(BuildContext context) {
    final all = selectedCount >= totalCount;
    final any = selectedCount > 0;
    return Material(
      color: Stv.ink,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Seam(),
            SizedBox(
              height: 72,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Stv.x - 8),
                child: Row(
                  children: [
                    Tap(
                      onTap: all ? onDeselectAll : onSelectAll,
                      semanticLabel: all ? 'Deselect all' : 'Select all',
                      child: SizedBox(
                        height: 48,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StvIcon(all ? StvGlyph.x : StvGlyph.selectAll, size: 18),
                              const SizedBox(width: 10),
                              Caps(all ? 'None' : 'All $totalCount', size: 12, bold: false),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 112,
                      child: StvButton(
                        'Done',
                        key: const Key('complete-selected'),
                        glyph: StvGlyph.check,
                        expand: true,
                        padding: 8,
                        onPressed: any ? onCompleteSelected : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: 'Delete selected',
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: any ? onDeleteSelected : null,
                        child: PressFeedback(
                          enabled: any,
                          child: Container(
                            width: 56,
                            height: 48,
                            decoration: BoxDecoration(
                              border: Border.all(color: any ? Stv.signal : Stv.line, width: Stv.outline),
                            ),
                            child: Center(
                              child: StvIcon(StvGlyph.trash, size: 20, color: any ? Stv.signal : Stv.grey500),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

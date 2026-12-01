import 'dart:async';

import 'package:flutter/material.dart';
import 'package:todoz/services/vault_repository.dart';

import '../dialogs/create_task_sheet.dart';
import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../services/color_preferences.dart';
import '../services/notification_service.dart';
import '../widgets/task_card.dart';
import '../widgets/task_detail_sheet.dart';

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

  /// Top-level NavigationBar from [AppShell]; hidden in multi-select mode.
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
      _selectedIds.clear();
      for (final t in todos) {
        _selectedIds.add(t.id);
      }
    });
  }

  void _deselectAll() {
    setState(() {
      _selectedIds.clear();
      _multiSelectMode = false;
    });
  }

  /// Complete all selected tasks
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

  /// Delete all selected tasks (with confirmation)
  Future<void> _deleteSelected(List<Todo> todos) async {
    if (widget.repo == null) return;
    final selected = todos.where((t) => _selectedIds.contains(t.id)).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete tasks?'),
        content: Text('${selected.length} task(s) will be removed from your vault.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade400,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    for (final t in selected) {
      await widget.repo!.delete(t);
    }

    if (!mounted) return;
    _deselectAll();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted ${selected.length} task(s)'),
      ),
    );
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
      setState(() => _query = v);
    });
  }

  /// Todos for the currently selected space, filtered by the search query
  /// and sorted for display (priority first, then due date/time, open
  /// tasks above completed ones).
  List<Todo> _filtered(List<String> spaces) {
    if (spaces.isEmpty) return const [];
    final q = _query.trim().toLowerCase();
    final clampedIndex = _tabIndex.clamp(0, spaces.length - 1);
    final space = spaces[clampedIndex];
    var todos = widget.repo!.todos
        .where((t) => t.space == space)
        .toList();
    final matches = todos
        .where((t) => q.isEmpty ||
            t.title.toLowerCase().contains(q) ||
            t.body.toLowerCase().contains(q) ||
            t.category.toLowerCase().contains(q))
        .toList();
    matches.sort(Todo.compareForDisplay);
    return matches;
  }

  /// Starts a repeating heartbeat vibration pattern (lub-dub) synced to
  /// the [_HeartPulseAnimation] 1200ms cycle. Returns a [Timer] that can
  /// be cancelled to stop the pulses.
  Timer? _startHeartbeatPulse() {
    AppFeedback.heartbeat();
    return Timer.periodic(const Duration(milliseconds: 1200), (_) {
      AppFeedback.heartbeat();
    });
  }

  /// Called from Dismissible.confirmDismiss — returns true only if the user
  /// confirms deletion, so the Dismissible widget is removed from the tree
  /// after the item is already gone from the repo data.
  Future<bool> _confirmDelete(Todo t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('“${t.title}” will be removed from your vault.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade400,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) {
      return false; // Cancelled — keep the Dismissible in the tree
    }
    await widget.repo!.delete(t);
    if (!mounted) return false;
    // Show undo SnackBar after the item is deleted and the Dismissible is gone
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? snackbarCtrl;
    snackbarCtrl = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted "${t.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            snackbarCtrl?.close();
            if (!mounted) return;
            // Start heartbeat vibration that pulses while restoring
            final heartbeatTimer = _startHeartbeatPulse();
            // Show a heart-beat pulse animation while restoring
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    _HeartPulseAnimation(),
                    const SizedBox(width: 12),
                    const Text('Restoring task...'),
                  ],
                ),
                duration: const Duration(seconds: 5),
              ),
            );
            // Cancel heartbeat after the SnackBar duration so vibration matches the animation
            Future.delayed(const Duration(seconds: 5), () => heartbeatTimer?.cancel());
            // Run restore in the background so the UI stays responsive
            unawaited(
              Future.microtask(() async {
                await widget.repo!.save(t);
                await widget.repo!.reload();
              }),
            );
          },
        ),
      ),
    );
    // Auto-dismiss after 3 seconds so the Undo action is time-limited
    Future.delayed(const Duration(seconds: 3), () {
      snackbarCtrl?.close();
    });
    return true; // Confirm dismiss — remove Dismissible from tree
  }

  @override
  Widget build(BuildContext context) {
    // Repo not yet connected — show a brief loading state
    if (widget.repo == null) {
      return Scaffold(
        appBar: AppBar(
          titleSpacing: 16,
          title: const Text('TODOZ'),
        ),
        body: const Center(
          child: CircularProgressIndicator(),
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
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 16,
          title: const Text('TODOZ'),
          actions: [
            IconButton(
              tooltip: 'Vault & storage',
              onPressed: _showVaultDialog,
              icon: const Icon(Icons.settings_outlined),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: widget.repo!,
            builder: (context, _) {
              // First reload not yet complete — show loading state
              if (widget.repo!.isLoading) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }
              final spaces = widget.repo!.spaces;
              // Clamp index if spaces changed (e.g. removal dropped count)
              if (spaces.isEmpty) {
                _tabIndex = 0;
              } else if (_tabIndex >= spaces.length) {
                _tabIndex = spaces.length - 1;
              }
              final filtered = _filtered(spaces);
              return _TabbedBody(
                spaces: spaces,
                tabIndex: _tabIndex,
                onTabChanged: _onTabChanged,
                searchCtrl: _searchCtrl,
                onSearchChanged: _onSearchChanged,
                query: _query,
                repo: widget.repo!,
                onRetry: widget.repo!.reload,
                onSwitchVault: widget.onSwitchVault,
                filtered: filtered,
                onToggle: (todo) => widget.repo!.toggle(todo),
                onDelete: _confirmDelete,
                onTap: _showTaskDetail,
                onAdd: _openCreate,
                multiSelectMode: _multiSelectMode,
                selectedIds: _selectedIds,
                onLongPress: _enterMultiSelectMode,
                onToggleSelection: _toggleSelection,
                onSwipePastEnd: widget.onSwipePastEnd,
              );
            },
          ),
        ),
        bottomSheet: _multiSelectMode
            ? _MultiSelectToolbar(
                selectedCount: _selectedIds.length,
                totalCount: widget.repo!.todos.length,
                onSelectAll: () => _selectAll(widget.repo!.todos),
                onDeselectAll: _deselectAll,
                onCompleteSelected: () => _completeSelected(widget.repo!.todos),
                onDeleteSelected: () => _deleteSelected(widget.repo!.todos),
              )
            : null,
        bottomNavigationBar:
            _multiSelectMode ? null : widget.bottomNavigationBar,
        floatingActionButton: _multiSelectMode
            ? null
            : FloatingActionButton.extended(
                onPressed: _openCreate,
                elevation: 0,
                icon: const Icon(Icons.add),
                label: const Text(
                  'New task',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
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

  void _showVaultDialog() {
    if (widget.repo == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => _VaultDialog(
        repo: widget.repo!,
        vaultPath: widget.vaultPath,
        onSwitchVault: widget.onSwitchVault,
        onColorChanged: widget.onColorChanged,
      ),
    );
  }
}

/// Owns the TabController so it rebuilds with the correct length whenever
/// the spaces list changes (e.g. after adding or removing a category).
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
  // Multi-select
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
    final index = widget.spaces.isEmpty ? 0 : widget.tabIndex.clamp(0, widget.spaces.length - 1);
    _tabs = TabController(length: widget.spaces.length, initialIndex: index, vsync: this);
    _tabs.addListener(_onTabTick);
  }

  @override
  void didUpdateWidget(covariant _TabbedBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spaces.length != widget.spaces.length) {
      _tabs.dispose();
      final index = widget.spaces.isEmpty ? 0 : widget.tabIndex.clamp(0, widget.spaces.length - 1);
      _tabs = TabController(length: widget.spaces.length, initialIndex: index, vsync: this);
      _tabs.addListener(_onTabTick);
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabBar(
            controller: _tabs,
            tabs: [
              for (final s in widget.spaces) Tab(text: s),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: widget.searchCtrl,
            onChanged: widget.onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Try to find task....',
              prefixIcon: Icon(Icons.search,
                  size: 20, color: scheme.outline),
              suffixIcon: widget.query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        widget.searchCtrl.clear();
                        widget.onSearchChanged('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: GestureDetector(
              key: const Key('tasks-swipe-area'),
              behavior: HitTestBehavior.opaque,
              onHorizontalDragEnd: (details) {
                if (widget.multiSelectMode) return;
                final dx = details.velocity.pixelsPerSecond.dx;
                final last = widget.spaces.length - 1;
                if (dx > 300 && widget.spaces.isNotEmpty) {
                  // Swipe right → previous tab
                  _tabs.animateTo((_tabs.index - 1).clamp(0, last));
                } else if (dx < -300) {
                  if (widget.spaces.isEmpty || _tabs.index >= last) {
                    // Swipe left past the last tab → Shopping
                    widget.onSwipePastEnd?.call();
                  } else {
                    // Swipe left → next tab
                    _tabs.animateTo(_tabs.index + 1);
                  }
                }
              },
              child: _buildList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    final error = widget.repo.lastError;
    if (error != null) {
      return _AccessError(
        error: error,
        onRetry: widget.onRetry,
        onSwitchVault: widget.onSwitchVault,
      );
    }
    if (widget.spaces.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.category_outlined, size: 64, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              'No categories yet',
              style: TextStyle(
                fontSize: 18,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Add a category to start organizing your tasks.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ],
        ),
      );
    }
    final items = widget.filtered;
    final space = widget.spaces[_tabs.index];
    final inSpace = widget.repo.todos.where((t) => t.space == space).isNotEmpty;
    if (inSpace) {
      if (items.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No tasks match "${widget.query}".',
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
          ),
        );
      }
      return ListView.builder(
        padding: EdgeInsets.zero,
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return RepaintBoundary(
            child: TaskCard(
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
    return _EmptyState(onAdd: widget.onAdd);
  }
}

class _VaultDialog extends StatelessWidget {
  const _VaultDialog({
    required this.repo,
    required this.vaultPath,
    required this.onSwitchVault,
    this.onColorChanged,
  });

  final VaultRepository repo;
  final String vaultPath;
  final VoidCallback onSwitchVault;
  final VoidCallback? onColorChanged;

  Future<void> _pickColor(BuildContext ctx) async {
    final Color? picked = await showDialog<Color>(
      context: ctx,
      builder: (c) => _ColorPickerDialog(onColorChanged: onColorChanged),
    );
    if (picked != null) {
      onColorChanged?.call();
    }
  }

  void _showManageSpaces(BuildContext ctx) {
    showDialog<void>(
      context: ctx,
      builder: (dialogCtx) => _ManageSpacesDialog(repo: repo),
    ).then((_) {
      if (ctx.mounted) Navigator.pop(ctx);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.folder_open, color: Theme.of(context).colorScheme.secondary),
          SizedBox(width: 10),
          Expanded(child: Text('Obsidian vault')),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            vaultPath,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Text(
            'Tasks are stored as Markdown notes in the Todoz folder '
            'inside this vault. Edit them in Obsidian, sync the vault to '
            'another device, and TODOZ will pick them up automatically.',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _showManageSpaces(context),
            icon: const Icon(Icons.category_outlined, size: 18),
            label: const Text('Manage categories'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _pickColor(context),
            icon: const Icon(Icons.palette_outlined, size: 18),
            label: const Text('Theme color'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              NotificationService.showTestNotification();
              Navigator.pop(context);
            },
            icon: const Icon(Icons.notifications_active_outlined, size: 18),
            label: const Text('Test notification'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              Future.microtask(onSwitchVault);
            },
            icon: const Icon(Icons.swap_horiz_outlined, size: 18),
            label: const Text('Switch vault'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _ManageSpacesDialog extends StatefulWidget {
  const _ManageSpacesDialog({required this.repo});

  final VaultRepository repo;

  @override
  State<_ManageSpacesDialog> createState() => _ManageSpacesDialogState();
}

class _ManageSpacesDialogState extends State<_ManageSpacesDialog> {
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove category?'),
        content: Text('“$space” will be removed. Tasks in this category will remain unchanged.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade400),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      final removed = widget.repo.removeSpace(space);
      if (!removed && mounted) {
        setState(() => _error = 'Cannot remove “$space” — it has tasks assigned.');
      } else if (mounted) {
        setState(() => _error = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.category, color: Theme.of(context).colorScheme.secondary),
          SizedBox(width: 10),
          Expanded(child: Text('Manage categories')),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.orange, fontSize: 13),
                ),
              ),
            ListenableBuilder(
              listenable: widget.repo,
              builder: (context, _) {
                final spaces = widget.repo.spaces;
                final hasTodos = <String, bool>{
                  for (final s in spaces) s: widget.repo.spaceHasTodos(s),
                };
                return ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  children: [
                    for (int i = 0; i < spaces.length; i++)
                      _SpaceItem(
                        key: ValueKey('${spaces[i]}-$i'),
                        name: spaces[i],
                        hasTodos: hasTodos[spaces[i]] ?? false,
                        onRemove: () => _confirmRemove(spaces[i]),
                      ),
                  ],
                  onReorderItem: (oldIndex, newIndex) {
                    widget.repo.reorderSpaces(oldIndex, newIndex);
                  },
                );
              },
            ),
            const SizedBox(height: 16),
            const Text(
              'Add new category',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'Category name',
                    ),
                    onSubmitted: (_) => _addSpace(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _addSpace,
                  child: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _SpaceItem extends StatelessWidget {
  const _SpaceItem({
    super.key,
    required this.name,
    required this.hasTodos,
    required this.onRemove,
  });

  final String name;
  final bool hasTodos;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            Icons.drag_indicator,
            size: 20,
            color: scheme.outline,
          ),
          const SizedBox(width: 6),
          Icon(
            Icons.folder_outlined,
            size: 18,
            color: hasTodos ? scheme.secondary : scheme.outline,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          if (hasTodos)
            Text(
              'Has tasks',
              style: TextStyle(color: scheme.outline, fontSize: 11),
            ),
          IconButton(
            onPressed: onRemove,
            icon: Icon(Icons.delete_outline, size: 18, color: Colors.red.shade400),
            tooltip: 'Remove',
          ),
        ],
      ),
    );
  }
}

class _AccessError extends StatelessWidget {
  const _AccessError({
    required this.error,
    required this.onRetry,
    required this.onSwitchVault,
  });

  final String error;
  final VoidCallback onRetry;
  final VoidCallback onSwitchVault;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.lock_outline,
                  size: 40, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            Text(
              "Can't read the vault",
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Access to the vault folder was refused or the permission was '
              'revoked. On Android, pick the vault again (Switch vault) to '
              're-grant the folder. ($error)',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.outline, height: 1.5),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: onSwitchVault,
                  child: const Text('Switch vault'),
                ),
              ],
            ),
          ],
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
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.checklist_rounded,
                size: 32,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No tasks yet',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Add your first task — it becomes a Markdown note\nin your '
              'Obsidian vault.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.outline, height: 1.4),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              icon: const Icon(Icons.add),
              label: const Text('New task'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Material You style color picker with preset swatches and an "Auto" option
/// that falls back to the device's dynamic color.
class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({this.onColorChanged});

  final VoidCallback? onColorChanged;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  Color? _selected;

  static const _swatches = <Color>[
    Color(0xFF9B60F7), // Purple (default)
    Color(0xFF6750A4), // Material You purple
    Color(0xFF4D9CF9), // Blue
    Color(0xFF5BB974), // Green
    Color(0xFFFFB74D), // Orange
    Color(0xFFE86A6A), // Red
    Color(0xFFEA80FC), // Pink
    Color(0xFFCCBF95), // Gold
    Color(0xFFB0CCAE), // Sage
    Color(0xFF90CAF9), // Sky
  ];

  @override
  void initState() {
    super.initState();
    ColorPreferences.getSeedColor().then((value) {
      if (value != null) setState(() => _selected = value);
    });
  }

  Future<void> _pick(Color? color) async {
    await ColorPreferences.setSeedColor(color);
    if (mounted) {
      _selected = color;
      widget.onColorChanged?.call();
      Navigator.pop(context, color);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Theme color'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(
              Icons.auto_awesome,
              color: _selected == null ? scheme.primary : scheme.onSurface,
            ),
            title: const Text('Auto (device color)'),
            subtitle: const Text('Use your phone wallpaper color'),
            onTap: () => _pick(null),
            selected: _selected == null,
            selectedTileColor: scheme.primaryContainer,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final c in _swatches)
                GestureDetector(
                  onTap: () => _pick(c),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _selected?.toARGB32() == c.toARGB32()
                            ? scheme.onSurface
                            : scheme.outlineVariant,
                        width: _selected?.toARGB32() == c.toARGB32() ? 3 : 1,
                      ),
                    ),
                    child: _selected?.toARGB32() == c.toARGB32()
                        ? const Icon(Icons.check, color: Colors.white, size: 24)
                        : null,
                  ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// Bottom toolbar shown during multi-select mode with batch action buttons.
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // Selection count
            Text(
              '$selectedCount/$totalCount',
              style: TextStyle(
                color: scheme.onSurface,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 8),
            // Select all / Deselect all
            if (selectedCount < totalCount)
              TextButton(
                onPressed: onSelectAll,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'All',
                  style: TextStyle(color: scheme.primary, fontSize: 13),
                ),
              )
            else if (selectedCount > 0)
              TextButton(
                onPressed: onDeselectAll,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'None',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                ),
              ),
            const Spacer(),
            // Complete selected
            IconButton(
              icon: Icon(Icons.check_circle_outline, color: scheme.primary),
              tooltip: 'Complete selected',
              onPressed: selectedCount > 0 ? onCompleteSelected : null,
            ),
            // Delete selected
            IconButton(
              icon: Icon(Icons.delete_outline, color: Colors.red.shade400),
              tooltip: 'Delete selected',
              onPressed: selectedCount > 0 ? onDeleteSelected : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// A heart icon that pulses like a heartbeat while a task is being restored.
class _HeartPulseAnimation extends StatefulWidget {
  const _HeartPulseAnimation();

  @override
  State<_HeartPulseAnimation> createState() => _HeartPulseAnimationState();
}

class _HeartPulseAnimationState extends State<_HeartPulseAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        double scale;
        if (t < 0.15) {
          scale = 1.0 + 0.35 * _easeOutBack((t / 0.15).clamp(0, 1));
        } else if (t < 0.3) {
          scale = 1.0 + 0.2 * _easeOutBack(((t - 0.15) / 0.15).clamp(0, 1));
        } else {
          scale = 1.0;
        }
        return Transform.scale(
          scale: scale,
          child: Icon(
            Icons.favorite,
            color: scheme.primary,
            size: 22,
          ),
        );
      },
    );
  }

  double _easeOutBack(double t) {
    const c1 = 1.70158;
    const c3 = c1 + 1;
    return 1 + c3 * (t - 1) * (t - 1) * (t - 1) + c1 * (t - 1) * (t - 1);
  }
}

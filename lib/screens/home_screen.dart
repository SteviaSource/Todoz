import 'dart:async'; // Add this import for Timer if not already present
import 'package:flutter/material.dart';
import 'package:todoz/services/vault_repository.dart';

import '../dialogs/create_task_sheet.dart';
import '../models/todo.dart';
import '../theme/app_theme.dart';
import '../widgets/task_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repo,
    required this.vaultPath,
    required this.onSwitchVault,
  });

  final VaultRepository repo;
  final String vaultPath;
  final VoidCallback onSwitchVault;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  Timer? _debounce;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String v) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () {
      setState(() => _query = v);
    });
  }

  List<_Filtered> _filtered() {
    final q = _query.trim().toLowerCase();
    return widget.repo.todos
        .where((t) => q.isEmpty ||
            t.title.toLowerCase().contains(q) ||
            t.body.toLowerCase().contains(q) ||
            t.category.toLowerCase().contains(q))
        .map((t) => _Filtered(todo: t, overdue: _isOverdue(t)))
        .toList()
      ..sort((a, b) {
        if (a.overdue != b.overdue) return a.overdue ? -1 : 1;
        return 0;
      });
  }

  bool _isOverdue(Todo t) {
    final d = t.due;
    if (d == null || t.completed) return false;
    final today = DateTime(DateTime.now().year, DateTime.now().month,
        DateTime.now().day);
    return d.isBefore(today);
  }

  Future<void> _confirmDelete(Todo t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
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
    if (ok == true) {
      await widget.repo.delete(t);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Deleted “${t.title}”'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => widget.repo.save(t),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const Text('Listodo'),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 9),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF101010)),
              ),
              child: const Text(
                'to-do',
                style: TextStyle(
                  color: Color(0xFF101010),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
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
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Search bar with debouncing to prevent UI jank
              TextField(
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Try to find task....',
                  prefixIcon: const Icon(Icons.search,
                      size: 20, color: AppColors.muted),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        ),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListenableBuilder(
                  listenable: widget.repo,
                  builder: (context, _) {
                    final error = widget.repo.lastError;
                    if (error != null) {
                      return _AccessError(
                        error: error,
                        onRetry: widget.repo.reload,
                        onSwitchVault: widget.onSwitchVault,
                      );
                    }
                    final items = _filtered();
                    if (widget.repo.todos.isEmpty) {
                      return _EmptyState(onAdd: _openCreate);
                    }
                    if (items.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'No tasks match “$_query”.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        ),
                      );
                    }
                    // Optimized builder for smooth scrolling and performance
                    return ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return RepaintBoundary(
                          child: TaskCard(
                            todo: item.todo,
                            onToggle: () => widget.repo.toggle(item.todo),
                            onDelete: () => _confirmDelete(item.todo),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        icon: const Icon(Icons.add),
        label: const Text(
          'New task',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  void _openCreate() {
    showCreateTaskSheet(context, widget.repo);
  }

  void _showVaultDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: const Row(
          children: [
            Icon(Icons.folder_open, color: AppColors.accent),
            SizedBox(width: 10),
            Expanded(child: Text('Obsidian vault')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.vaultPath,
              style: const TextStyle(color: AppColors.textSoft, fontSize: 13),
            ),
            const SizedBox(height: 12),
            const Text(
              'Tasks are stored as Markdown notes in the Todoz folder '
              'inside this vault. Edit them in Obsidian, sync the vault to '
              'another device, and Listodo will pick them up automatically.',
              style: TextStyle(color: AppColors.textSoft, height: 1.5),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () {
              Navigator.pop(ctx);
              widget.onSwitchVault();
            },
            child: const Text('Switch vault'),
          ),
        ],
      ),
    );
  }
}

class _Filtered {
  _Filtered({required this.todo, required this.overdue});
  final Todo todo;
  final bool overdue;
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
                color: AppColors.cardHighlight,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_outline,
                  size: 40, color: AppColors.textSoft),
            ),
            const SizedBox(height: 20),
            const Text(
              "Can't read the vault",
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Access to the vault folder was refused or the permission was '
              'revoked. On Android, pick the vault again (Switch vault) to '
              're-grant the folder. ($error)',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, height: 1.5),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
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
                color: AppColors.cardHighlight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.checklist_rounded,
                size: 40,
                color: AppColors.textSoft,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'No tasks yet',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Add your first task — it becomes a Markdown note\nin your '
              'Obsidian vault.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, height: 1.5),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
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

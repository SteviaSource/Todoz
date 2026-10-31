import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/todo.dart';
import '../theme/app_theme.dart';

/// One task row, styled after the design's task_list cards.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.todo,
    required this.onToggle,
    required this.onDelete,
  });

  final Todo todo;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  static String _dueLabel(DateTime d, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(d.year, d.month, d.day);
    final diff = due.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    if (diff < 0) return '${-diff}d overdue';
    return DateFormat('MMM d').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isToday = todo.due != null &&
        DateTime.now().year == todo.due!.year &&
        DateTime.now().month == todo.due!.month &&
        DateTime.now().day == todo.due!.day;

    return Dismissible(
      key: ValueKey('todo-${todo.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: const Color(0x33FF5959),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.redAccent),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: todo.completed
              ? AppColors.card
              : AppColors.cardHighlight,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: onToggle,
              icon: todo.completed
                  ? const Icon(Icons.check_circle,
                      color: AppColors.primary, size: 24)
                  : Icon(Icons.radio_button_unchecked,
                      color: AppColors.muted, size: 24),
              visualDensity: VisualDensity.compact,
              tooltip: todo.completed ? 'Mark as not done' : 'Mark as done',
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    todo.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: todo.completed ? AppColors.muted : AppColors.text,
                      decoration:
                          todo.completed ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (todo.body.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      todo.body.trim().split('\n').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSoft,
                      ),
                    ),
                  ],
                  if (todo.due != null || todo.category.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (todo.due != null)
                          _chip(
                            label: _dueLabel(todo.due!, now),
                            hot: isToday ||
                                (todo.due!
                                            .isBefore(DateTime(
                                                now.year, now.month, now.day)) &&
                                        !todo.completed),
                          ),
                        if (todo.category.isNotEmpty) _chip(label: todo.category),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip({required String label, bool hot = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 10),
      decoration: BoxDecoration(
        color: hot ? AppColors.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hot ? AppColors.accent : AppColors.border,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: hot ? const Color(0xFF101010) : AppColors.textSoft,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../theme/app_theme.dart';
import 'task_badges.dart';

/// One task row, styled after the design's task_list cards.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.todo,
    required this.onToggle,
    required this.onDelete,
    required this.onTap,
  });

  final Todo todo;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isToday = todo.due != null &&
        DateTime(now.year, now.month, now.day) ==
            DateTime(todo.due!.year, todo.due!.month, todo.due!.day);

    return Dismissible(
      key: ValueKey('todo-${todo.id}'),
      direction: DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          AppFeedback.medium();
          onToggle();
          return false; // Don't remove from tree, just toggle completed
        } else {
          return true; // Let onDelete handle confirmation / removal
        }
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.endToStart) {
          onDelete();
        }
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(
          todo.completed ? Icons.radio_button_unchecked : Icons.check_circle,
          color: Colors.white,
          size: 24,
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: const Color(0x33FF5959),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.redAccent),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: todo.completed ? AppColors.card : AppColors.cardHighlight,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: () {
                  AppFeedback.medium();
                  onToggle();
                },
                icon: todo.completed
                    ? const Icon(Icons.check_circle,
                        color: AppColors.primary, size: 24)
                    : const Icon(Icons.radio_button_unchecked,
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
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (todo.due != null)
                          TaskDueChip(
                            todo: todo,
                            now: now,
                            hot: isToday ||
                                (todo.due!.isBefore(
                                        DateTime(now.year, now.month, now.day)) &&
                                    !todo.completed),
                          ),
                        if (todo.category.isNotEmpty)
                          TaskInfoChip(label: todo.category),
                        TaskPriorityBadge(priority: todo.priority),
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

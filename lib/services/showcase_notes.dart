import 'dart:convert';

import '../models/todo.dart';

/// Showcase notes created on first setup to demonstrate app features.
///
/// These are written once when the user connects a vault for the first time.
class ShowcaseNotes {
  ShowcaseNotes._();

  /// Embedded TODOZ-branded image for the Files & Links showcase task.
  static const String showcaseImageName = 'TODOZ.png';

  /// Tiny placeholder PNG bytes (50x50, black).
  static List<int> get showcaseImageBytes => base64Decode(_showcaseImageB64);

  static const String _showcaseImageB64 =
      'iVBORw0KGgoAAAANSUhEUgAAADIAAAAyCAIAAACRXR/mAAAAHklEQVR4nO3BMQEAAADCoPVPbQhfoAAAAAAAAAD4DR1+AAEKUu82AAAAAElFTkSuQmCC';

  /// Returns a list of todos that showcase the app's key features.
  static List<Todo> generate() {
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 2));
    final yesterdayWithTime = DateTime(yesterday.year, yesterday.month, yesterday.day, 14, 30);
    final tomorrow = now.add(const Duration(days: 1));
    final tomorrowWithTime = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 10, 0);

    return [
      // 1. Welcome — HIGH priority
      Todo(
        id: Todo.newId(),
        title: '👋 Welcome to TODOZ!',
        body: '''This is your personal task manager. Every task is stored as a **Markdown note** in your vault folder, so you can edit them anywhere — even in Obsidian.

Swipe through these tasks to learn the features, then delete them when you're ready.

## Quick Tour
- **Swipe** right to complete, left to delete
- **Long press** for multi-select mode
- **Tap** any task for details
- **Settings** → manage categories and theme color''',
        priority: TodoPriority.high,
        space: 'Private',
        created: now,
        updated: now,
      ),
      // 2. Actually overdue task — due 2 days ago, HIGH priority
      Todo(
        id: Todo.newId(),
        title: '⚠️ This task is overdue',
        body: '''This task demonstrates the **overdue indicator**.

Notice the **red shimmer** animation sweeping across this card, the **OVERDUE badge**, and the red-tinted background.

Overdue status is **auto-detected** — you don't need to manually mark tasks. Completed tasks never show overdue indicators.

Set a reminder next time to avoid missing deadlines! 🔔''',
        priority: TodoPriority.high,
        space: 'Private',
        due: yesterdayWithTime,
        created: yesterday.subtract(const Duration(days: 3)),
        updated: yesterday,
      ),
      // 3. Reminders — MEDIUM priority, future due date with reminders
      Todo(
        id: Todo.newId(),
        title: '🔔 Task Reminders',
        body: '''Set reminders to get notified **before** a task is due.

## How It Works
1. Set a **due date and time**
2. Add reminder offsets: **15m**, **30m**, **1h**, **2h**, or custom
3. You can set **multiple reminders** per task

This task has reminders set for **15 minutes** and **1 hour** before the due time.

Reminders only work with a **specific time** — date-only won't fire.''',
        priority: TodoPriority.medium,
        space: 'Private',
        due: tomorrowWithTime,
        reminders: [15, 60],
        created: now,
        updated: now,
      ),
      // 4. Markdown & code blocks — LOW priority
      Todo(
        id: Todo.newId(),
        title: '📝 Markdown & Code Blocks',
        body: '''Write rich notes with **Markdown** formatting.

## Formatting
- **Bold**, *italic*, and `inline code`
- Fenced code blocks with syntax highlighting
- Bullet and numbered lists

```bash
# Start a service
sudo systemctl start nginx

# Check status
systemctl status nginx
```

```python
def greet(name):
    print(f"Hello, {name}!")

greet("World")
```

Tap a code block to view it fullscreen or copy it.''',
        priority: TodoPriority.low,
        space: 'Private',
        created: now,
        updated: now,
      ),
      // 5. Files & Links — TODAY priority
      Todo(
        id: Todo.newId(),
        title: '📎 Files & Links',
        body: '''Attach files and paste URLs directly into your tasks.

## File Attachments
Tap the **paperclip icon** (📎) in task details to attach images, PDFs, or documents. Images show inline previews with fullscreen zoom.

## Link Previews
Paste URLs in your notes — they become clickable cards with favicons:

https://flutter.dev
https://github.com

Links are deduplicated and trailing punctuation is stripped automatically.

Files sync across devices when you use the same vault folder.''',
        priority: TodoPriority.today,
        space: 'Private',
        created: now,
        updated: now,
      ),
      // 6. Categories & Gestures — no priority badge
      Todo(
        id: Todo.newId(),
        title: '📂 Categories & Gestures',
        body: '''Organize tasks and navigate with gestures.

## Categories
Create spaces like **Work**, **Shopping**, **Health** via Settings → Manage categories. Swipe left/right on the task list to switch between them.

## Gestures
- **Swipe right** → Complete ✓
- **Swipe left** → Delete (with confirmation) 🗑️
- **Long press** → Multi-select mode
- **Swipe list** → Switch categories

You'll feel **haptic feedback** when swiping far enough.

## Multi-Select
Long press any task, then batch complete or delete multiple tasks at once.''',
        priority: TodoPriority.none,
        space: 'Private',
        created: now,
        updated: now,
      ),
    ];
  }
}

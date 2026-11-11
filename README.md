# TODOZ

[![Build & Release](https://github.com/SteviaSource/Todoz/actions/workflows/release.yml/badge.svg)](https://github.com/SteviaSource/Todoz/actions/workflows/release.yml)
[![GitHub release](https://img.shields.io/github/v/release/SteviaSource/Todoz?include_prereleases&label=latest%20build&style=flat-square)](https://github.com/SteviaSource/Todoz/releases/tag/latest-build)

**Your todos, as plain Markdown — inside your Obsidian vault.**

TODOZ is a personal Flutter todo app with no database and no server. Every task is a `.md` note with YAML frontmatter stored in `<vault>/Todoz/todos/`. Point it at your vault on any device — *the vault is the app*.

---

## 📥 Download

Get the latest build for your platform:

* 🤖 **[Android APK](https://github.com/SteviaSource/Todoz/releases/download/latest-build/app-release.apk)** (or **[App Bundle](https://github.com/SteviaSource/Todoz/releases/download/latest-build/app-release.aab)**)
* 🐧 **[Linux x64](https://github.com/SteviaSource/Todoz/releases/download/latest-build/todoz-linux-x64.zip)**
* 🍎 **[macOS](https://github.com/SteviaSource/Todoz/releases/download/latest-build/todoz-macos.zip)**
* 📱 **[iOS (Unsigned)](https://github.com/SteviaSource/Todoz/releases/download/latest-build/todoz-ios-unsigned.zip)**

---

## ✨ Features

- 🗂️ **Vault picker** — choose your Obsidian vault; the app auto-creates `Todoz/todos/`.
- 📝 **Plain Markdown** — every todo is a real file with YAML frontmatter + body.
- 🏷️ **Manageable categories** — add or remove categories (spaces); removing a category with assigned tasks is blocked.
- 📖 **Markdown notes** — task descriptions support syntax-highlighted code blocks with copy and fullscreen viewing.
- ✏️ **Fullscreen notes editor** — display and edit modes with formatting toolbar (bold, italic, code, lists) and undo support.
- 📎 **File attachments** — attach files to tasks with inline image previews, fullscreen image viewer (pinch-to-zoom), delete, and open-in-app.
- 🔗 **Link previews** — URLs in notes display as clickable cards with favicons above the Notes section.
- 📱 **Fullscreen task preview** — swipe up on any task detail to expand to full-width view.
- 👀 **Attachment badges** — task cards show Link, PDF, and Image badges next to priority.
- 🔄 **Swipe gestures** — swipe left/right on tasks to delete/complete (20% threshold), swipe to switch category tabs.
- 🎵 **Haptic feedback** — strong vibration on task completion and deletion, triggered at swipe threshold.
- ↩️ **Undo delete** — 3-second toast with heartbeat animation and matching vibration while restoring from disk.
- ☑️ **Multi-select** — long-press any task to enter selection mode; batch complete or delete from the toolbar.
- 🎨 **Dynamic color (Material You)** — UI adapts to your phone's wallpaper color; override with a preset swatch in Settings.
- 🌙 **Night mode** — dark theme only, fully integrated with Material 3 dynamic color.
- 🔔 **Task reminders** — configurable notification offsets (15m, 30m, 1h, 2h, custom) before due time; multiple reminders per task.
- ⏰ **Overdue indicators** — red shimmer animation, red-tinted background, and auto-assigned OVERDUE badge for past-due tasks.
- 📋 **Copy notes** — copy raw markdown text to clipboard from task details.
- 🎬 **Entrance animation** — heartbeat pulse animation on first setup with matching haptic feedback.
- 📚 **Showcase notes** — 6 tutorial tasks on first setup demonstrating all app features.
- ⚡ **Fast boot** — home screen appears instantly while todos load in the background.
- 📱 **GrapheneOS-friendly** — uses Android Storage Access Framework (SAF); no "All files access" required.
- 🔁 **Live sync** — file watching + polling pick up edits made in Obsidian or via git.

---

## 📄 File Format

```markdown
---
id: k3x9qm
title: Buy milk
category: Home
due: 2026-11-01T10:00:00.000
completed: false
created: 2026-10-31T17:40:00.000
updated: 2026-10-31T18:02:11.000
reminders: 15,30
---
Whole milk, not the expensive one.

```

---

## 🚀 Quick Start

```bash
flutter pub get
flutter run            # desktop or device

```

1. **Choose vault folder** → select your Obsidian vault.
2. Grant folder access (Android system picker).
3. **Open TODOZ** → manage your tasks.

---

## 🏗️ Architecture

```
┌────────────┐     reads/writes     ┌──────────────────────────────┐
│  TODOZ   │ ◄──────────────────► │  <vault>/Todoz/todos/*.md    │
└────────────┘                      └──────────────────────────────┘
   desktop: dart:io                       ▲
   Android: SAF (persistable URI)         │
                                          │
                                   Obsidian / git / any editor

```

| Component | File | Role |
| --- | --- | --- |
| Gate | `lib/main.dart` | Persists vault choice & initial route |
| Model | `lib/models/todo.dart` | `Todo` ↔ Markdown/YAML frontmatter |
| Backend | `lib/services/vault_backend.dart` | `LocalVaultBackend` / `SafVaultBackend` |
| Repository | `lib/services/vault_repository.dart` | State, CRUD, sync loop, & space management |
| Haptic feedback | `lib/services/app_feedback.dart` | Vibration triggers: heartbeat, wompWomp, heavy/medium impact |
| Color prefs | `lib/services/color_preferences.dart` | Persist user's theme seed color choice |
| Notifications | `lib/services/notification_service.dart` | Reminder scheduling by due date minus offset |
| Showcase notes | `lib/services/showcase_notes.dart` | First-setup tutorial tasks with varied priorities and embedded image |
| Theme | `lib/theme/app_theme.dart` | Material 3 dark theme with dynamic color support |
| Home screen | `lib/screens/home_screen.dart` | Task list, search, multi-select, tabs, swipe-to-switch categories |
| Task edit | `lib/dialogs/create_task_sheet.dart` | Fullscreen page: dropdowns, markdown preview, attachments |
| Notes editor | `lib/dialogs/notes_editor_dialog.dart` | Fullscreen editor with formatting toolbar & undo |
| Task card | `lib/widgets/task_card.dart` | Swipe-to-complete/delete, haptic feedback, multi-select, overdue shimmer, attachment count badges |
| Task badges | `lib/widgets/task_badges.dart` | Priority (with OVERDUE), due date, reminder, and attachment count badges |
| Task detail | `lib/widgets/task_detail_sheet.dart` | Bottom sheet + fullscreen dialog (swipe-up) |
| Markdown | `lib/widgets/markdown_body.dart` | Code block highlighting, copy, & fullscreen |
| Link preview | `lib/widgets/link_preview.dart` | URL extraction, clickable cards with favicons |
| Attachments | `lib/widgets/attachment_widget.dart` | Image thumbnails, fullscreen viewer, delete, open in app |
| Android | `VaultFilesPlugin.kt` | SAF file ops over method channel |

---

## 🧪 Development

```bash
flutter analyze        # must stay clean
flutter test           # widget & unit tests
flutter build apk      # Android release

```

*See [AGENTS.md](AGENTS.md) for architectural invariants, performance rules, and SAF guidelines.*
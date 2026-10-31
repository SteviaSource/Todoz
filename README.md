# Listodo

**Your todos, as plain Markdown — inside your Obsidian vault.**

Listodo is a personal Flutter todo app with no database and no server. Every
task is a `.md` note with YAML frontmatter, stored in a `Todoz/` folder inside
your Obsidian vault. Point it at the same vault on another device and the same
tasks appear — because *the vault is the app*.

## ✨ Features

- 🗂️ **Vault picker** — choose your Obsidian vault once; the app detects `.obsidian` and creates its `Todoz/todos/` folder
- 📝 **Markdown as backend** — every todo is a real note: `title`, `category`, `due`, `completed`, timestamps, plus free-form Markdown body
- 🔁 **Live sync** — directory watching + polling pick up edits made in Obsidian, on another device, or via git
- 📱 **GrapheneOS-friendly** — Android access goes through the Storage Access Framework (no "All files access" permission needed)
- 🌙 **Night mode** — dark theme extracted from the original design, purple + amber on deep purple-black

## 📄 A todo is a file

```markdown
---
id: k3x9qm
title: Buy milk
category: Home
due: 2026-11-01
completed: false
created: 2026-10-31T17:40:00.000
updated: 2026-10-31T18:02:11.000
---
Whole milk, not the expensive one.
```

Edit it in Obsidian, delete it, move it to another device — Listodo follows
the file, never the other way around.

## 🚀 Getting started

```bash
flutter pub get
flutter run            # any desktop platform, or your device
```

First launch:

1. **Choose vault folder** → pick your Obsidian vault
2. Grant folder access (Android system picker, permission persists)
3. **Open Listodo** → create, complete and delete tasks

## 🏗️ Architecture

| Layer | File | Role |
| --- | --- | --- |
| Gate | `lib/main.dart` | Persists the vault choice, boots the right screen |
| Model | `lib/models/todo.dart` | `Todo` ↔ Markdown/YAML frontmatter |
| Backend | `lib/services/vault_backend.dart` | `LocalVaultBackend` (dart:io) / `SafVaultBackend` (Android SAF) |
| Repository | `lib/services/vault_repository.dart` | CRUD + change watching + polling fallback |
| UI | `lib/screens/`, `lib/widgets/`, `lib/dialogs/` | Vault picker, list, task card, create sheet |
| Android | `android/.../VaultFilesPlugin.kt` | SAF list/read/write/delete over `content://` URIs |

```
┌────────────┐     reads/writes     ┌──────────────────────────────┐
│  Listodo   │ ◄──────────────────► │  <vault>/Todoz/todos/*.md    │
└────────────┘                      └──────────────────────────────┘
   desktop: dart:io                       ▲
   Android: SAF (persistable URI)         │
                                          │
                                   Obsidian / git / any editor
```

## 🧪 Development

```bash
flutter analyze        # must stay clean
flutter test           # model, repository, and app-flow tests
flutter build apk      # Android release
```

> **Note:** widget tests must pump with explicit durations — the
> repository runs a 2-second polling timer, so `pumpAndSettle` never settles.

## 📜 Project notes

- Personal MVP: vault picker + todo list only
- No third-party storage/permission dependencies (intentional)
- See [AGENTS.md](AGENTS.md) for architecture invariants and hard-won
  constraints (GrapheneOS, SAF, SDK pins)

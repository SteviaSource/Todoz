<p align="center">
  <img src="docs/readme/icon.svg" width="88" alt="Todoz app icon">
</p>

<h1 align="center">Todoz</h1>

<p align="center">
  <b>Tasks and shopping lists as plain Markdown, right inside your Obsidian vault.</b><br>
  No account, no server, no database. The vault is the app.
</p>

<p align="center">
  <a href="https://github.com/SteviaSource/Todoz/actions/workflows/dart.yml"><img src="https://github.com/SteviaSource/Todoz/actions/workflows/dart.yml/badge.svg" alt="Build &amp; Release"></a>
  <a href="https://github.com/SteviaSource/Todoz/releases/tag/latest-build"><img src="https://img.shields.io/github/v/release/SteviaSource/Todoz?include_prereleases&amp;label=latest%20build&amp;style=flat-square" alt="Latest build"></a>
  <img src="https://img.shields.io/badge/Flutter-Dart-02569B?style=flat-square&amp;logo=flutter&amp;logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/Android%20·%20iOS%20·%20Linux%20·%20macOS-555?style=flat-square" alt="Platforms">
</p>

<p align="center">
  <img src="docs/readme/screens.png" alt="Todoz screens: task list, task details, shopping list, catalogue and list settings" width="100%">
</p>

## Download

The latest build published by GitHub Actions (the release is only updated when every platform job of a `main` run succeeds):

| Platform | File |
| --- | --- |
| 🤖 Android | [APK](https://github.com/SteviaSource/Todoz/releases/download/latest-build/app-release.apk) · [App Bundle](https://github.com/SteviaSource/Todoz/releases/download/latest-build/app-release.aab) |
| 🐧 Linux x64 | [todoz-linux-x64.zip](https://github.com/SteviaSource/Todoz/releases/download/latest-build/todoz-linux-x64.zip) |
| 🍎 macOS | [todoz-macos.zip](https://github.com/SteviaSource/Todoz/releases/download/latest-build/todoz-macos.zip) |
| 📱 iOS (unsigned) | [todoz-ios-unsigned.zip](https://github.com/SteviaSource/Todoz/releases/download/latest-build/todoz-ios-unsigned.zip) |

## Features

- **📝 Plain Markdown.** Every task is a `.md` file with YAML frontmatter. Read and edit it in Obsidian, git or any editor.
- **🛒 Shopping lists.** Item tiles grouped by category, a built-in German catalogue (search by name or tag, e.g. "vegan"), tap to buy and tap again to put it back. Several lists, swipe between them.
- **🔁 Live sync.** Changes from Obsidian, git or another device show up without a restart.
- **🔔 Reminders.** Several per task (15 min to 2 h before, or custom); dated tasks notify at the due time by default. Overdue tasks are marked red.
- **📎 Rich notes.** Markdown with code blocks, link previews, and attachments with a fullscreen image viewer.
- **👆 Swipe and undo.** Swipe a task to complete or delete it with haptic feedback, undo within 3 s, long-press to select several. Swipe the list to move between categories, Tasks and Shopping.
- **🎨 SteviaSource dark.** Monochrome dark design with Hack and Fira Sans. The accent is white by default, or taken from your wallpaper (Auto), or a swatch you choose.
- **🔒 Privacy-friendly.** On Android it uses the Storage Access Framework, so it never asks for "All files access" (works well on GrapheneOS).

## How it works

Pick your vault once. Todoz then reads and writes plain files inside it:

```
<vault>/Todoz/
├── todos/          one .md file per task
├── einkauf/        one .md file per shopping list
└── attachments/    files attached to tasks
```

<table>
<tr>
<th>A task</th>
<th>A shopping list</th>
</tr>
<tr>
<td>

```markdown
---
id: k3x9qm
title: Buy milk
category: ""
priority: medium
space: Home
due: 2026-11-01T10:00:00.000
reminders: 15,30
completed: false
created: 2026-10-30T18:12:04.000
updated: 2026-10-30T18:12:04.000
---
Whole milk, not the expensive one.
```

</td>
<td>

```markdown
---
title: Zuhause
icon: 🏠
order: [Obst & Gemüse, Milch & Käse]
---
## Obst & Gemüse
- [ ] 🍎 Äpfel · 1 kg
  > die kleinen am Strauch
## Zuletzt gekauft
- [x] Brot
```

</td>
</tr>
</table>

`space` is the category tab the task appears under (default `Private`); `priority` is `none`, `low`, `medium`, `high` or `today`.

Parsing is forgiving: hand-edited files with odd spacing, other bullet styles or unknown keys still load, and unknown content is written back unchanged.

## Getting started

```bash
flutter pub get
flutter run        # desktop or a connected device
```

1. On **Connect your vault**, tap **Choose vault folder** and select your Obsidian vault.
2. On Android, allow access to that folder in the system picker.
3. Done. Six example tasks walk you through the features.

## Development

```bash
flutter analyze    # must stay clean
flutter test       # unit and widget tests
flutter test tool/screenshots/screens_test.dart   # renders every screen to build/screenshots/
```

Requires Flutter 3.47 (Dart ^3.13). Release builds: `flutter build apk --release`, `flutter build linux --release`, `flutter build macos --release`, `flutter build ios --release --no-codesign`.

Every push to `main` runs the tests and then builds Android, Linux, macOS and iOS ([workflow](.github/workflows/dart.yml)).

> **Known issue:** the Linux build needs `linux/data/com.listodo.todoz.desktop`, `com.listodo.todoz.png` and `linux/data/icons/`, which are not committed yet. Until they are, `flutter build linux` and the Linux CI job fail, so the release above is not refreshed.

| Where | What |
| --- | --- |
| `lib/models/` | `Todo` and `ShoppingList` ⇄ Markdown with frontmatter |
| `lib/services/` | Vault backends (`dart:io` on desktop, SAF on Android), repository and sync, reminders |
| `lib/screens/`, `lib/dialogs/`, `lib/widgets/` | Task list, shopping tab, sheets and dialogs, task cards, SteviaSource components (`widgets/stv.dart`) |
| `lib/theme/` | `Stv` design tokens, text styles, motion, accent theme |
| `assets/fonts/` | Hack and Fira Sans, with their licences |
| `tool/screenshots/` | Screenshot harness for design comparison |
| `android/…/VaultFilesPlugin.kt` | SAF file access over a method channel |

See [AGENTS.md](AGENTS.md) for architecture rules, performance notes and SAF guidelines.

## Licence

No licence file has been added to the repository yet. The bundled fonts keep their own licences: Hack (MIT / Bitstream Vera) and Fira Sans (SIL OFL), see `assets/fonts/`.

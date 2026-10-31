# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this project is

**Listodo** (`todoz`) — a personal Flutter todo app. The backend is **not a
database**: every todo is a Markdown note with YAML frontmatter stored in
`<vault>/Todoz/todos/` inside the user's **Obsidian vault**. Selecting the
same vault on another device loads the same todos. There is no server.

- Flutter 3.47.x, Dart, Material 3 dark theme only (night-mode design).
- Design source: `~/Downloads/todo-night-mode.figcraft`; palette lives in
  `lib/theme/app_theme.dart` (`AppColors` — do not introduce a new palette).

## Commands

```bash
flutter analyze              # must stay clean
flutter test                 # 3 suites; see "Known issues"
flutter run -d 45211FDAS0066J   # Pixel 9 Pro XL, runs GrapheneOS
flutter build apk --debug
```

## Architecture

```
lib/
  main.dart                        # ListodoApp + VaultGate (prefs key 'vault_path')
  models/todo.dart                 # Todo model, Markdown<->YAML frontmatter, parse/serialize
  services/vault_backend.dart      # VaultBackend interface + Local/SAF implementations + VaultRef
  services/vault_repository.dart   # ChangeNotifier: list/create/save/toggle/delete + sync loop
  screens/vault_selection_screen.dart
  screens/home_screen.dart         # list, search, error state, vault dialog
  dialogs/create_task_sheet.dart   # title/notes/category/due
  widgets/task_card.dart
  theme/app_theme.dart             # appTheme() + AppColors
android/app/src/main/kotlin/com/listodo/todoz/
  VaultFilesPlugin.kt              # SAF file ops over method channel "listodo/vault"
  MainActivity.kt                  # forwards onActivityResult to the plugin
test/
  todo_markdown_test.dart
  vault_repository_test.dart
  app_flow_test.dart
```

Key invariants:

- `VaultGate` invariant: whenever the stored vault is non-null, the
  repository is connected and ready.
- `VaultRepository` talks **only** to a `VaultBackend` (never dart:io
  directly). `connect(vaultRef)` picks the backend: `content://` URI →
  `SafVaultBackend`, plain path → `LocalVaultBackend`.
- Sync = `Directory.watch()` where available **+ a 2 s polling snapshot**
  (name+mtime list) that always runs. Polling is what keeps it working on
  Android/GrapheneOS.
- The stored vault value goes through `VaultRef.encode/tryDecode`
  (`path:` prefix for local; `content://` URIs are self-describing; legacy
  plain paths are still readable).

## Hard constraints (learned the hard way)

- **The user's phone runs GrapheneOS.** It has no
  "All files access" screen, so `MANAGE_EXTERNAL_STORAGE` is a dead end.
  Android vault access **must** go through SAF
  (`ACTION_OPEN_DOCUMENT_TREE` + persistable URI permission). Do not
  reintroduce `permission_handler` or any all-files-access flow.
- `permission_handler_android` requires compileSdk 37 while the project
  builds against SDK 36 → keep it out of `pubspec.yaml`.
- `file_picker` 13.x API: use static `FilePicker.getDirectoryPath(...)`,
  not `FilePicker.platform`.
- Kotlin: `FlutterPlugin` imports from
  `io.flutter.embedding.engine.plugins`; `MethodCall`/`MethodChannel` from
  `io.flutter.plugin.common`. `DocumentsContract.createDocument` returns
  `Uri?` — always null-check.
- `VaultRepository.reload` builds a fresh `<Todo>[]` before sorting —
  sorting the `const []` default crashed the app on boot.
- Widget tests must pump with explicit durations — the repository's 2 s
  poll timer means `pumpAndSettle` never settles.

## Known issues (accepted for now)

- `flutter test`: `app_flow_test.dart` "boots straight to the todo list"
  still fails on finder timing (0 of "Seeded task").
- Android: tapping "Choose vault folder" can crash with
  `IllegalStateException: Reply already submitted` in
  `VaultFilesPlugin.handleOpenResult` (the SAF picker result is delivered
  after the method-channel reply was already consumed). Deferred — do not
  spend time on it unless asked.

## Style

- Keep the MVP small: vault picker + todo list. The figcraft design has 16
  more screens; they are **out of scope** until asked.
- Match existing naming: `repo`/`vaultPath`/`onSwitchVault` on `HomeScreen`,
  `AppColors.*` for every color, `appTheme()` for the theme.
- User's real vault: `~/Documents/Home` (contains `.obsidian`). Seeded test
  notes live in `~/Documents/Home/Todoz/todos/`.

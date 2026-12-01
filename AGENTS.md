# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this project is

**TODOZ** (`todoz`) — a personal Flutter todo app. The backend is **not a
database**: every todo is a Markdown note with YAML frontmatter stored in
`<vault>/Todoz/todos/` inside the user's **Obsidian vault**. Selecting the
same vault on another device loads the same todos. There is no server.
The app has two top-level tabs (bottom `NavigationBar`): **Tasks** and
**Shopping** (Bring!-style shopping lists, one Markdown file per list in
`<vault>/Todoz/einkauf/`).

- Flutter 3.47.x, Dart, Material 3 dark theme only (night-mode design).
- **Dynamic color (Material You):** the app uses the device's wallpaper-derived
  color by default via `dynamic_color` package. User can override with a preset
  swatch in Settings → Theme color. Stored in prefs key `theme_seed_color`.
- Shopping design source: `~/Documents/FigCraft/Todoz/` (`SPEC.md`, frames
  `png/01–14`, `B1` components/tokens/Markdown). English UI; German catalogue
  items and category headings (they are file content).
- Design source: `~/Downloads/todo-night-mode.figcraft`; `AppColors` in
  `lib/theme/app_theme.dart` are the **fallback** palette when dynamic color
  is unavailable and no user override is set.

## Commands

```bash
flutter analyze              # must stay clean
flutter test                 # all suites green
flutter run -d 45211FDAS0066J   # Pixel 9 Pro XL, runs GrapheneOS
flutter build apk --debug
flutter build apk --release

```

## Rules for AI agents (hard rules)

* **No git commit/push.** AI models must not run `git commit`, `git push`,
or any other mutating git operation. Staging is allowed only when the user
asks; committing and pushing is done by the user.
* **Run checks after every change:** after each code change, run
`flutter analyze` (must stay clean — zero issues) and `flutter test`
(all suites must pass) before considering the change done.
* **Test coverage for crucial dart files:** every important dart file must be covered by
tests.
* **Keep AGENTS.md current:** when a feature is done, or when the relevant
parts (architecture, commands, constraints, known issues) change, update
this file in the same change.

## Flutter hot reload (official rule, Dart MCP server)

Whenever you edit or modify any `.dart` file under `lib/` in this project:

1. **When to skip**:
   - Only trigger for edits under `lib/`. Do not trigger when modifying files in other directories (e.g. `test/**`, `integration_test/**`, `benchmark/**`, `test_driver/**`, `example/**`).
   - Do not trigger when changes only affect comments, docstrings, or whitespace.
2. **Discover & connect**: use the Dart MCP server (`list_running_apps` / `vm_service` / `dtd`) to find the active running app.
3. **Trigger**:
   - `hot_reload` immediately after changes to UI widgets (including `build` methods of stateful widgets) or simple methods.
   - `hot_restart` if fundamental logic, state initialization (`initState`), global/static state, or `main()` was modified.

## Architecture

```
lib/
  main.dart                        # TodozApp + VaultGate + dynamic color init (prefs key 'vault_path')
  models/todo.dart                 # Todo model, Markdown<->YAML frontmatter, parse/serialize
  models/shopping_list.dart        # ShoppingList/ShoppingItem + forgiving Markdown parser/serializer + pure name-based ops
  models/shopping_catalogue.dart   # Built-in German catalogue (emoji, category, specs, aliases, tags e.g. vegan), categories incl. Vegan, templates, "Milch 2L" spec parsing, search
  services/app_feedback.dart       # AppFeedback: haptic feedback (heartbeat, wompWomp, heavy/medium impact)
  services/color_preferences.dart  # ColorPreferences: persist user's theme seed color choice
  services/notification_service.dart # Reminder notifications: schedule/cancel by due date (default at-due offset 0 when no offsets set; overdue fires immediately)
  services/vault_backend.dart      # VaultBackend interface + Local/SAF implementations + VaultRef + attachment ops
  services/showcase_notes.dart     # First-setup tutorial tasks: 6 showcase notes demonstrating app features
  services/vault_repository.dart   # ChangeNotifier: list/create/save/toggle/delete + sync loop + space management + reminder scheduling; owns `shopping`; `forBackend()` for widget tests
  services/shopping_repository.dart # ChangeNotifier for Todoz/einkauf: load/poll/watch, list CRUD, item ops with re-read+merge writes
  screens/vault_selection_screen.dart # Vault picker + entrance animation (heartbeat, first setup only)
  screens/app_shell.dart           # NavigationBar (Tasks · Shopping) + IndexedStack; passes the bar to each tab's Scaffold; swipe Tasks ↔ Shopping
  screens/home_screen.dart         # list, search, multi-select, error state, vault dialog, category management, swipe-to-switch tabs (past the last → Shopping)
  screens/shopping_screen.dart     # Shopping tab: list switcher title, category grids, silent buy/re-add, always-open recently bought, compact all done, swipe between lists, first use
  dialogs/create_task_sheet.dart   # Fullscreen task edit page: dropdown selects, markdown preview, pending attachments
  dialogs/shopping_add_overlay.dart # Add overlay: recently bought + catalogue (empty query) / suggestions + Enter / comma quick-add
  dialogs/shopping_sheets.dart     # Overlay frame, item edit sheet, list switcher, list settings, new-list dialog
  widgets/shopping_tile.dart       # ItemTile (open/bought/catalogue on/off + 180 ms pressed flash: check on open, plus on bought), CategoryHeader, EmojiSquare
  widgets/shopping_illustration.dart # CustomPaint bag (first use / all done), ColorScheme roles only
  widgets/task_card.dart           # Dismissible card: horizontal swipe (20% threshold), haptic feedback, multi-select mode
  widgets/task_badges.dart         # Priority, due date, and attachment type badges (Link, PDF, Image)
  widgets/task_detail_sheet.dart   # Task preview bottom sheet + fullscreen dialog (swipe-up to expand)
  widgets/markdown_body.dart       # Markdown renderer with syntax-highlighted code blocks (copy + fullscreen)
  widgets/link_preview.dart        # URL extraction and clickable link cards with favicons
  widgets/attachment_widget.dart   # Attachment cards: inline image previews, delete, open-in-app, fullscreen image viewer
  theme/app_theme.dart             # appTheme(seedColor) + AppColors fallback palette
android/app/src/main/kotlin/com/listodo/todoz/
  VaultFilesPlugin.kt              # SAF file ops over method channel "listodo/vault" (copyFile, listAttachments, readAttachment, openFile, deleteAttachment)
  MainActivity.kt                  # forwards onActivityResult to the plugin
test/
  support/fake_vault_backend.dart # in-memory VaultBackend (no dart:io) for repository + widget tests
  app_feedback_test.dart
  app_flow_test.dart
  app_shell_swipe_test.dart        # swipe Tasks tabs ↔ Shopping lists, card swipes win
  home_screen_test.dart
  notification_service_test.dart
  shopping_catalogue_test.dart
  shopping_list_markdown_test.dart
  shopping_repository_test.dart
  shopping_screen_test.dart
  task_badges_test.dart
  task_card_test.dart
  todo_markdown_test.dart
  vault_backend_test.dart
  vault_repository_test.dart

```

Key invariants:

* `VaultGate` invariant: whenever the stored vault is non-null, the
repository is connected and ready. **Fast boot:** `_boot()` sets `_vaultPath`
before awaiting `VaultRepository.connect()`, so the home screen appears
immediately. The repo connects asynchronously in the background, and the
home screen shows a loading indicator until the first `reload()` completes.
* `VaultRepository.connect()` returns immediately via `unawaited(repo.reload())` —
the home screen appears instantly, and todos load in the background.
* **Showcase notes:** On first vault setup, `showcase_notes.dart` creates 6 tutorial
tasks (welcome, overdue demo, reminders, markdown, files & links, categories).
* `VaultRepository` talks **only** to a `VaultBackend` (never dart:io
directly). `connect(vaultRef)` picks the backend: `content://` URI →
`SafVaultBackend`, plain path → `LocalVaultBackend`.
* **Spaces (categories)** are user-manageable — not hardcoded. `VaultRepository` provides
`addSpace()`, `removeSpace()` (blocks if space has assigned todos), and `spaceHasTodos()`.
`reload()` discovers spaces from todos on disk via `_discoverSpaces()` so user-added
categories appear automatically. Default space is `{'Private'}` for fresh vaults.
* Sync = `Directory.watch()` where available **+ a 15 s polling snapshot**
(name+mtime list) that runs safely with re-entry guards. Polling keeps it working on
Android/GrapheneOS without choking the platform thread.
* The stored vault value goes through `VaultRef.encode/tryDecode`
(`path:` prefix for local; `content://` URIs are self-describing; legacy
plain paths are still readable).
* GrapheneOS **does** ship the SAF picker (the built-in Files app,
`com.android.documentsui`); it must stay enabled. Without it, no app on
the device can resolve `OPEN_DOCUMENT_TREE`.

* **Shopping lists** live in `<vault>/Todoz/einkauf/<slug>.md` (slug: lowercase,
  umlauts → ae/oe/ue/ss). Format: frontmatter `title`, `icon`, optional
  `order: [..]` (category order); `## <Kategorie>` headings with `- [ ] [emoji] Name · spec`
  items and optional indented `  > note` lines; `## Zuletzt gekauft` with `- [x]` items,
  newest first, capped at 30. A bought item whose category the catalogue wouldn't
  know keeps it as an Obsidian comment `- [x] Dübel %%Baumarkt%%`. Renaming a list
  only changes `title:`; the file name stays.
* **Hand-edited list files** must keep parsing: missing frontmatter (title from file
  name), CRLF, `*`/`+` bullets, bullets without checkbox, items above any heading
  (→ catalogue category, else Sonstiges), `- [x]` under a category (→ bought),
  `- [ ]` under "Zuletzt gekauft" (→ open). Unknown headings stay their own category;
  unknown frontmatter keys and free text are written back. Known category headings are
  normalised (`## 🥕 obst & gemüse` → `## Obst & Gemüse`); sections are written in
  `order:` / catalogue order.
* **`ShoppingRepository` writes never clobber:** every mutation is a pure, name-based
  `ShoppingList → ShoppingList` op. It's applied optimistically (+ `notifyListeners()`),
  then inside a per-file write queue the file is **re-read**, the op re-applied to the
  fresh content, and the result written. Reloads are deferred while writes are pending
  (no flicker back). It's owned by `VaultRepository` (`repo.shopping`), polled from the
  same 15 s loop (`shopping.pollOnce()`), plus its own debounced (1000 ms) folder watch.
* **Generic vault folder ops on `VaultBackend`:** `ensureFolder`, `listFolder` (`.md`
  only, hidden files skipped), `readFile`, `readFilesBulk` (SAF: one `readAll` call),
  `writeFile` (Local: atomic temp-file + rename), `deleteFile`, `watchFolder`. SAF maps
  them onto the existing `ensureDir`/`listDir`/`read`/`readAll`/`write`/`delete`
  channel methods (no Kotlin changes); `listFolder` treats "folder not found" as empty.
* **Top-level navigation:** `AppShell` = `NavigationBar` (height 80) + `IndexedStack`.
  The bar is passed into each tab's own `Scaffold.bottomNavigationBar` (HomeScreen hides
  it in multi-select mode). Selected list is stored in prefs key `shopping_selected_list`.
* **Swipe navigation (Tasks ↔ Shopping):** the Tasks list area is a
  `GestureDetector(onHorizontalDragEnd, opaque)` with the 300 px/s fling threshold; a left
  fling on the **last** space tab (or with no spaces) calls `HomeScreen.onSwipePastEnd`
  → AppShell shows Shopping. `ShoppingScreen` wraps every body (loading, first use, list)
  in the same kind of detector (`Key('shopping-swipe-area')`): left/right flings move to
  the next/previous list (order of `repo.lists`, persisted like a switcher pick), a right
  fling on the first list calls `onSwipeBack` → Tasks (its tab index is kept by the
  IndexedStack). Shopping has no TabController. Inner horizontal drags (task card
  `Dismissible`) still win the gesture arena — don't wrap the cards' parent in anything
  that claims horizontal drags earlier. No swipe in multi-select mode.
* **Shopping is silent:** no SnackBars when buying an item, re-adding one or adding from
  the overlay (owner feedback). Tile flash + haptics are the feedback; save failures show
  as `repo.lastError` text above the list.
* **Recently bought** is always expanded (no toggle) and uses the same grid/tile size as
  open items; tapping a bought tile flashes a plus and puts it straight back on the list.
  When the list has no open items but has history, a compact "All done!" banner
  (`Key('shopping-all-done')`) sits at the top with Recently bought right below; the big
  illustration is only for a list that was never used. The add overlay (empty query)
  shows Recently bought tiles above the catalogue (`Key('shopping-add-recent')`).
* **Catalogue tags:** `CatalogueItem.tags` (e.g. `ShoppingCatalogue.veganTag`); a query
  that prefixes a tag (≥ 3 chars) scores `scoreTag` (65, below name hits), so "vegan"
  lists all vegan items. The overlay searches with `limit: 40` and shows up to 30 extra
  matches. Category `Vegan` 🌱 holds meat/dairy substitutes; plant milks/yoghurts stay in
  Milch & Käse, pulses/seeds in Vorrat, Gyoza/vegane Gyoza/Edamame in Tiefkühl.
* **Shopping UI rules:** ColorScheme roles only (see SPEC token table); tiles use
  `ShoppingTile.gridDelegate` (maxCrossAxisExtent 136 → 3 columns). Overlays use
  `showShoppingOverlay` (same 20 px / pill / swipe-down pattern; `fullHeight: false`
  for content-height sheets). Don't put a `LayoutBuilder` inside an `AlertDialog`
  (intrinsic sizing throws) — `EmojiPickerRow(fitOneRow: true)` is for the settings
  overlay only. Calls into the repository from `dispose()` must be deferred
  (`Future(() => …)`), the tree is locked there.

## Performance & Concurrency Rules (Critical for UI Smoothness)

* **Parallel File Loading:** Never loop sequentially through file reads (`for (...) { await backend.readTodo(...) }`) in `VaultRepository.reload()`. Always batch and parallelize file reading using `Future.wait(entries.map(...))`. Sequential SAF calls lock up the Android platform binder thread during typing/keyboard animations.
* **Debouncing:**
* Search/filter text inputs in `HomeScreen` *must* be debounced (e.g., 150ms `Timer`) to prevent synchronous `.where()/.map()/.sort()` execution on every single keystroke.
* Incoming file change streams (`backend.changes`) *must* be debounced (e.g., 1000ms) to prevent self-triggered reload loops.


* **Polling Intervals:** Background vault polling intervals must be set to a safe interval (15 seconds minimum) to avoid high-frequency platform-thread contention.
* **UI List Optimization:** Always use `ListView.builder` for dynamic lists (never static children loops), and wrap list items in `RepaintBoundary` alongside `const` constructors on `TaskCard` to prevent global widget tree rebuild jank.

## Hard constraints (learned the hard way)

* **The user's phone runs GrapheneOS.** It has no
"All files access" screen, so `MANAGE_EXTERNAL_STORAGE` is a dead end.
Android vault access **must** go through SAF
(`ACTION_OPEN_DOCUMENT_TREE` + persistable URI permission). Do not
reintroduce `permission_handler` or any all-files-access flow.
* `permission_handler_android` requires compileSdk 37 while the project
builds against SDK 36 → keep it out of `pubspec.yaml`.
* SAF picker intent: do **not** add `CATEGORY_OPENABLE` to
`ACTION_OPEN_DOCUMENT_TREE`. GrapheneOS's DocumentsUI
(`com.android.documentsui.picker.PickActivity`) doesn't declare that
category, so adding it makes intent resolution fail with "No activity
found to handle intent" (verified on the Pixel 9 Pro XL).
* `file_picker` 13.x API: use static methods (`FilePicker.getDirectoryPath(...)`,
`FilePicker.pickFiles()`) — never `FilePicker.platform`. `pickFiles()` returns
`List<PlatformFile>` directly (not `FilePickerResult?`).
* **File attachments** are stored in `<vault>/Todoz/attachments/<todo_id>/<filename>`.
`VaultBackend` provides `writeAttachment()`, `listAttachments()`, `readAttachment()`,
`openAttachment()`, and `deleteAttachment()`. Attachments display as clickable cards with
file-type icons, inline image thumbnails (150px), and fullscreen image preview with pinch-to-zoom.
Users can delete attachments (with confirmation) and open them in the system's default app.
Attachment type badges (Link, PDF, Image) appear on task cards next to priority.
Pending attachments are supported when creating new tasks (stored in memory until task is saved).
* SAF picker outcome is **pushed** to Dart on the `listodo/vault_result`
channel (`openVaultResult`, `{uri: String?}`); `SafVaultBackend.pick()`
awaits a completer. A `MethodChannel.Result` is one-shot — never store
one and reply from `onActivityResult`: Android can deliver the result
after the reply was already closed (or twice), and replying again
crashes with `IllegalStateException: Reply already submitted`.
`openVault` therefore replies immediately (`true`) and the plugin
guards double-launch with `pickerInFlight`.
* **Kotlin Method Channels:** Avoid generic bracket syntax corruption in Kotlin (`List>`) when passing structured data back to Flutter. Use explicit Java collections (`ArrayList<HashMap<String, Any>>`) for return types in `VaultFilesPlugin.kt`.
* Kotlin: `FlutterPlugin` imports from
`io.flutter.embedding.engine.plugins`; `MethodCall`/`MethodChannel` from
`io.flutter.plugin.common`. `DocumentsContract.createDocument` returns
`Uri?` — always null-check.
* `VaultRepository.reload` builds a fresh `<Todo>[]` before sorting —
sorting the `const []` default crashed the app on boot.
* Widget tests must pump with explicit durations — the repository's poll timer means `pumpAndSettle` never settles.
* **Dynamic tab count:** When a `TabController` length depends on runtime data (e.g., user-managed spaces),
do not create the controller in `initState`. Instead, use a child `StatefulWidget` that owns
its own `TabController` with the correct length, and use `TickerProviderStateMixin` (not
`SingleTickerProviderStateMixin`) so `didUpdateWidget` can dispose and recreate the controller
when the tab count changes.
* **Markdown rendering:** The `markdown` package (7.x) is used with `flutter_highlight` for
syntax-highlighted code blocks. The atom-one-dark theme matches Obsidian's dark mode.
* **Full-screen overlay design:** All full-screen overlays (task edit, task detail, notes editor,
code block viewer, image preview) use `showDialog` with rounded top corners (`ClipRRect`, 20px),
a drag handle indicator pill, and swipe-down-to-close (`GestureDetector.onVerticalDragEnd`,
velocity > 300 px/s). Use `showDialog` (not `fullscreenDialog: true`) so rounded corners render
against the backdrop. The drag handle must use `Align(alignment: Alignment.center)` (not `Center`)
to center properly inside `Column(crossAxisAlignment: stretch)`.
* **ScaffoldMessenger for undo toasts:** When showing a SnackBar after popping a dialog, capture
`ScaffoldMessenger.of(Navigator.of(context, rootNavigator: true).context)` **before** the `await`
async gap — the widget's `context` is detached after `Navigator.pop()`. Add
`// ignore: use_build_context_synchronously` since `ScaffoldMessenger` is a stable InheritedWidget.
* **Dismissible swipe thresholds:** Task cards use `dismissThresholds: {startToEnd: 0.2, endToStart: 0.2}`
(20% of card width) for responsive swipe-to-complete and swipe-to-delete. Haptic feedback fires in
`onUpdate` when `details.reached && !details.previousReached` for immediate tactile response.
* **`VaultRepository.delete()` must call `notifyListeners()`** after removing from `_todos` so the UI
updates immediately. Without it, the home screen only refreshes on the next poll cycle (~15s).
* **URL launcher on Android 11+:** Add `<intent><action android:name="android.intent.action.VIEW"/><data
android:scheme="https"/></intent>` to the manifest's `<queries>` block, otherwise `canLaunchUrl`
returns false and links fail to open.
* **`didUpdateWidget` on TaskCard:** When Flutter reuses a `TaskCard` with a different todo (e.g.,
switching category tabs), clear cached state (like `_badgeTypes`) and reload for the new todo.
* **Create task sheet keyboard handling:** Use `resizeToAvoidBottomInset: true` (default) so the
Scaffold resizes its body — the `Expanded` scroll view shrinks and the save button stays pinned
above the keyboard. For full-screen dialogs, use `showDialog` without `fullscreenDialog: true`
with a `ClipRRect` wrapper for rounded corners.
* **Dynamic color migration:** All structural colors in widgets must use
`Theme.of(context).colorScheme` roles, not hardcoded `AppColors`. `AppColors` is only the fallback
palette for `ColorScheme.fromSeed()` when no dynamic color is available and no user override is set.
Priority badge colors in `todo.dart` are semantic (urgency), not structural.
* **Multi-select mode:** Triggered by long-press on any task card. Shows a bottom toolbar with
selection count, select all/deselect all, batch complete, and batch delete. In multi-select mode,
task cards use a selection checkbox instead of the toggle checkbox, and swipe actions are disabled
(no `Dismissible`). The floating action button is hidden. Exiting multi-select (deselect all)
restores normal mode.
* **Overdue tasks:** Tasks with a past due date show a red shimmer animation (2s sweep cycle),
a red-tinted background, and an auto-assigned "OVERDUE" badge (replacing the priority label).
Completed overdue tasks show no highlight. The shimmer overlay uses `IgnorePointer` so taps
pass through to the `InkWell` below.
* **Reminder notifications:** Tasks can have multiple reminder offsets (minutes before due).
`NotificationService` schedules separate notifications for each offset at `due - offset`.
Tasks with a due date notify when the time/date is reached: with no explicit offsets they
default to a single at-due-time reminder (offset 0, via `Todo.effectiveReminders`);
user-configured offsets take precedence. When the due moment has already passed (overdue)
the reminder fires immediately instead of being dropped. On app startup,
`NotificationService.rescheduleAll()` re-registers all reminders (Android discards pending
alarms when the process is killed). Uses `exactAllowWhileIdle` alarm mode for GrapheneOS
compatibility. Reminders require a specific due date/time (undated tasks never notify).
On Android, native `zonedSchedule()` provides exact alarms. On Linux (and Web), where
`zonedSchedule()` is not supported, a background poll timer checks every 30 seconds for
due reminders and fires immediate `show()` notifications — accurate to within ~30 seconds.
The `_pendingReminders` list tracks pending reminders; `cancel()` removes entries, and
`rescheduleAll()` clears and repopulates the list. Immediate notifications (`show()`)
work on all platforms.
* **Dismissible confirmDismiss pattern:** Move async delete confirmation into `confirmDismiss`
and return its boolean result — don't return `true` immediately then do async work in `onDismissed`.
This prevents "A dismissed Dismissible widget is still part of the tree" crashes when `repo.delete()`
triggers `notifyListeners()` during the async gap.
* **Undo delete with heartbeat:** The undo delete SnackBar shows a heart pulse animation with
matching heartbeat vibration (lub-dub pattern, 1200ms cycle). The restore runs in the background
via `Future.microtask` so the UI stays responsive. The SnackBar auto-dismisses after 3 seconds;
the heartbeat vibration timer is cancelled after 5 seconds to match the animation duration.
* **`copyWith` in Todo model:** Every field must use the `?? this.field` pattern (e.g.,
`due: due ?? this.due`) so that `save()` calling `copyWith(updated: DateTime.now())` doesn't
wipe fields that weren't explicitly passed.
* **Entrance animation:** On first setup only, a heartbeat animation plays (~4s) with
lub-dub scale pattern, ripple rings, and matching haptic feedback. Uses
`MaterialPageRoute(fullscreenDialog: true)`. The `_safeDispose()` pattern prevents
double-dispose crashes. Animation waits for `connectFuture` so showcase notes are
created while the animation plays.
* **Home screen loading state:** `HomeScreen` accepts nullable `repo` parameter. When
repo is null or `isLoading` is true, shows `CircularProgressIndicator`. The loading
check must be inside `ListenableBuilder` so it rebuilds when `notifyListeners()` fires.
* **`vault_repository_test.dart` — `waitForReload()` helper:** Since `connect()` returns
immediately, tests that need todos loaded must use `waitForReload()` which waits for
the first `notifyListeners()` callback via a `Completer`.

## Known issues (accepted for now)

* None — `flutter test` passes in full (14 test files, 135 tests).
* `flutter build linux` needs `linux/data/com.listodo.todoz.{desktop,png}` and
  `linux/data/icons/`, which `linux/CMakeLists.txt` installs but which are **not
  committed** (they only exist in the owner's checkout) — fresh clones/worktrees fail
  the Linux build until they're added.
* Shopping: no voice input (the mic in the design is optional and needs a speech
  package).
* `markdown` package dependency: `markdown: ^7.3.0` in `pubspec.yaml`.
* `dynamic_color` package: `dynamic_color: ^1.7.0` in `pubspec.yaml`.
* `url_launcher` package: `url_launcher: ^6.3.1` in `pubspec.yaml` (for link previews).
* `file_picker` package: `file_picker: ^13.3.0` in `pubspec.yaml` (for file attachments).
* `flutter_local_notifications` package: used for reminder notifications.
* **Theme color:** `appTheme()` accepts an optional `seedColor` parameter. The
  `DynamicColorBuilder` in `main.dart` provides the device's dynamic color;
  `ColorPreferences` stores the user's override. Structural colors in widgets
  should use `Theme.of(context).colorScheme` roles, not hardcoded `AppColors`.
* **App icon:** Source is `App Icon.svg` — black rounded square with white checkmark and
  subtle purple glow. Regenerated for all platforms (Android, iOS, macOS, Web, Windows)
  using `rsvg-convert`.

## App icon

* Source of truth: `App Icon.svg` (repo root). Rasterized to Android legacy
  mipmaps (`mipmap-*/ic_launcher.png`) and iOS `AppIcon.appiconset` PNGs
  (via ImageMagick + rsvg-convert). `flutter_launcher_icons` is not used.

## Style

* Keep the MVP small: vault picker + todo list. The figcraft design has 16
more screens; they are **out of scope** until asked.
* Match existing naming: `repo`/`vaultPath`/`onSwitchVault` on `HomeScreen`,
`AppColors.*` for every color, `appTheme()` for the theme.
* User's real vault: `~/Documents/Home` (contains `.obsidian`). Seeded test
notes live in `~/Documents/Home/Todoz/todos/`.

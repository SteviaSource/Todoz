# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this project is

**TODOZ** (`todoz`) — a personal Flutter todo app. The backend is **not a
database**: every todo is a Markdown note with YAML frontmatter stored in
`<vault>/Todoz/todos/` inside the user's **Obsidian vault**. Selecting the
same vault on another device loads the same todos. There is no server.
The app has two top-level tabs (bottom `StvTabBar`, "01 TASKS · 02 SHOPPING"): **Tasks** and
**Shopping** (Bring!-style shopping lists, one Markdown file per list in
`<vault>/Todoz/einkauf/`).

- Flutter 3.47.x, Dart, Material 3 dark theme only.
- **Look: "SteviaSource dark"** (design source of truth:
  `~/Documents/FigCraft/Todoz_SteviaSource.figcraft`, PNG exports in
  `~/Documents/FigCraft/Todoz_SteviaSource-export/`, exact values in the artcraft
  builder `~/.orca/bots/artcraft/scripts/todoz_ss/tzss_*.py`, read only). Tokens live in
  `lib/theme/stv.dart` (`Stv`: ink #0A0A0A, sheet #0F0F0F, raised #151515, selected
  #1F1F1F, hair #262626 1 px between rows, line #4A4A4A 2 px seams, grey-500/300, paper,
  signal red #FF5C5C for overdue + destructive, plus the TODAY priority colour). Hack (caps labels, meta, dates,
  counts) + Fira Sans (titles, body) are bundled in `assets/fonts/`. Square shapes (pill
  tags only), white square = the one primary action, inversion = selected, `( → )` only
  where a row opens another screen, priority = 3 cells / inverted TODAY tag.
- **Accent (Settings → Theme color):** default **Paper** (mono white); **Auto** = device
  wallpaper colour via `dynamic_color`; or a preset swatch. The accent replaces paper on
  checkboxes, the active tab and primary buttons (`colorScheme.primary`). Prefs:
  `theme_seed_color` (int, swatch) and `theme_accent_auto` (bool); neither = Paper.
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
  main.dart                        # TodozApp + VaultGate + accent (AccentChoice) init (prefs key 'vault_path'); SplashScreen while booting
  models/todo.dart                 # Todo model, Markdown<->YAML frontmatter, parse/serialize
  models/shopping_list.dart        # ShoppingList/ShoppingItem + forgiving Markdown parser/serializer + pure name-based ops
  models/shopping_catalogue.dart   # Built-in German catalogue (emoji, category, specs, aliases, tags e.g. vegan), categories incl. Vegan, templates, "Milch 2L" spec parsing, search
  services/app_feedback.dart       # AppFeedback: haptic feedback (heartbeat, wompWomp, heavy/medium impact)
  services/color_preferences.dart  # AccentChoice (paper/auto/swatch) + ColorPreferences persistence
  services/notification_service.dart # Reminder notifications: schedule/cancel by due date (default at-due offset 0 when no offsets set; overdue fires immediately)
  services/vault_backend.dart      # VaultBackend interface + Local/SAF implementations + VaultRef + attachment ops
  services/showcase_notes.dart     # First-setup tutorial tasks: 6 showcase notes demonstrating app features
  services/vault_repository.dart   # ChangeNotifier: list/create/save/toggle/delete + sync loop + space management + reminder scheduling; owns `shopping`; `forBackend()` for widget tests
  services/shopping_repository.dart # ChangeNotifier for Todoz/einkauf: load/poll/watch, list CRUD, item ops with re-read+merge writes
  screens/vault_selection_screen.dart # "CONNECT YOUR VAULT" picker + entrance animation (SplashScreen heartbeat, first setup only)
  screens/splash_screen.dart       # Cell mark + TODOZ + load bar; lub-dub scale + square rings (SplashScreen.scaleAt)
  screens/app_shell.dart           # StvTabBar + IndexedStack (Key('app-shell-stack')); TabEnter/TabEnterScope fade+slide on tab switch; swipe Tasks ↔ Shopping
  screens/home_screen.dart         # list, search, multi-select, error state, vault dialog, category management, swipe-to-switch tabs (past the last → Shopping)
  screens/shopping_screen.dart     # Shopping tab: list switcher title, category grids, silent buy/re-add, always-open recently bought, compact all done, swipe between lists, first use
  dialogs/create_task_sheet.dart   # New/edit task sheet: priority segments, category chips (+ New), due cells, reminder chips, notes preview, pending attachments
  dialogs/notes_editor_dialog.dart # Notes editor sheet (opens in edit mode): format toolbar, line-number gutter, unsaved-changes dialog
  dialogs/shopping_add_overlay.dart # Add overlay: recently bought + catalogue (empty query) / suggestions + Enter / comma quick-add
  dialogs/shopping_sheets.dart     # showShoppingOverlay (StvSheetFrame), CategoryMenu, item edit sheet, list switcher, list settings, new-list StvDialog
  widgets/shopping_tile.dart       # ShoppingTile (open/bought/catalogue on/off + 180 ms inverted flash: check on open, plus on bought), ShoppingGridDelegate (2 px shared lines), CategoryHeader, EmojiSquare
  widgets/shopping_illustration.dart # Square outlined bag with a cell plus (never-used list)
  widgets/task_card.dart           # Task row: checkbox · title · Hack meta line · tags · priority cells; Dismissible (20% threshold, DONE/DELETE backgrounds), multi-select; OverdueGlare; confetti on completing
  widgets/task_badges.dart         # PriorityCells wrapper (coloured), StvTag chips, due label, taskMetaLine(), attachment tags (Link amber, PDF red, Img teal)
  widgets/confetti.dart            # Confetti.burst(context, globalOrigin): one-shot square confetti in the root overlay (1.1 s; off with reduced motion)
  widgets/task_detail_sheet.dart   # Task details sheet (fling up → fullscreen) with ATTACH · EDIT · DELETE bar
  widgets/undo_delete.dart         # showUndoDelete(): "Deleted …" + UNDO snackbar, heartbeat restore
  widgets/stv.dart                 # SteviaSource components: TodozMark, Seam, Hairline, Caps, FieldLabel, Tap/PressFeedback, StvButton/Fab/Chip/Tag, PriorityCells, StvCheckbox, StvHeader, StvTabBar, StvSheetRoute/showStvSheet/StvSheetFrame, StvDialog/confirmDestructive, stvSnackBar, StvLoading
  widgets/stv_icon.dart            # StvGlyph line icons (1.6 stroke, 24 grid) as SVG paths + parseSvgPath
  theme/stv.dart                   # Stv tokens + text styles (monoStyle/capsStyle/sansStyle) + Motion tokens (curves, durations, reduced motion)
  widgets/markdown_body.dart       # Markdown renderer with syntax-highlighted code blocks (copy + fullscreen)
  widgets/link_preview.dart        # URL extraction and clickable link cards with favicons
  widgets/attachment_widget.dart   # Attachment cards: inline image previews, delete, open-in-app, fullscreen image viewer
  theme/app_theme.dart             # appTheme(seedColor = accent) mapped onto Stv tokens; onAccentFor(); AppColors (semantic priority colours)
assets/fonts/                      # Hack (MIT/Bitstream licence) + Fira Sans (OFL), licences alongside
tool/screenshots/screens_test.dart # `flutter test tool/screenshots/screens_test.dart` → build/screenshots/*.png (412×915 @2x, real fonts) for design comparison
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
  task_row_effects_test.dart       # priority colours, coloured file badges, overdue glare, confetti
  flutter_test_config.dart         # turns OverdueGlare off (endless animation; pumpAndSettle would hang)
  todo_markdown_test.dart
  vault_backend_test.dart
  vault_repository_test.dart
  stv_design_system_test.dart      # theme/accent prefs, glyph paths, PriorityCells, taskMetaLine, tab bar, buttons, dialogs, sheets, snackbar, grid delegate, splash beat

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
* **Top-level navigation:** `AppShell` = `StvTabBar` (54 dp + seam, keys
  `ValueKey('tab-tasks')`/`'tab-shopping'`) + `IndexedStack`. The bar is passed into each
  tab's own `Scaffold.bottomNavigationBar` (HomeScreen swaps it for the multi-select
  toolbar). Tab bodies are wrapped in `TabEnter` (always the same wrappers, so state
  survives). Selected list is stored in prefs key `shopping_selected_list`.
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
  When the list has no open items but has history, a compact "ALL DONE" block
  (`Key('shopping-all-done')`) sits at the top with Recently bought right below; the big
  illustration is only for a list that was never used. The add overlay (empty query)
  shows Recently bought tiles above the catalogue (`Key('shopping-add-recent')`).
* **Catalogue tags:** `CatalogueItem.tags` (e.g. `ShoppingCatalogue.veganTag`); a query
  that prefixes a tag (≥ 3 chars) scores `scoreTag` (65, below name hits), so "vegan"
  lists all vegan items. The overlay searches with `limit: 40` and shows up to 30 extra
  matches. Category `Vegan` 🌱 holds meat/dairy substitutes; plant milks/yoghurts stay in
  Milch & Käse, pulses/seeds in Vorrat, Gyoza/vegane Gyoza/Edamame in Tiefkühl.
* **Shopping UI rules:** `Stv` tokens; tiles use `ShoppingTile.gridDelegate`
  (`ShoppingGridDelegate`: ≥ 3 columns, 100 dp tiles whose 2 px borders overlap into one
  line; a short last row ends at its last tile). Sheets use `showShoppingOverlay(title: …)`
  (→ `showStvSheet` + `StvSheetFrame`; `fullHeight: false` for content-height sheets).
  Don't put a `LayoutBuilder` inside a dialog (intrinsic sizing throws) —
  `EmojiPickerRow(fitOneRow: true)` is for the settings sheet only. Calls into the repository from `dispose()` must be deferred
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
* **Sheets & dialogs:** every sheet (task details/edit, notes editor, code block, image
preview, settings, shopping) goes through `showStvSheet` (`StvSheetRoute`, root navigator):
280 ms slide on the drawer curve over a 0.62 scrim, follows a downward drag, closes past ⅓ of
its height or on a > 300 px/s flick (`onFlingUp` hook for details → fullscreen). Content uses
`StvSheetFrame` (2 px paper top edge, 32×4 handle, caps title on a seam, close X). Dialogs use
`showStvDialog`/`confirmDestructive` (square raised box, paper top edge, actions bottom right;
`StvAction.onPressed` for actions that validate before popping). Widget tests must pump
**twice** after opening one (`pump()` then `pump(400 ms)`): the first frame only starts the
route animation.
* **Unbounded-width trap:** a `Column(crossAxisAlignment: stretch)` inside a
`Row(mainAxisSize: min)` (tab labels, snackbar action with underline) needs `IntrinsicWidth`,
and a `Container(alignment: …)` inside a `Wrap` stretches to the full width — use
`Align(widthFactor: 1)`.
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
* **Create task sheet keyboard handling:** the sheet's scroll view pads by
`MediaQuery.viewInsetsOf(context).bottom` so the save button stays reachable above the keyboard.
* **Colours:** structural colours come from `Stv` tokens; the user accent only through
`Stv.accent(context)` / `Stv.onAccent(context)` (= `colorScheme.primary/onPrimary`), never a
hard-coded paper where the accent belongs (checkbox, active tab, primary button). Signal red is
for overdue and destructive actions (and the TODAY priority). Task rows show priority in
`TodoPriority.badgeColor` (`PriorityCells(colored: true)` via `TaskPriorityBadge`: low blue,
medium amber, high orange, TODAY a red tag); `PriorityCells` elsewhere stays paper. File badges
on rows are coloured per type (`AttachmentBadgeType.color`: link amber, PDF red, image teal;
grey on done tasks).
* **Multi-select mode:** Triggered by long-press on any task card. Shows a bottom toolbar with
selection count, select all/deselect all, batch complete, and batch delete. In multi-select mode,
task cards use a selection checkbox instead of the toggle checkbox, and swipe actions are disabled
(no `Dismissible`). The floating action button is hidden. Exiting multi-select (deselect all)
restores normal mode.
* **Overdue tasks:** a past due date gives the row the `Stv.signalTint` background, a 3 px red
left edge and a red meta line starting with `OVERDUE ·`; priority cells stay. Completed
overdue tasks show no highlight. A red glare (`OverdueGlare`) sweeps across overdue rows
(1.3 s sweep in a 3.2 s cycle; none with reduced motion; off in tests via
`test/flutter_test_config.dart`, the glare tests switch it on).
* **Completing a task** (checkbox or swipe right on an open task) throws confetti from the
checkbox (`Confetti.burst`, root overlay so it survives the row re-sorting; not on reopen,
none with reduced motion). Completing from the details sheet or multi-select does not.
The bell count on a row shows only reminders the user set (not the implicit at-due one).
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
* **Entrance animation:** On first setup only, the `SplashScreen` heartbeat plays (~4s) with
lub-dub scale pattern, square rings, a load bar and matching haptic feedback. Uses a
200 ms fade `PageRouteBuilder`. The `_safeDispose()` pattern prevents
double-dispose crashes. Animation waits for `connectFuture` so showcase notes are
created while the animation plays.
* **Home screen loading state:** `HomeScreen` accepts nullable `repo` parameter. When
repo is null or `isLoading` is true, shows `StvLoading`. The loading
check must be inside `ListenableBuilder` so it rebuilds when `notifyListeners()` fires.
* **`vault_repository_test.dart` — `waitForReload()` helper:** Since `connect()` returns
immediately, tests that need todos loaded must use `waitForReload()` which waits for
the first `notifyListeners()` callback via a `Completer`.

## Known issues (accepted for now)

* Shopping: no voice input (the mic in the design is optional and needs a speech
  package).
* `markdown` package dependency: `markdown: ^7.3.0` in `pubspec.yaml`.
* `dynamic_color` package: `dynamic_color: ^1.7.0` in `pubspec.yaml`.
* `url_launcher` package: `url_launcher: ^6.3.1` in `pubspec.yaml` (for link previews).
* `file_picker` package: `file_picker: ^13.3.0` in `pubspec.yaml` (for file attachments).
* `flutter_local_notifications` package: used for reminder notifications.
* **Theme color:** `appTheme(seedColor:)` takes the resolved accent (`AccentChoice.resolve`
  with the `DynamicColorBuilder` colour); `null` = Paper.
* **Fonts:** Hack is MIT/Bitstream-Vera licensed (not OFL); Fira Sans is OFL. Emoji use the
  theme's `fontFamilyFallback: ['Noto Color Emoji']` (system font on device; the screenshot
  harness loads `/usr/share/fonts/noto/NotoColorEmoji.ttf` when present).
* Material date/time pickers are themed (square, Stv colours) but not redrawn.

## App icon

* Source of truth: `App Icon.svg` (repo root): ink #0A0A0A square with the Todoz mark —
  a check of 15 paper cells on an 8×8 grid (`CHECK_CELLS`, 56/108 wide, 1 px gaps).
  Rasterized with `rsvg-convert` to Android legacy mipmaps (`mipmap-*/ic_launcher.png`),
  iOS `AppIcon.appiconset` (alpha removed), macOS `AppIcon.appiconset`, `web/favicon.png` +
  `web/icons/*`, `windows/runner/resources/app_icon.ico` (ImageMagick), and the Linux
  icons in `linux/data/` (`com.listodo.todoz.png` 256 px = window icon loaded by
  `my_application.cc`; `icons/hicolor/{48,64,128,256,512}/apps/*.png` + `scalable/*.svg`).
  `flutter_launcher_icons` is not used.

## Linux packaging

* `linux/CMakeLists.txt` installs everything in `linux/data/` into the bundle; all of it
  **must be committed** (`flutter build linux` and the CI Linux job fail when a file is
  missing): `com.listodo.todoz.desktop` (app id = `APPLICATION_ID` = `StartupWMClass`,
  `Icon=com.listodo.todoz`, validate with `desktop-file-validate`) → `share/applications`,
  `com.listodo.todoz.png` → `data/`, `icons/hicolor` → `share/icons`,
  `com.listodo.todoz.metainfo.xml` (validate with `appstreamcli validate --no-net`) →
  `share/metainfo`.
* CI (`.github/workflows/dart.yml`) runs on push to `main`/`v*` tags only and runs in UTC:
  tests must not depend on the local time of day.

## Style

* Every screen of the SteviaSource design (frames 01–28) is implemented; new UI should
reuse the components in `lib/widgets/stv.dart` rather than raw Material widgets.
* Match existing naming: `repo`/`vaultPath`/`onSwitchVault` on `HomeScreen`,
`Stv.*` for every color/text style, `Motion.*` for durations/curves, `appTheme()` for the theme.
* Motion (principles of the animate / mobile-native guidance, applied by hand): ease-out
`Cubic(0.23, 1, 0.32, 1)` for UI, drawer curve for sheets; press 120 ms, tab 200 ms, sheet
in/out 280/200 ms; reduced motion → short fades. 48 dp targets, safe areas respected, no
text selection on controls, haptics as before.
* User's real vault: `~/Documents/Home` (contains `.obsidian`). Seeded test
notes live in `~/Documents/Home/Todoz/todos/`.

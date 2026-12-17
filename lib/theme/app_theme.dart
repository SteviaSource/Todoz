import 'package:flutter/material.dart';

import 'stv.dart';

/// Legacy night-mode palette (`todo-night-mode.figcraft`).
///
/// Only kept for the semantic priority colours in `todo.dart`
/// ([TodoPriority.badgeColor]); the SteviaSource UI draws priority as cells
/// and uses the [Stv] tokens for everything structural.
class AppColors {
  static const Color background = Color(0xFF0B011A);
  static const Color surface = Color(0xFF101010);
  static const Color card = Color(0xFF191919);
  static const Color cardHighlight = Color(0x26FF5959);
  static const Color primary = Color(0xFF9B60F7);
  static const Color primaryDark = Color(0xFF7633DF);
  static const Color accent = Color(0xFFF8CD7A);
  static const Color blue = Color(0xFF4D9CF9);
  static const Color orange = Color(0xFFFFA940);
  static const Color red = Stv.signal;
  static const Color border = Color(0xFF3A3A3A);
  static const Color muted = Color(0xFF616161);
  static const Color text = Color(0xFFFFFFFF);
  static const Color textSoft = Color(0xFFB5B5B5);
}

/// Ink or paper, whichever reads on [c].
Color onAccentFor(Color c) => c.computeLuminance() > 0.35 ? Stv.ink : Stv.paper;

/// The SteviaSource dark theme.
///
/// [seedColor] is the accent: `null` = Paper (mono, the default). It fills
/// checkboxes, the active tab and the primary button
/// (`colorScheme.primary` / `onPrimary`). The rest of the scheme maps the
/// fixed [Stv] tokens onto Material roles so stock widgets (pickers, text
/// selection, progress) fit the look.
ThemeData appTheme({Color? seedColor}) {
  final accent = seedColor ?? Stv.defaultAccent;
  final onAccent = onAccentFor(accent);
  final scheme = const ColorScheme.dark(
    surface: Stv.ink,
    onSurface: Stv.paper,
    onSurfaceVariant: Stv.grey300,
    surfaceContainerLowest: Stv.ink,
    surfaceContainerLow: Stv.sheet,
    surfaceContainer: Stv.raised,
    surfaceContainerHigh: Stv.selected,
    surfaceContainerHighest: Stv.selected,
    secondary: Stv.paper,
    onSecondary: Stv.ink,
    secondaryContainer: Stv.selected,
    onSecondaryContainer: Stv.paper,
    tertiary: Stv.grey300,
    onTertiary: Stv.ink,
    error: Stv.signal,
    onError: Stv.ink,
    outline: Stv.line,
    outlineVariant: Stv.hair,
    inverseSurface: Stv.paper,
    onInverseSurface: Stv.ink,
    shadow: Colors.black,
    scrim: Colors.black,
  ).copyWith(
    primary: accent,
    onPrimary: onAccent,
    primaryContainer: Stv.selected,
    onPrimaryContainer: Stv.paper,
    inversePrimary: accent,
  );

  const square = RoundedRectangleBorder();
  final caps13 = Stv.capsStyle(13);

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: Stv.sans,
    // Emoji (shopping tiles, list icons) fall back to the system emoji font.
    fontFamilyFallback: const ['Noto Color Emoji'],
    scaffoldBackgroundColor: Stv.ink,
    canvasColor: Stv.ink,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Stv.selected,
    focusColor: Stv.selected,
    dividerTheme: const DividerThemeData(color: Stv.hair, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: Stv.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: Stv.capsStyle(15),
    ),
    iconTheme: const IconThemeData(color: Stv.paper, size: 20),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: square,
        minimumSize: const Size(48, 48),
        foregroundColor: Stv.paper,
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Stv.paper,
      selectionColor: Stv.grey700,
      selectionHandleColor: accent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Stv.raised,
      hintStyle: Stv.monoStyle(14, color: Stv.grey500),
      labelStyle: Stv.monoStyle(11, color: Stv.grey500, ls: 8),
      floatingLabelStyle: Stv.monoStyle(11, color: Stv.grey300, ls: 8),
      errorStyle: Stv.monoStyle(11, color: Stv.signal),
      border: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide.none),
      enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide.none),
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: Stv.paper, width: 2),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: Stv.signal, width: 1.5),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: Stv.signal, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: square,
        backgroundColor: accent,
        foregroundColor: onAccent,
        minimumSize: const Size(64, 48),
        textStyle: caps13,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: square,
        foregroundColor: Stv.paper,
        side: const BorderSide(color: Stv.line, width: 1.5),
        minimumSize: const Size(64, 48),
        textStyle: caps13,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: square,
        foregroundColor: Stv.grey300,
        minimumSize: const Size(48, 48),
        textStyle: caps13,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Stv.selected,
      contentTextStyle: Stv.sansStyle(15),
      actionTextColor: Stv.paper,
      shape: square,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(Stv.x, 0, Stv.x, 16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Stv.raised,
      surfaceTintColor: Colors.transparent,
      shape: square,
      barrierColor: Stv.dialogScrim,
      titleTextStyle: Stv.capsStyle(14),
      contentTextStyle: Stv.sansStyle(15, color: Stv.grey300, height: 22 / 15),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Stv.sheet,
      modalBackgroundColor: Stv.sheet,
      shape: square,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Stv.raised,
      shape: const RoundedRectangleBorder(side: BorderSide(color: Stv.line, width: 1.5)),
      textStyle: Stv.sansStyle(15),
      elevation: 0,
    ),
    menuTheme: const MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Stv.raised),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(side: BorderSide(color: Stv.line, width: 1.5))),
        elevation: WidgetStatePropertyAll(0),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent,
      linearTrackColor: Stv.line,
      circularTrackColor: Colors.transparent,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Stv.ink, border: Border.all(color: Stv.line, width: 2)),
      textStyle: Stv.monoStyle(11, color: Stv.grey300),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorColor: accent,
      labelColor: Stv.paper,
      unselectedLabelColor: Stv.grey300,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      labelStyle: Stv.capsStyle(13),
      unselectedLabelStyle: Stv.capsStyle(13, bold: false),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: Stv.raised,
      surfaceTintColor: Colors.transparent,
      shape: square,
      headerBackgroundColor: Stv.sheet,
      headerForegroundColor: Stv.paper,
      dayShape: const WidgetStatePropertyAll(square),
      yearShape: const WidgetStatePropertyAll(square),
      todayBorder: const BorderSide(color: Stv.paper, width: 1.5),
      cancelButtonStyle: TextButton.styleFrom(foregroundColor: Stv.grey300, shape: square),
      confirmButtonStyle: TextButton.styleFrom(foregroundColor: Stv.paper, shape: square),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: Stv.raised,
      shape: square,
      dialBackgroundColor: Stv.sheet,
      dialTextColor: Stv.paper,
      hourMinuteShape: square,
      dayPeriodShape: square,
      dayPeriodBorderSide: const BorderSide(color: Stv.line, width: 1.5),
      cancelButtonStyle: TextButton.styleFrom(foregroundColor: Stv.grey300, shape: square),
      confirmButtonStyle: TextButton.styleFrom(foregroundColor: Stv.paper, shape: square),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? onAccent : Stv.grey300),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : Stv.ink),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? accent : Stv.grey300,
      ),
    ),
    scrollbarTheme: const ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(Stv.line),
      radius: Radius.zero,
    ),
  );
}

import 'package:flutter/material.dart';

/// Night-mode palette extracted from the FigCraft design
/// (`todo-night-mode.figcraft`).
///
/// These are the **fallback** colors used when dynamic color is not available
/// and no user override is set.
class AppColors {
  static const Color background = Color(0xFF0B011A); // deep purple-black
  static const Color surface = Color(0xFF101010);
  static const Color card = Color(0xFF191919);
  static const Color cardHighlight = Color(0x26FF5959); // soft red tint
  static const Color primary = Color(0xFF9B60F7); // purple
  static const Color primaryDark = Color(0xFF7633DF);
  static const Color accent = Color(0xFFF8CD7A); // amber
  static const Color blue = Color(0xFF4D9CF9);
  static const Color orange = Color(0xFFFFA940);
  static const Color red = Color(0xFFFF5C5C);
  static const Color border = Color(0xFF3A3A3A);
  static const Color muted = Color(0xFF616161);
  static const Color text = Color(0xFFFFFFFF);
  static const Color textSoft = Color(0xFFB5B5B5);
}

/// Builds the app's Material 3 dark theme.
///
/// [seedColor] is the color to derive the theme from:
/// - If `null`, uses the default purple seed.
/// - If provided, it may come from the device's dynamic color (Material You)
///   or from the user's explicit choice in settings.
ThemeData appTheme({Color? seedColor}) {
  final seed = seedColor ?? AppColors.primary;
  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: Brightness.dark,
  );

  return ThemeData(
    // Full Material 3 configuration.
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerHighest,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      margin: EdgeInsets.zero,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        fontFamily: 'Roboto',
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainer,
      hintStyle: TextStyle(color: scheme.outline),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: scheme.primary),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      selectedColor: scheme.secondary,
      side: BorderSide(color: scheme.outlineVariant),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.surfaceContainerHighest,
      contentTextStyle: TextStyle(color: scheme.onSurface, fontSize: 14),
      actionTextColor: scheme.secondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
      ),
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: 14,
        height: 1.5,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainer,
      modalBackgroundColor: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
    ),
    timePickerTheme: TimePickerThemeData(
      dialBackgroundColor: scheme.surfaceContainer,
      dialTextColor: scheme.onSurface,
      dayPeriodTextColor: scheme.secondary,
    ),
  );
}

import 'package:flutter/material.dart';

/// Night-mode palette extracted from the FigCraft design
/// (`todo-night-mode.figcraft`).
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

ThemeData appTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: Brightness.dark,
  ).copyWith(
    primary: AppColors.primary,
    secondary: AppColors.accent,
    surface: AppColors.surface,
    onSurface: AppColors.text,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    cardColor: AppColors.card,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: AppColors.text,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        fontFamily: 'Roboto',
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: const TextStyle(color: AppColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: const BorderSide(color: AppColors.primary),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.card,
      selectedColor: AppColors.accent,
      side: const BorderSide(color: AppColors.border),
      labelStyle: const TextStyle(color: AppColors.text),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.card,
    ),
  );
}

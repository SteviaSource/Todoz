import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's accent choice (Settings → Theme color).
///
/// * [paper] — SteviaSource mono (white accent), the default.
/// * [auto] — the device's wallpaper colour (Material You), falls back to
///   paper where dynamic colour isn't available.
/// * [swatch] — one of the preset colours ([color]).
enum AccentMode { paper, auto, swatch }

class AccentChoice {
  const AccentChoice.paper()
      : mode = AccentMode.paper,
        color = null;
  const AccentChoice.auto()
      : mode = AccentMode.auto,
        color = null;
  const AccentChoice.swatch(Color this.color) : mode = AccentMode.swatch;

  final AccentMode mode;
  final Color? color;

  /// The accent to paint with, given the device's dynamic colour.
  /// `null` = paper.
  Color? resolve(Color? deviceColor) => switch (mode) {
        AccentMode.paper => null,
        AccentMode.auto => deviceColor,
        AccentMode.swatch => color,
      };

  @override
  bool operator ==(Object other) =>
      other is AccentChoice && other.mode == mode && other.color?.toARGB32() == color?.toARGB32();

  @override
  int get hashCode => Object.hash(mode, color?.toARGB32());
}

/// Persists the accent: prefs key `theme_seed_color` (int) for a swatch,
/// `theme_accent_auto` (bool) for Auto, neither for Paper.
class ColorPreferences {
  ColorPreferences._();

  static const _seedKey = 'theme_seed_color';
  static const _autoKey = 'theme_accent_auto';

  static Future<AccentChoice> getAccent() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_autoKey) == true) return const AccentChoice.auto();
    final value = prefs.getInt(_seedKey);
    if (value == null) return const AccentChoice.paper();
    return AccentChoice.swatch(Color(value));
  }

  static Future<void> setAccent(AccentChoice choice) async {
    final prefs = await SharedPreferences.getInstance();
    switch (choice.mode) {
      case AccentMode.paper:
        await prefs.remove(_seedKey);
        await prefs.remove(_autoKey);
      case AccentMode.auto:
        await prefs.remove(_seedKey);
        await prefs.setBool(_autoKey, true);
      case AccentMode.swatch:
        await prefs.remove(_autoKey);
        await prefs.setInt(_seedKey, choice.color!.toARGB32());
    }
  }

  /// The stored swatch colour, or `null` (paper / auto).
  static Future<Color?> getSeedColor() async => (await getAccent()).color;

  /// Stores a swatch, or `null` for paper.
  static Future<void> setSeedColor(Color? color) =>
      setAccent(color == null ? const AccentChoice.paper() : AccentChoice.swatch(color));
}

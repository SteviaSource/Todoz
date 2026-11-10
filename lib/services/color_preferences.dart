import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the user's chosen theme seed color.
///
/// Returns `null` when the user has not explicitly picked a color,
/// which means the app should fall back to the device's dynamic color
/// (Material You) or the default purple seed.
class ColorPreferences {
  ColorPreferences._();

  static const _seedKey = 'theme_seed_color';

  /// Returns the stored seed color, or `null` if not set.
  static Future<Color?> getSeedColor() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getInt(_seedKey);
    if (value == null) return null;
    return Color(value);
  }

  /// Saves a seed color override. Pass `null` to clear the override
  /// and fall back to the device's dynamic color.
  static Future<void> setSeedColor(Color? color) async {
    final prefs = await SharedPreferences.getInstance();
    if (color == null) {
      await prefs.remove(_seedKey);
    } else {
      await prefs.setInt(_seedKey, color.toARGB32());
    }
  }
}

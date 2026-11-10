import 'package:flutter/services.dart';

/// Centralized haptic and tactile vibration feedback service.
///
/// Controls feedback explicitly for interactive components (buttons, badges,
/// switches, checkboxes, etc.) rather than relying on uncontrolled system defaults.
class AppFeedback {
  AppFeedback._();

  /// Subtle click feedback for tapping badges, chips, or tabs.
  static void selection() {
    HapticFeedback.selectionClick();
  }

  /// Light impact feedback for primary button taps or creating items.
  static void light() {
    HapticFeedback.lightImpact();
  }

  /// Medium feedback for important actions (e.g. completing a task).
  static void medium() {
    HapticFeedback.mediumImpact();
  }

  /// Heavy feedback for destructive actions (e.g. deleting a task).
  static void heavy() {
    HapticFeedback.heavyImpact();
  }
}

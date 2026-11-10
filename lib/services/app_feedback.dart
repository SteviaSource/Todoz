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

  /// Heavy feedback for important actions (e.g. completing a task).
  static void medium() {
    HapticFeedback.heavyImpact();
    HapticFeedback.vibrate();
  }

  /// Very heavy feedback for destructive actions (e.g. deleting a task).
  static void heavy() {
    HapticFeedback.heavyImpact();
    HapticFeedback.warningNotification();
  }

  /// A heartbeat-style pulse pattern: strong beat, small beat, then rest.
  /// Matches the [_HeartPulseAnimation] visual timing (1200ms cycle).
  static void heartbeat() {
    // Strong beat (lub)
    HapticFeedback.heavyImpact();
    // Small beat (dub) after 180ms
    Future.delayed(const Duration(milliseconds: 180), () {
      HapticFeedback.mediumImpact();
    });
  }

  /// A "womp womp" descending double-tap pattern for rejected actions.
  /// Fires two warning vibrations with a descending feel.
  static void wompWomp() {
    // First "womp" — heavy impact
    HapticFeedback.heavyImpact();
    // Second "womp" — slightly lighter, after a short delay
    Future.delayed(const Duration(milliseconds: 150), () {
      HapticFeedback.mediumImpact();
    });
  }
}

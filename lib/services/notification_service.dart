import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart';

import '../models/todo.dart';

/// Local (offline) reminder scheduling for todos that carry a due time.
///
/// Everything runs on-device through `flutter_local_notifications`: no server,
/// no remote push — the reminder fires at the task's due time. Best effort:
/// every failure is swallowed so reminders can never break task writes.
class NotificationService {
  NotificationService._();

  static const AndroidNotificationDetails _details = AndroidNotificationDetails(
    'listodo_todo',
    'Listodo reminders',
    importance: Importance.high,
    channelShowBadge: true,
  );

  /// Whether a todo should produce a local reminder: it has a due time that
  /// isn't just a plain calendar date (midnight).
  static bool shouldSchedule(Todo todo) {
    final due = todo.due;
    if (due == null) return false;
    if (due.hour == 0 && due.minute == 0 && due.second == 0 && due.millisecond == 0) {
      // Date-only todos are calendar entries, not timed reminders.
      return false;
    }
    return true;
  }

  /// Stable notification id derived from the todo id.
  static int notificationIdFor(String todoId) {
    var hash = 0;
    for (final b in todoId.codeUnits) {
      hash = (hash * 31 + b) % 0xFFFFFFFF;
    }
    return hash;
  }

  /// Initializes the local notifications plugin (best effort).
  static Future<void> initialize() async {
    try {
      await FlutterLocalNotificationsPlugin().initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/notification_icon'),
        ),
      );
    } catch (_) {
      // Platform channels may be unavailable in tests / unsupported hosts.
    }
  }

  /// Schedules the local reminder for a todo due at [todo.due].
  static Future<void> schedule(Todo todo) async {
    if (!shouldSchedule(todo)) return;
    try {
      await FlutterLocalNotificationsPlugin().zonedSchedule(
        id: notificationIdFor(todo.id),
        title: todo.title,
        body: todo.body.trim().isNotEmpty ? todo.body.trim() : todo.title,
        scheduledDate: TZDateTime.from(todo.due!, UTC),
        notificationDetails: const NotificationDetails(
          android: _details,
        ),
        androidScheduleMode: AndroidScheduleMode.exact,
      );
    } catch (_) {
      // Best effort: notifications must never break task writes.
    }
  }

  /// Cancels the reminder previously scheduled for [todoId].
  static Future<void> cancel(String todoId) async {
    try {
      await FlutterLocalNotificationsPlugin().cancel(
        id: notificationIdFor(todoId),
      );
    } catch (_) {
      // Best effort: cancelling is a no-op when nothing is scheduled.
    }
  }
}

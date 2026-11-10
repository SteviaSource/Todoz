import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/todo.dart';

/// Local (offline) reminder scheduling for todos that carry a due time.
///
/// Everything runs on-device through `flutter_local_notifications`: no server,
/// no remote push — the reminder fires at the task's due time. Best effort:
/// every failure is swallowed so reminders can never break task writes.
class NotificationService {
  NotificationService._();

  static const AndroidNotificationDetails _details = AndroidNotificationDetails(
    'todoz_todo',
    'TODOZ reminders',
    importance: Importance.high,
    priority: Priority.high,
    channelShowBadge: true,
  );

  /// Whether a todo should produce a local reminder: it has a due time that
  /// isn't just a plain calendar date (midnight), and is not completed.
  static bool shouldSchedule(Todo todo) {
    if (todo.completed) return false;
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
      hash = (hash * 31 + b) % 0x7FFFFFFF;
    }
    return hash <= 0 ? 1 : hash;
  }

  /// Initializes the local notifications plugin and timezones (best effort).
  static Future<void> initialize() async {
    try {
      tz.initializeTimeZones();
      try {
        final timezoneInfo = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
      } catch (_) {
        // Fallback to default local timezone if device lookup fails.
      }

      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/notification_icon'),
        ),
      );

      final androidPlugin = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'todoz_todo',
            'TODOZ reminders',
            description: 'Notifications for due tasks',
            importance: Importance.high,
          ),
        );
        await androidPlugin.requestNotificationsPermission();
        await androidPlugin.requestExactAlarmsPermission();
      }
    } catch (_) {
      // Platform channels may be unavailable in tests / unsupported hosts.
    }
  }

  /// Schedules the local reminder for a todo due at [todo.due].
  static Future<void> schedule(Todo todo) async {
    if (!shouldSchedule(todo)) return;
    try {
      final scheduledDate = tz.TZDateTime.from(todo.due!, tz.local);
      final now = tz.TZDateTime.now(tz.local);
      if (!scheduledDate.isAfter(now)) {
        // Cannot schedule reminders in the past.
        return;
      }
      await FlutterLocalNotificationsPlugin().zonedSchedule(
        id: notificationIdFor(todo.id),
        title: todo.title,
        body: todo.body.trim().isNotEmpty ? todo.body.trim() : todo.title,
        scheduledDate: scheduledDate,
        notificationDetails: const NotificationDetails(
          android: _details,
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (_) {
      // Best effort: notifications must never break task writes.
    }
  }

  /// Reschedules all pending reminders for active todos with future due times.
  static Future<void> rescheduleAll(List<Todo> todos) async {
    for (final todo in todos) {
      if (shouldSchedule(todo)) {
        await schedule(todo);
      }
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

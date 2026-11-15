import 'dart:developer' as dev;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/todo.dart';

/// Local (offline) reminder scheduling for todos that carry a due time.
///
/// Everything runs on-device through `flutter_local_notifications`: no server,
/// no remote push — reminders fire at the configured offset before the due time.
/// Best effort: every failure is swallowed so reminders can never break task writes.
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
  /// isn't just a plain calendar date (midnight), is not completed, and has
  /// at least one reminder offset configured.
  static bool shouldSchedule(Todo todo) {
    if (todo.completed) return false;
    final due = todo.due;
    if (due == null) return false;
    if (due.hour == 0 && due.minute == 0 && due.second == 0 && due.millisecond == 0) {
      // Date-only todos are calendar entries, not timed reminders.
      return false;
    }
    if (todo.reminders.isEmpty) return false;
    return true;
  }

  /// Stable notification id derived from the todo id and reminder offset.
  /// Uses the offset minutes to differentiate multiple reminders for the same todo.
  static int notificationIdFor(String todoId, {int offsetMinutes = 0}) {
    var hash = 0;
    for (final b in '${todoId}_$offsetMinutes'.codeUnits) {
      hash = (hash * 31 + b) % 0x7FFFFFFF;
    }
    return hash <= 0 ? 1 : hash;
  }

  /// Initializes the local notifications plugin and timezones (best effort).
  static Future<void> initialize() async {
    try {
      tz.initializeTimeZones();
      dev.log('Timezones initialized', name: 'NotificationService');

      String? timezoneId;
      try {
        final timezoneInfo = await FlutterTimezone.getLocalTimezone();
        timezoneId = timezoneInfo.identifier;
        tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
        dev.log('Device timezone: $timezoneId', name: 'NotificationService');
      } catch (e) {
        dev.log('Failed to get device timezone, using default', error: e, name: 'NotificationService');
      }

      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/notification_icon'),
          linux: LinuxInitializationSettings(defaultActionName: 'Open notification'),
        ),
      );
      dev.log('Plugin initialized', name: 'NotificationService');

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
        dev.log('Notification channel created', name: 'NotificationService');

        final granted = await androidPlugin.requestNotificationsPermission();
        dev.log('Notification permission granted: $granted', name: 'NotificationService');

        final exactGranted = await androidPlugin.requestExactAlarmsPermission();
        dev.log('Exact alarms permission granted: $exactGranted', name: 'NotificationService');
      } else {
        dev.log('Android plugin not available', name: 'NotificationService');
      }
    } catch (e, st) {
      dev.log('Failed to initialize notifications', error: e, stackTrace: st, name: 'NotificationService');
    }
  }

  /// Schedules local reminders for a todo based on its reminder offsets.
  /// Each offset represents minutes before the due date.
  ///
  /// Scheduled notifications are only supported on Android. On Linux,
  /// `zonedSchedule()` is not implemented, so we skip silently.
  static Future<void> schedule(Todo todo) async {
    if (!shouldSchedule(todo)) {
      dev.log('Skipping schedule for "${todo.title}": shouldSchedule=false', name: 'NotificationService');
      return;
    }
    try {
      // zonedSchedule() is only implemented on Android.
      final androidPlugin = FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin == null) {
        dev.log('Skipping schedule: scheduled notifications not supported on this platform', name: 'NotificationService');
        return;
      }

      final due = tz.TZDateTime.from(todo.due!, tz.local);
      final now = tz.TZDateTime.now(tz.local);
      dev.log(
        'Scheduling for "${todo.title}": due=$due, now=$now, timezone=${tz.local}',
        name: 'NotificationService',
      );
      for (final offsetMinutes in todo.reminders) {
        final scheduledDate = due.subtract(Duration(minutes: offsetMinutes));
        if (!scheduledDate.isAfter(now)) {
          dev.log(
            'Skipping reminder (in the past): scheduled=$scheduledDate, now=$now',
            name: 'NotificationService',
          );
          continue;
        }
        dev.log(
          'Scheduling reminder: "${todo.title}" at $scheduledDate (offset ${offsetMinutes}m)',
          name: 'NotificationService',
        );
        await FlutterLocalNotificationsPlugin().zonedSchedule(
          id: notificationIdFor(todo.id, offsetMinutes: offsetMinutes),
          title: 'Reminder: ${todo.title}',
          body: todo.body.trim().isNotEmpty ? todo.body.trim() : todo.title,
          scheduledDate: scheduledDate,
          notificationDetails: const NotificationDetails(
            android: _details,
            linux: LinuxNotificationDetails(),
          ),
          // GrapheneOS: test notification works but scheduled alarms don't fire with inexactAllowWhileIdle.
          // Try exactAllowWhileIdle — the app requests SCHEDULE_EXACT_ALARM permission on init.
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        );
        dev.log('Reminder scheduled successfully', name: 'NotificationService');
      }
    } catch (e, st) {
      dev.log('Failed to schedule reminder', error: e, stackTrace: st, name: 'NotificationService');
    }
  }

  /// Sends an immediate notification for testing purposes.
  static Future<void> showTestNotification() async {
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.show(
        id: 99999,
        title: 'TODOZ Test Notification',
        body: 'If you see this, notifications are working!',
        notificationDetails: const NotificationDetails(
          android: _details,
          linux: LinuxNotificationDetails(),
        ),
      );
      dev.log('Test notification sent', name: 'NotificationService');
    } catch (e, st) {
      dev.log('Failed to send test notification', error: e, stackTrace: st, name: 'NotificationService');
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

  /// Cancels all reminders previously scheduled for [todoId].
  /// Tries a range of common offset values to ensure all are cancelled.
  static Future<void> cancel(String todoId) async {
    try {
      // Cancel the base notification id (for backwards compatibility)
      await FlutterLocalNotificationsPlugin().cancel(id: notificationIdFor(todoId));
      // Cancel common offset values
      for (final offset in [0, 5, 10, 15, 30, 60, 120, 1440]) {
        await FlutterLocalNotificationsPlugin().cancel(
          id: notificationIdFor(todoId, offsetMinutes: offset),
        );
      }
    } catch (_) {
      // Best effort: cancelling is a no-op when nothing is scheduled.
    }
  }
}

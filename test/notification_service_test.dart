import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/services/notification_service.dart';

void main() {
  group('NotificationService', () {
    test(
        'schedules todos with a due date so they remind when the time/date is reached',
        () {
      final dateOnly = Todo(
        id: 'n1',
        title: 'Pay rent',
        due: DateTime(2026, 11, 2),
        reminders: const [15],
        created: DateTime(2026, 11, 1),
        updated: DateTime(2026, 11, 1),
      );
      final timed = Todo(
        id: 'n2',
        title: 'Call the dentist',
        due: DateTime(2026, 11, 2, 9, 30),
        reminders: const [15, 30],
        created: DateTime(2026, 11, 1),
        updated: DateTime(2026, 11, 1),
      );
      final timedNoReminder = Todo(
        id: 'n4',
        title: 'No reminder set',
        due: DateTime(2026, 11, 2, 10, 0),
        created: DateTime(2026, 11, 1),
        updated: DateTime(2026, 11, 1),
      );
      final undated = Todo(
        id: 'n3',
        title: 'No due date',
        created: DateTime(2026, 11, 1),
        updated: DateTime(2026, 11, 1),
      );
      final completed = Todo(
        id: 'n5',
        title: 'Done task',
        due: DateTime(2026, 11, 2, 8, 0),
        reminders: const [15],
        completed: true,
        created: DateTime(2026, 11, 1),
        updated: DateTime(2026, 11, 1),
      );

      expect(NotificationService.shouldSchedule(undated), isFalse);
      expect(NotificationService.shouldSchedule(completed), isFalse);
      expect(NotificationService.shouldSchedule(dateOnly), isTrue);
      expect(NotificationService.shouldSchedule(timed), isTrue);
      expect(NotificationService.shouldSchedule(timedNoReminder), isTrue);
    });

    test('defaults to an at-due-time reminder when no offsets are configured', () {
      final timedNoReminder = Todo(
        id: 'n4',
        title: 'No reminder set',
        due: DateTime(2026, 11, 2, 10, 0),
        created: DateTime(2026, 11, 1),
        updated: DateTime(2026, 11, 1),
      );
      final undated = Todo(
        id: 'n3',
        title: 'No due date',
        created: DateTime(2026, 11, 1),
        updated: DateTime(2026, 11, 1),
      );
      final withReminders = Todo(
        id: 'n2',
        title: 'Call the dentist',
        due: DateTime(2026, 11, 2, 9, 30),
        reminders: const [15, 30],
        created: DateTime(2026, 11, 1),
        updated: DateTime(2026, 11, 1),
      );

      // Tasks with a due date notify when the time/date is reached.
      expect(timedNoReminder.effectiveReminders, const [0]);
      expect(undated.effectiveReminders, isEmpty);
      // Explicit offsets still take precedence.
      expect(withReminders.effectiveReminders, [15, 30]);
    });

    test('derives a stable notification id per todo', () {
      expect(
        NotificationService.notificationIdFor('abc123'),
        NotificationService.notificationIdFor('abc123'),
      );
      expect(
        NotificationService.notificationIdFor('abc123'),
        isNot(NotificationService.notificationIdFor('xyz789')),
      );
      expect(NotificationService.notificationIdFor('abc123'), greaterThan(0));
    });

    test('derives different notification ids for different offsets', () {
      expect(
        NotificationService.notificationIdFor('abc123', offsetMinutes: 15),
        isNot(NotificationService.notificationIdFor('abc123', offsetMinutes: 30)),
      );
    });
  });
}

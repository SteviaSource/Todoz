import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/models/todo.dart';
import 'package:todoz/services/notification_service.dart';

void main() {
  group('NotificationService', () {
    test('schedules only timed todos with reminders, not date-only or no-reminder', () {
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

      expect(NotificationService.shouldSchedule(dateOnly), isFalse);
      expect(NotificationService.shouldSchedule(timed), isTrue);
      expect(NotificationService.shouldSchedule(timedNoReminder), isFalse);
      expect(NotificationService.shouldSchedule(undated), isFalse);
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

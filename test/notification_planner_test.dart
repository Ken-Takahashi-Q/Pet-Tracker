import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_tracker/core/notifications/notification_planner.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/tables.dart';

void main() {
  Reminder makeReminder({
    required String id,
    required DateTime nextDue,
    String petId = 'pet-1',
    String title = 'Rabies booster',
    int? repeatEvery,
    String? repeatUnit,
    int leadDays = 0,
    ReminderStatus status = ReminderStatus.active,
    DateTime? deletedAt,
  }) {
    final now = DateTime(2027, 1, 1);
    return Reminder(
      id: id,
      householdId: 'hh-1',
      petId: petId,
      title: title,
      eventType: EventType.vaccine,
      anchor: nextDue,
      repeatEvery: repeatEvery,
      repeatUnit: repeatUnit,
      nextDue: nextDue,
      leadDays: leadDays,
      status: status,
      createdAt: now,
      updatedAt: now,
      deletedAt: deletedAt,
    );
  }

  test(
    'caps scheduled notifications at 50 items and sorts chronologically',
    () {
      final now = DateTime(2027, 3, 1, 8, 0);
      final daily = makeReminder(
        id: 'rem-daily',
        title: 'Daily vitamin',
        nextDue: DateTime(2027, 3, 1, 9, 0),
        repeatEvery: 1,
        repeatUnit: 'day',
      );
      final sooner = makeReminder(
        id: 'rem-sooner',
        petId: 'pet-2',
        title: 'Eye drops',
        nextDue: DateTime(2027, 3, 1, 8, 30),
      );

      final items = buildUpcomingNotifications(
        reminders: [daily, sooner],
        petNames: {'pet-1': 'Mochi', 'pet-2': 'Biscuit'},
        now: now,
      );

      expect(items.length, 50);
      expect(items.first.title, 'Biscuit · Eye drops');
      expect(items[1].title, 'Mochi · Daily vitamin');
      expect(items[1].scheduledAt, DateTime(2027, 3, 1, 9, 0));
    },
  );

  test(
    'applies leadDays and skips paused, deleted, or past one-off reminders',
    () {
      final now = DateTime(2027, 3, 10, 9, 0);
      final withLead = makeReminder(
        id: 'rem-lead',
        title: 'Checkup',
        nextDue: DateTime(2027, 3, 15, 9, 0),
        leadDays: 3,
      );
      final pastOneOff = makeReminder(
        id: 'rem-past',
        title: 'Old task',
        nextDue: DateTime(2027, 3, 9, 9, 0),
      );
      final paused = makeReminder(
        id: 'rem-paused',
        title: 'Paused',
        nextDue: DateTime(2027, 3, 12, 9, 0),
        status: ReminderStatus.paused,
      );
      final deleted = makeReminder(
        id: 'rem-del',
        title: 'Deleted',
        nextDue: DateTime(2027, 3, 12, 9, 0),
        deletedAt: DateTime(2027, 3, 1),
      );

      final items = buildUpcomingNotifications(
        reminders: [withLead, pastOneOff, paused, deleted],
        petNames: {'pet-1': 'Mochi'},
        now: now,
      );

      expect(items.length, 1);
      expect(items.first.reminderId, 'rem-lead');
      expect(items.first.scheduledAt, DateTime(2027, 3, 12, 9, 0));
      expect(items.first.body, 'In 3 days');
    },
  );

  test('generates deterministic non-negative notification IDs', () {
    final idA0 = notificationIdFor('abc-123', 0);
    final idA1 = notificationIdFor('abc-123', 1);
    final idB0 = notificationIdFor('xyz-999', 0);

    expect(idA0, notificationIdFor('abc-123', 0));
    expect(idA0, greaterThanOrEqualTo(0));
    expect(idA0, isNot(idA1));
    expect(idA0, isNot(idB0));
  });

  test('uses leadMinutes when set and falls back to leadDays', () {
    final now = DateTime(2027, 3, 10, 9, 0);
    final minutes = makeReminder(
      id: 'rem-min',
      nextDue: DateTime(2027, 3, 10, 12, 0),
      leadDays: 3,
    ).copyWith(leadMinutes: const Value(30));

    final items = buildUpcomingNotifications(
      reminders: [minutes],
      petNames: {'pet-1': 'Mochi'},
      now: now,
    );

    expect(items.single.scheduledAt, DateTime(2027, 3, 10, 11, 30));
    expect(items.single.body, 'In 30 minutes');
  });

  test('falls back to due time when lead window already passed but due time is still upcoming', () {
    final now = DateTime(2027, 3, 10, 14, 0);
    // Tomorrow at 09:00 with leadDays: 1 -> lead fireAt is today 09:00 (past),
    // but due time tomorrow 09:00 is still upcoming.
    final nextDay = makeReminder(
      id: 'rem-next-day',
      title: 'Morning meds',
      nextDue: DateTime(2027, 3, 11, 9, 0),
      leadDays: 1,
    );
    // 5 minutes from now with leadMinutes: 15 -> lead fireAt is 10 mins ago,
    // so it should schedule at the due time instead of dropping silently.
    final soon = makeReminder(
      id: 'rem-soon',
      title: 'Eye drops',
      nextDue: DateTime(2027, 3, 10, 14, 5),
    ).copyWith(leadMinutes: const Value(15));

    final items = buildUpcomingNotifications(
      reminders: [nextDay, soon],
      petNames: {'pet-1': 'Mochi'},
      now: now,
    );

    expect(items.length, 2);
    expect(items[0].reminderId, 'rem-soon');
    expect(items[0].scheduledAt, DateTime(2027, 3, 10, 14, 5));
    expect(items[0].body, 'Due today');
    expect(items[1].reminderId, 'rem-next-day');
    expect(items[1].scheduledAt, DateTime(2027, 3, 11, 9, 0));
    expect(items[1].body, 'Due today');
  });

  test(
    'still skips one-off reminder when both lead time and due time are past',
    () {
      final now = DateTime(2027, 3, 10, 14, 0);
      final past = makeReminder(
        id: 'rem-past-both',
        nextDue: DateTime(2027, 3, 10, 13, 30),
        leadDays: 1,
      );

      final items = buildUpcomingNotifications(
        reminders: [past],
        petNames: {'pet-1': 'Mochi'},
        now: now,
      );

      expect(items, isEmpty);
    },
  );

  test('schedules at exact due time when leadMinutes is 0 (On time) even if leadDays > 0', () {
    final now = DateTime(2027, 3, 10, 9, 0);
    final due = DateTime(2027, 3, 12, 10, 30);
    final onTime = makeReminder(
      id: 'rem-ontime',
      nextDue: due,
      leadDays: 3,
    ).copyWith(leadMinutes: const Value(0));

    final items = buildUpcomingNotifications(
      reminders: [onTime],
      petNames: {'pet-1': 'Mochi'},
      now: now,
    );

    expect(items.single.scheduledAt, due);
    expect(items.single.body, 'Due today');
  });

  test('skips reminders with negative leadMinutes (Off)', () {
    final now = DateTime(2027, 3, 10, 9, 0);
    final muted = makeReminder(
      id: 'rem-off',
      nextDue: DateTime(2027, 3, 12, 10, 30),
      leadDays: 1,
    ).copyWith(leadMinutes: const Value(-1));

    final items = buildUpcomingNotifications(
      reminders: [muted],
      petNames: {'pet-1': 'Mochi'},
      now: now,
    );

    expect(items, isEmpty);
  });
}

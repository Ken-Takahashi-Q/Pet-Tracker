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

  test('caps scheduled notifications at 50 items and sorts chronologically', () {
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
  });

  test('applies leadDays and skips paused, deleted, or past one-off reminders',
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
    expect(items.first.body, 'Due in 3 days');
  });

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
    expect(items.single.body, 'Due in 30 minutes');
  });
}

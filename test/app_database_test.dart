import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/tables.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('creates local household idempotently and adds pet + meal', () async {
    final householdId = await db.ensureLocalHousehold();
    final sameHouseholdId = await db.ensureLocalHousehold();
    expect(sameHouseholdId, householdId);

    final petId = await db.addPet(
      householdId: householdId,
      name: 'Mochi',
      species: 'dog',
      sizeClass: 'medium',
    );

    await db.setFoodPortion(petId, 'large');
    final mealEventId = await db.logMeal(
      householdId: householdId,
      petId: petId,
      at: DateTime(2027, 1, 1, 18, 30),
    );

    final events = await db.watchTimeline(petId).first;
    expect(events.length, 1);
    expect(events.first.id, mealEventId);
    expect(events.first.type, EventType.meal);
    expect(events.first.title, 'Dinner');
    expect(events.first.subtype, 'large');

    await db.softDeleteEvent(mealEventId);
    final afterDelete = await db.watchTimeline(petId).first;
    expect(afterDelete, isEmpty);
  });

  test('suggested reminders complete into events and advance nextDue',
      () async {
    final householdId = await db.ensureLocalHousehold();
    final petId = await db.addPet(
      householdId: householdId,
      name: 'Biscuit',
      species: 'cat',
    );

    await db.addSuggestedReminders(
      householdId: householdId,
      petId: petId,
      species: 'cat',
    );

    final upcoming = await db.watchUpcomingReminders(householdId).first;
    expect(upcoming.length, 2);

    final firstReminder = upcoming.first;
    final originalDue = firstReminder.nextDue;
    final createdEventId = await db.completeReminder(firstReminder);

    final todayEvents = await db.watchTodayEvents(householdId).first;
    expect(todayEvents.any((e) => e.id == createdEventId), isTrue);

    final afterComplete = await db.watchUpcomingReminders(householdId).first;
    final updated =
        afterComplete.firstWhere((r) => r.id == firstReminder.id);
    expect(updated.nextDue.isAfter(originalDue), isTrue);
  });

  test('watchLatestWeight returns most recent weight entry', () async {
    final householdId = await db.ensureLocalHousehold();
    final petId = await db.addPet(
      householdId: householdId,
      name: 'Mochi',
      species: 'dog',
    );

    await db.addEvent(
      householdId: householdId,
      petId: petId,
      type: EventType.weight,
      title: 'Weight: 11.2 kg',
      value: 11.2,
      occurredAt: DateTime.now().subtract(const Duration(days: 5)),
    );
    await db.addEvent(
      householdId: householdId,
      petId: petId,
      type: EventType.weight,
      title: 'Weight: 11.4 kg',
      value: 11.4,
      occurredAt: DateTime.now(),
    );

    final latest = await db.watchLatestWeight(petId).first;
    expect(latest, isNotNull);
    expect(latest!.value, 11.4);
  });

  test('restoreEvent brings back soft-deleted event and addReminder schedules follow-up',
      () async {
    final householdId = await db.ensureLocalHousehold();
    final petId = await db.addPet(
      householdId: householdId,
      name: 'Mochi',
      species: 'dog',
    );

    final eventId = await db.addEvent(
      householdId: householdId,
      petId: petId,
      type: EventType.vetVisit,
      title: 'Annual checkup',
      amountMinor: 8600,
      currency: 'USD',
    );

    await db.softDeleteEvent(eventId);
    expect(await db.watchTimeline(petId).first, isEmpty);

    await db.restoreEvent(eventId);
    final restored = await db.watchTimeline(petId).first;
    expect(restored.length, 1);
    expect(restored.first.amountMinor, 8600);

    final reminderId = await db.addReminder(
      householdId: householdId,
      petId: petId,
      title: 'Follow-up checkup',
      eventType: EventType.vetVisit,
      nextDue: DateTime.now().add(const Duration(days: 30)),
      repeatEvery: 6,
      repeatUnit: 'month',
    );

    final upcoming = await db.watchUpcomingReminders(householdId).first;
    expect(upcoming.any((r) => r.id == reminderId), isTrue);
  });

  test('updatePet, updateEvent, snoozeReminder, skipReminder, and softDeletePet',
      () async {
    final householdId = await db.ensureLocalHousehold();
    final petId = await db.addPet(
      householdId: householdId,
      name: 'Mochi',
      species: 'dog',
    );

    await db.updatePet(
      id: petId,
      name: 'Mochi Bear',
      species: 'dog',
      breed: 'Shiba Inu',
      microchip: 'MC-1234',
      sizeClass: 'medium',
      notes: 'Loves salmon treats',
    );

    final updatedPet = await db.watchPet(petId).first;
    expect(updatedPet, isNotNull);
    expect(updatedPet!.name, 'Mochi Bear');
    expect(updatedPet.breed, 'Shiba Inu');
    expect(updatedPet.microchip, 'MC-1234');

    final eventId = await db.addEvent(
      householdId: householdId,
      petId: petId,
      type: EventType.expense,
      title: 'Kibble',
      amountMinor: 4200,
      currency: 'USD',
    );

    await db.updateEvent(
      id: eventId,
      petId: petId,
      title: 'Salmon Kibble',
      occurredAt: DateTime.now(),
      amountMinor: 4800,
      currency: 'USD',
      note: '2 kg bag',
    );

    final timeline = await db.watchTimeline(petId).first;
    expect(timeline.first.title, 'Salmon Kibble');
    expect(timeline.first.amountMinor, 4800);
    expect(timeline.first.note, '2 kg bag');

    final reminderId = await db.addReminder(
      householdId: householdId,
      petId: petId,
      title: 'Flea preventive',
      eventType: EventType.medication,
      nextDue: DateTime(2027, 1, 1, 9, 0),
      repeatEvery: 1,
      repeatUnit: 'month',
    );

    final snoozedTo = DateTime(2027, 1, 3, 9, 0);
    await db.snoozeReminder(reminderId, snoozedTo);
    final snoozedList = await db.watchUpcomingReminders(householdId).first;
    final snoozed = snoozedList.firstWhere((r) => r.id == reminderId);
    expect(snoozed.nextDue, snoozedTo);

    final skipEventId = await db.skipReminder(snoozed);
    final afterSkip = await db.watchTimeline(petId).first;
    final skippedEvent = afterSkip.firstWhere((e) => e.id == skipEventId);
    expect(skippedEvent.note, 'Skipped');

    final nextList = await db.watchUpcomingReminders(householdId).first;
    final advanced = nextList.firstWhere((r) => r.id == reminderId);
    expect(advanced.nextDue.isAfter(snoozedTo), isTrue);

    await db.softDeletePet(petId);
    expect(await db.watchPet(petId).first, isNull);
    expect(await db.watchUpcomingReminders(householdId).first, isEmpty);
  });
}

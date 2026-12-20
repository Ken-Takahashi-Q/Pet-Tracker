import 'dart:convert';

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
    expect(events.first.subcategoryId, 'large');

    await db.softDeleteEvent(mealEventId);
    final afterDelete = await db.watchTimeline(petId).first;
    expect(afterDelete, isEmpty);
  });

  test(
    'completeReminder and skipReminder are idempotent for stale snapshots',
    () async {
      final householdId = await db.ensureLocalHousehold();
      final petId = await db.addPet(
        householdId: householdId,
        name: 'Mochi',
        species: 'dog',
      );

      final completeId = await db.addReminder(
        householdId: householdId,
        petId: petId,
        title: 'One-off checkup',
        eventType: EventType.vetVisit,
        nextDue: DateTime(2027, 1, 10, 9),
      );
      final skipId = await db.addReminder(
        householdId: householdId,
        petId: petId,
        title: 'One-off vaccine',
        eventType: EventType.vaccine,
        nextDue: DateTime(2027, 1, 11, 9),
      );
      final reminders = await db.watchUpcomingReminders(householdId).first;
      final completeSnapshot = reminders.firstWhere((r) => r.id == completeId);
      final skipSnapshot = reminders.firstWhere((r) => r.id == skipId);

      final firstComplete = await db.completeReminder(completeSnapshot);
      final secondComplete = await db.completeReminder(completeSnapshot);
      final firstSkip = await db.skipReminder(skipSnapshot);
      final secondSkip = await db.skipReminder(skipSnapshot);

      expect(secondComplete, firstComplete);
      expect(secondSkip, firstSkip);
      final events = await db.watchTimeline(petId).first;
      expect(events.where((e) => e.reminderId == completeId).length, 1);
      expect(events.where((e) => e.reminderId == skipId).length, 1);
    },
  );

  test(
    'suggested reminders complete into events and advance nextDue',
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
      final updated = afterComplete.firstWhere((r) => r.id == firstReminder.id);
      expect(updated.nextDue.isAfter(originalDue), isTrue);
    },
  );

  test(
    'custom subcategory keeps stable ID through rename and delete',
    () async {
      final householdId = await db.ensureLocalHousehold();
      final petId = await db.addPet(
        householdId: householdId,
        name: 'Mochi',
        species: 'dog',
      );
      final categoryId = await db.addActivitySubcategory(
        householdId: householdId,
        eventType: EventType.vaccine,
        nameEn: 'Dental vaccine',
        nameTh: 'วัคซีนทันตกรรม',
      );
      final eventId = await db.addEvent(
        householdId: householdId,
        petId: petId,
        type: EventType.vaccine,
        title: 'Dental vaccine',
        subcategoryId: categoryId,
      );

      await db.renameActivitySubcategory(
        id: categoryId,
        nameEn: 'Dental care',
        nameTh: 'ดูแลฟัน',
      );
      final renamed = await db.getActivitySubcategory(categoryId);
      expect(renamed, isNotNull);
      expect(renamed!.id, categoryId);
      expect(renamed.nameEn, 'Dental care');
      expect(renamed.nameTh, 'ดูแลฟัน');

      final savedEvent = (await db.watchTimeline(petId).first).singleWhere(
        (event) => event.id == eventId,
      );
      expect(savedEvent.subcategoryId, categoryId);

      await db.softDeleteActivitySubcategory(categoryId);
      expect(
        await db
            .watchActivitySubcategories(householdId, type: EventType.vaccine)
            .first,
        isEmpty,
      );
      final historyAfterDelete = (await db.watchTimeline(petId).first)
          .singleWhere((event) => event.id == eventId);
      expect(historyAfterDelete.subcategoryId, categoryId);
    },
  );

  test('custom subcategory rejects duplicate localized names', () async {
    final householdId = await db.ensureLocalHousehold();
    await db.addActivitySubcategory(
      householdId: householdId,
      eventType: EventType.expense,
      nameEn: 'Food',
      nameTh: 'อาหาร',
    );
    await expectLater(
      db.addActivitySubcategory(
        householdId: householdId,
        eventType: EventType.expense,
        nameEn: 'food',
        nameTh: 'อาหารอื่น',
      ),
      throwsA(isA<StateError>()),
    );
  });

  test(
    'custom subcategories are included in household sync snapshots',
    () async {
      const userId = 'subcategory-test-user';
      db.currentUserId = userId;
      final householdId = await db.createLocalHousehold(
        ownerUserId: userId,
        name: 'Test home',
      );
      final categoryId = await db.addActivitySubcategory(
        householdId: householdId,
        eventType: EventType.vetVisit,
        nameEn: 'Dental check',
        nameTh: 'ตรวจฟัน',
      );
      final snapshot = await db.getAllRecordsForUser(userId);
      expect(snapshot.activitySubcategories, hasLength(1));
      expect(snapshot.activitySubcategories.single.id, categoryId);
    },
  );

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

  test('restoreEvent brings back soft-deleted event and addReminder schedules follow-up', () async {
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

  test(
    'updatePet, updateEvent, snoozeReminder, skipReminder, and softDeletePet',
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
    },
  );

  test(
    'exportAllDataAsJson serializes household, pets, events, and reminders',
    () async {
      final householdId = await db.ensureLocalHousehold();
      final petId = await db.addPet(
        householdId: householdId,
        name: 'Mochi',
        species: 'dog',
        photoRef: '/tmp/mochi.jpg',
      );
      await db.addEvent(
        householdId: householdId,
        petId: petId,
        type: EventType.meal,
        title: 'Breakfast',
      );
      await db.addReminder(
        householdId: householdId,
        petId: petId,
        title: 'Rabies booster',
        eventType: EventType.vaccine,
        nextDue: DateTime(2027, 5, 1, 9, 0),
      );

      final raw = await db.exportAllDataAsJson();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;

      expect(decoded['schemaVersion'], AppDatabase.exportSchemaVersion);
      expect((decoded['households'] as List).length, 1);
      expect((decoded['pets'] as List).single['name'], 'Mochi');
      expect((decoded['pets'] as List).single['photoRef'], '/tmp/mochi.jpg');
      expect((decoded['events'] as List).single['title'], 'Breakfast');
      expect((decoded['reminders'] as List).single['title'], 'Rabies booster');
    },
  );

  test('addPet persists breed and adoptionDate', () async {
    final householdId = await db.ensureLocalHousehold();
    final birth = DateTime(2024, 3, 10);
    final adoption = DateTime(2024, 5, 15);
    final petId = await db.addPet(
      householdId: householdId,
      name: 'Mochi',
      species: 'dog',
      breed: 'Shiba Inu',
      birthDate: birth,
      adoptionDate: adoption,
    );

    final pet = await db.watchPet(petId).first;
    expect(pet, isNotNull);
    expect(pet!.breed, 'Shiba Inu');
    expect(pet.birthDate, birth);
    expect(pet.adoptionDate, adoption);
  });

  test(
    'claimLocalDataForUser migrates email-owned records to Google user',
    () async {
      db.currentUserId = 'email:alice@example.com';
      final householdId = await db.ensureLocalHousehold();
      final petId = await db.addPet(
        householdId: householdId,
        name: 'Mochi',
        species: 'dog',
      );
      final eventId = await db.addEvent(
        householdId: householdId,
        petId: petId,
        type: EventType.meal,
        title: 'Breakfast',
      );
      final reminderId = await db.addReminder(
        householdId: householdId,
        petId: petId,
        title: 'Rabies booster',
        eventType: EventType.vaccine,
        nextDue: DateTime(2027, 5, 1, 9, 0),
      );

      await db.claimLocalDataForUser(
        'google-sub-123',
        previousUserId: 'email:alice@example.com',
        claimLocalEmailRecords: true,
      );

      final householdRow = await (db.select(
        db.households,
      )..where((h) => h.id.equals(householdId))).getSingle();
      final petRow = await db.watchPet(petId).first;
      final eventRows = await db.watchTimeline(petId).first;
      final reminderRows = await db.watchUpcomingReminders(householdId).first;

      expect(householdRow.createdBy, 'google-sub-123');
      expect(petRow?.createdBy, 'google-sub-123');
      expect(eventRows.single.id, eventId);
      expect(eventRows.single.createdBy, 'google-sub-123');
      expect(reminderRows.single.id, reminderId);
      expect(reminderRows.single.createdBy, 'google-sub-123');
    },
  );

  test('addEvent and updateEvent persist and replace mediaRef', () async {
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
      title: 'Checkup',
      mediaRef: '/tmp/receipt.jpg',
    );

    final created = (await db.watchTimeline(petId).first).single;
    expect(created.mediaRef, '/tmp/receipt.jpg');

    await db.updateEvent(
      id: eventId,
      petId: petId,
      title: 'Checkup',
      occurredAt: created.occurredAt,
      mediaRef: null,
      updateMedia: true,
    );

    final updated = (await db.watchTimeline(petId).first).single;
    expect(updated.mediaRef, isNull);
  });

  test(
    'updateReminder updates title, category, due date, and repeat cadence',
    () async {
      final householdId = await db.ensureLocalHousehold();
      final petId = await db.addPet(
        householdId: householdId,
        name: 'Mochi',
        species: 'dog',
      );
      final initialDue = DateTime(2027, 3, 1, 9, 0);
      final reminderId = await db.addReminder(
        householdId: householdId,
        petId: petId,
        title: 'Nail trim',
        eventType: EventType.grooming,
        nextDue: initialDue,
        repeatEvery: 1,
        repeatUnit: 'month',
      );

      final updatedDue = DateTime(2027, 4, 15, 9, 0);
      await db.updateReminder(
        id: reminderId,
        petId: petId,
        title: 'Annual Vet Check',
        eventType: EventType.vetVisit,
        subcategoryId: 'checkup',
        nextDue: updatedDue,
        repeatEvery: 1,
        repeatUnit: 'year',
      );

      final row = (await db.watchUpcomingReminders(householdId).first).single;
      expect(row.id, reminderId);
      expect(row.title, 'Annual Vet Check');
      expect(row.eventType, EventType.vetVisit);
      expect(row.subcategoryId, 'checkup');
      expect(row.nextDue, updatedDue);
      expect(row.repeatEvery, 1);
      expect(row.repeatUnit, 'year');
    },
  );

  test('ensureLocalHousehold isolates households per signed-in user', () async {
    db.currentUserId = 'fb:email1@example.com';
    final h1 = await db.ensureLocalHousehold(
      ownerUserId: 'fb:email1@example.com',
    );
    await db.addPet(householdId: h1, name: 'Mochi', species: 'dog');

    db.currentUserId = 'fb:email2@example.com';
    final h2 = await db.ensureLocalHousehold(
      ownerUserId: 'fb:email2@example.com',
    );
    expect(h2, isNot(equals(h1)));
    expect(await db.watchPets(h2).first, isEmpty);

    // Signing back into Email 1 returns the original household and pet.
    db.currentUserId = 'fb:email1@example.com';
    final h1Again = await db.ensureLocalHousehold(
      ownerUserId: 'fb:email1@example.com',
    );
    expect(h1Again, h1);
    final pets1 = await db.watchPets(h1Again).first;
    expect(pets1.length, 1);
    expect(pets1.single.name, 'Mochi');
  });

  test('upsertPetFromRemote applies last-write-wins by updatedAt', () async {
    const userId = 'user-1';
    db.currentUserId = userId;
    final hId = await db.ensureLocalHousehold(ownerUserId: userId);
    final now = DateTime(2026, 12, 11, 10, 0);

    final initialPet = Pet(
      id: 'pet-lww-1',
      householdId: hId,
      name: 'Local Name',
      species: 'dog',
      breed: null,
      birthDate: null,
      adoptionDate: null,
      sizeClass: 'medium',
      foodPortion: 'medium',
      microchip: null,
      photoRef: null,
      notes: null,
      createdBy: userId,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
    );
    await db.upsertPetFromRemote(initialPet);
    expect((await db.watchPet('pet-lww-1').first)?.name, 'Local Name');

    // Older remote update should be ignored.
    await db.upsertPetFromRemote(
      initialPet.copyWith(
        name: 'Stale Remote',
        updatedAt: now.subtract(const Duration(minutes: 5)),
      ),
    );
    expect((await db.watchPet('pet-lww-1').first)?.name, 'Local Name');

    // Newer remote update should overwrite.
    await db.upsertPetFromRemote(
      initialPet.copyWith(
        name: 'Newer Remote',
        updatedAt: now.add(const Duration(minutes: 5)),
      ),
    );
    expect((await db.watchPet('pet-lww-1').first)?.name, 'Newer Remote');
  });

  test(
    'watchPets orders pets by creation time so new pets appear under latest',
    () async {
      final hId = await db.ensureLocalHousehold();
      await db.addPet(householdId: hId, name: 'Zara', species: 'dog');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await db.addPet(householdId: hId, name: 'Alpha', species: 'cat');

      final list = await db.watchPets(hId).first;
      expect(list.map((p) => p.name).toList(), ['Zara', 'Alpha']);
    },
  );

  test('claimLocalDataForUser migrates activity_subcategories and soft-deleted rows, and export includes mediaRef', () async {
    db.currentUserId = 'email:alice@example.com';
    final hId = await db.ensureLocalHousehold();
    final petId = await db.addPet(
      householdId: hId,
      name: 'Mochi',
      species: 'dog',
    );
    final subId = await db.addActivitySubcategory(
      householdId: hId,
      eventType: EventType.vetVisit,
      nameEn: 'Dental',
      nameTh: 'ทำฟัน',
    );
    final activeEventId = await db.addEvent(
      householdId: hId,
      petId: petId,
      type: EventType.vetVisit,
      title: 'Checkup',
      mediaRef: 'data:image/png;base64,AAAA',
    );
    final deletedEventId = await db.addEvent(
      householdId: hId,
      petId: petId,
      type: EventType.note,
      title: 'Deleted Note',
    );
    await db.softDeleteEvent(deletedEventId);

    db.currentUserId = 'google-uid-1';
    await db.claimLocalDataForUser(
      'google-uid-1',
      previousUserId: 'email:alice@example.com',
      claimLocalEmailRecords: true,
    );

    final sub = await db.getActivitySubcategory(subId);
    expect(sub?.createdBy, 'google-uid-1');

    final deletedRow = await (db.select(
      db.events,
    )..where((e) => e.id.equals(deletedEventId))).getSingle();
    expect(deletedRow.createdBy, 'google-uid-1');

    final exported =
        jsonDecode(await db.exportAllDataAsJson()) as Map<String, dynamic>;
    final exportedEvents = exported['events'] as List<dynamic>;
    final activeExport = exportedEvents.cast<Map<String, dynamic>>().firstWhere(
      (e) => e['id'] == activeEventId,
    );
    expect(activeExport['mediaRef'], 'data:image/png;base64,AAAA');
  });

  test('upsertPetFromRemote ignores sub-second differences on the same Unix second', () async {
    const userId = 'user-1';
    db.currentUserId = userId;
    final hId = await db.ensureLocalHousehold(ownerUserId: userId);
    final base = DateTime.utc(2026, 12, 11, 10, 0, 5, 0);

    final localPet = Pet(
      id: 'pet-sec-1',
      householdId: hId,
      name: 'Local Name',
      species: 'dog',
      foodPortion: 'medium',
      createdBy: userId,
      createdAt: base,
      updatedAt: base,
    );
    await db.upsertPetFromRemote(localPet);

    // Same second with +500ms should NOT overwrite local.
    await db.upsertPetFromRemote(
      localPet.copyWith(
        name: 'Same-Second Remote',
        updatedAt: base.add(const Duration(milliseconds: 500)),
      ),
    );
    expect((await db.watchPet('pet-sec-1').first)?.name, 'Local Name');

    // Next whole second (+1000ms) SHOULD overwrite local.
    await db.upsertPetFromRemote(
      localPet.copyWith(
        name: 'Next-Second Remote',
        updatedAt: base.add(const Duration(seconds: 1)),
      ),
    );
    expect((await db.watchPet('pet-sec-1').first)?.name, 'Next-Second Remote');
  });
}

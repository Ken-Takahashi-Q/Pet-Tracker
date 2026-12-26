import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/core/widgets/pet_photo_image.dart';
import 'package:pet_tracker/core/widgets/photo_crop_ref.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/local_media_cache.dart';
import 'package:pet_tracker/data/local/tables.dart';
import 'package:pet_tracker/data/remote/media_store.dart';

void main() {
  const samplePngDataUrl =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC';

  test('schema v8 creates core indexes on households, pets, events, and reminders', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final rows = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
        .get();
    final names = {for (final r in rows) r.read<String>('name')};

    for (final expected in const <String>[
      'activity_subcategories_household_type_idx',
      'households_owner_deleted_created_idx',
      'pets_household_deleted_created_idx',
      'pets_household_updated_idx',
      'events_household_deleted_occurred_idx',
      'events_pet_deleted_occurred_idx',
      'events_pet_type_deleted_occurred_idx',
      'events_household_type_deleted_occurred_idx',
      'events_household_expense_idx',
      'events_group_deleted_idx',
      'events_reminder_deleted_created_idx',
      'events_household_updated_idx',
      'reminders_household_status_deleted_due_idx',
      'reminders_pet_deleted_idx',
      'reminders_household_updated_idx',
    ]) {
      expect(names, contains(expected), reason: 'Missing index $expected');
    }
  });

  test('targeted queries, delta sync snapshot, and expired tombstone purge work accurately', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    const uid = 'u-perf';
    db.currentUserId = uid;
    final hId = await db.ensureLocalHousehold(ownerUserId: uid);
    final pet1 = await db.addPet(householdId: hId, name: 'Mochi', species: 'dog');
    final pet2 = await db.addPet(householdId: hId, name: 'Luna', species: 'cat');

    expect(await db.hasAnyPetsForUser(uid), isTrue);
    expect(await db.hasAnyPetsInHousehold(hId), isTrue);
    expect(await db.hasAnyPetsForUser('other-user'), isFalse);

    final now = DateTime.now();
    final oldDate = now.subtract(const Duration(days: 120));

    // Old event (outside care window and originally saved 120 days ago)
    await db.into(db.events).insert(
          EventsCompanion.insert(
            id: 'old-meal-evt',
            householdId: hId,
            petId: pet1,
            type: EventType.meal,
            title: 'Old Meal',
            occurredAt: oldDate,
            createdAt: oldDate,
            updatedAt: oldDate,
          ),
        );
    // Today event (inside care window)
    await db.addEvent(
      householdId: hId,
      petId: pet1,
      type: EventType.water,
      title: 'Today Water',
      occurredAt: now,
    );
    // Expense event
    await db.addEvent(
      householdId: hId,
      petId: pet2,
      type: EventType.expense,
      title: 'Food Bag',
      amountMinor: 50000,
      currency: 'THB',
      occurredAt: oldDate,
    );
    // Future scheduled event
    final futureEventId = await db.addEvent(
      householdId: hId,
      petId: pet1,
      type: EventType.vetVisit,
      title: 'Upcoming Checkup',
      occurredAt: now.add(const Duration(days: 3)),
    );
    // Overdue scheduled event (occurredAt > updatedAt + 5s)
    await db.into(db.events).insert(
          EventsCompanion.insert(
            id: 'overdue-evt',
            householdId: hId,
            petId: pet1,
            type: EventType.medication,
            title: 'Overdue Pill',
            occurredAt: now.subtract(const Duration(minutes: 10)),
            createdAt: now.subtract(const Duration(hours: 2)),
            updatedAt: now.subtract(const Duration(hours: 2)),
          ),
        );
    // Old soft-deleted tombstone event (>90 days)
    await db.into(db.events).insert(
          EventsCompanion.insert(
            id: 'old-tombstone',
            householdId: hId,
            petId: pet1,
            type: EventType.note,
            title: 'Deleted Note',
            occurredAt: oldDate,
            createdAt: oldDate,
            updatedAt: oldDate,
            deletedAt: Value(oldDate),
          ),
        );
    // Recent soft-deleted tombstone (should NOT be purged)
    await db.into(db.events).insert(
          EventsCompanion.insert(
            id: 'recent-tombstone',
            householdId: hId,
            petId: pet1,
            type: EventType.note,
            title: 'Recent Deleted',
            occurredAt: now.subtract(const Duration(days: 5)),
            createdAt: now.subtract(const Duration(days: 5)),
            updatedAt: now.subtract(const Duration(days: 5)),
            deletedAt: Value(now.subtract(const Duration(days: 5))),
          ),
        );

    expect(await db.watchPetEventCount(pet1).first, 4);
    expect(await db.watchPetEventCount(pet2).first, 1);

    final expensesAll = await db.watchExpenseEvents(householdId: hId).first;
    expect(expensesAll.map((e) => e.title).toList(), ['Food Bag']);
    final expensesPet1 = await db
        .watchExpenseEvents(householdId: hId, petId: pet1)
        .first;
    expect(expensesPet1, isEmpty);

    final pending = await db.watchPendingScheduledEvents(hId).first;
    expect(
      pending.map((e) => e.id).toSet(),
      containsAll(['overdue-evt', futureEventId]),
    );
    expect(pending.any((e) => e.title == 'Old Meal'), isFalse);

    final careWindow = await db
        .watchCareWindowEvents(householdId: hId, anchorDate: now)
        .first;
    expect(careWindow.any((e) => e.title == 'Today Water'), isTrue);
    expect(careWindow.any((e) => e.title == 'Old Meal'), isFalse);

    // Delta snapshot keeps all households/pets while filtering events by updatedAt.
    final delta = await db.getRecordsForUserUpdatedSince(
      uid,
      now.subtract(const Duration(minutes: 30)),
    );
    expect(delta.households.map((h) => h.id), [hId]);
    expect(delta.pets.length, 2);
    expect(delta.events.any((e) => e.id == 'old-tombstone'), isFalse);
    expect(delta.events.any((e) => e.title == 'Today Water'), isTrue);

    // Purge expired tombstones removes only old tombstone.
    final purged = await db.purgeExpiredTombstones();
    expect(purged, 1);
    final allIds = (await db.select(db.events).get()).map((e) => e.id).toSet();
    expect(allIds, isNot(contains('old-tombstone')));
    expect(allIds, contains('recent-tombstone'));
  });

  test('LocalMediaCache offloads photos to disk, preserves crop, exports inline, and prunes orphans', () async {
    final tmpDir = await Directory.systemTemp.createTemp('pet_tracker_media_');
    setDebugMediaCacheDirectory(tmpDir.path);
    addTearDown(() async {
      setDebugMediaCacheDirectory(null);
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    db.currentUserId = 'u-media';

    final crop = const NormalizedCropRect(
      left: 0.1,
      top: 0.2,
      width: 0.6,
      height: 0.5,
    );
    final croppedDataUrl = withPhotoCropFragment(samplePngDataUrl, crop);

    final hId = await db.ensureLocalHousehold(ownerUserId: 'u-media');
    final petId = await db.addPet(
      householdId: hId,
      name: 'Mochi',
      species: 'dog',
      photoRef: samplePngDataUrl,
    );
    final eventId = await db.addEvent(
      householdId: hId,
      petId: petId,
      type: EventType.milestone,
      title: 'First Walk',
      mediaRef: croppedDataUrl,
    );

    final pet = await db.watchPet(petId).first;
    final event = (await db.watchTimeline(petId).first).singleWhere(
      (e) => e.id == eventId,
    );

    expect(pet?.photoRef, isNotNull);
    expect(pet!.photoRef!.startsWith('data:'), isFalse);
    expect(isExistingManagedMediaFile(pet.photoRef!), isTrue);

    expect(event.mediaRef, isNotNull);
    expect(event.mediaRef!.startsWith('data:'), isFalse);
    expect(parsePhotoCropFragment(event.mediaRef!), crop);
    expect(isExistingManagedMediaFile(event.mediaRef!), isTrue);

    // Canonical matches original inline data URL (including #crop=).
    expect(MediaStore.canonical(event.mediaRef!), MediaStore.canonical(croppedDataUrl));
    final idx = MediaStore.index([event.mediaRef]);
    expect(idx.containsKey(extractManagedMediaHash(event.mediaRef!)), isTrue);

    // readPetPhotoBytes reads the managed disk file directly.
    final bytes = await readPetPhotoBytes(event.mediaRef!);
    expect(bytes, isNotNull);
    expect(bytes, UriData.parse(samplePngDataUrl).contentAsBytes());

    // exportAllDataAsJson re-inlines disk files back to data: URLs.
    final exported =
        jsonDecode(await db.exportAllDataAsJson()) as Map<String, dynamic>;
    final exportedPet = (exported['pets'] as List).single as Map<String, dynamic>;
    final exportedEvent =
        (exported['events'] as List).single as Map<String, dynamic>;
    expect(exportedPet['photoRef'], samplePngDataUrl);
    expect(exportedEvent['mediaRef'], croppedDataUrl);

    // Pruning removes unreferenced files while keeping referenced ones.
    final mediaDir = Directory('${tmpDir.path}${Platform.pathSeparator}pet_media');
    final orphanHash = '0' * 40;
    final orphanFile = File(
      '${mediaDir.path}${Platform.pathSeparator}$orphanHash.jpg',
    );
    await orphanFile.writeAsBytes([1, 2, 3]);
    expect(await orphanFile.exists(), isTrue);

    await db.pruneOrphanedLocalMediaFiles();
    expect(await orphanFile.exists(), isFalse);
    expect(isExistingManagedMediaFile(pet.photoRef!), isTrue);
  });

  testWidgets('computeDecodeCacheWidth scales up proportionally for cropped regions', (tester) async {
    int? uncroppedWidth;
    int? croppedWidth;
    final crop = const NormalizedCropRect(
      left: 0.25,
      top: 0.25,
      width: 0.5,
      height: 0.5,
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 2.0),
        child: Builder(
          builder: (context) {
            uncroppedWidth = computeDecodeCacheWidth(context, 200);
            croppedWidth = computeDecodeCacheWidth(context, 200, crop: crop);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(uncroppedWidth, 400);
    expect(croppedWidth, 800);
  });
}

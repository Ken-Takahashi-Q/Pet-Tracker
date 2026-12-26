import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/widgets/photo_viewer.dart';
import '../../domain/activity_subcategory.dart';
import '../../domain/meal.dart';
import '../../domain/reminder_schedule.dart';
import 'local_media_cache.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [Households, Pets, Events, Reminders])
class AppDatabase extends _$AppDatabase {
  AppDatabase()
    : super(
        driftDatabase(
          name: 'pet_timeline',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );

  /// For tests: pass an in-memory executor.
  AppDatabase.forTesting(super.executor);

  /// Version of the portable JSON export format (independent of SQLite schema).
  static const int exportSchemaVersion = 5;

  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement('''
        CREATE TABLE activity_subcategories (
          id TEXT PRIMARY KEY NOT NULL,
          household_id TEXT NOT NULL,
          event_type TEXT NOT NULL,
          name_en TEXT NOT NULL,
          name_th TEXT NOT NULL,
          created_by TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT,
          FOREIGN KEY (household_id) REFERENCES households(id) ON DELETE CASCADE
        )
      ''');
      await customStatement('''
        CREATE INDEX activity_subcategories_household_type_idx
        ON activity_subcategories(household_id, event_type, deleted_at)
      ''');
      await _createCoreIndexes();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        final cols = await customSelect('PRAGMA table_info(events)').get();
        final colNames = {for (final row in cols) row.read<String>('name')};
        if (!colNames.contains('group_id')) {
          await m.addColumn(events, events.groupId);
        }
      }
      if (from < 3) {
        final cols = await customSelect('PRAGMA table_info(reminders)').get();
        final colNames = {for (final row in cols) row.read<String>('name')};
        if (!colNames.contains('lead_minutes')) {
          await m.addColumn(reminders, reminders.leadMinutes);
        }
        if (!colNames.contains('note')) {
          await m.addColumn(reminders, reminders.note);
        }
      }
      if (from < 6) {
        final cols = await customSelect('PRAGMA table_info(pets)').get();
        final colNames = {for (final row in cols) row.read<String>('name')};
        if (!colNames.contains('gender')) {
          await m.addColumn(pets, pets.gender);
        }
        if (!colNames.contains('passed_away_at')) {
          await m.addColumn(pets, pets.passedAwayAt);
        }
        if (!colNames.contains('memorial_note')) {
          await m.addColumn(pets, pets.memorialNote);
        }
      }
      if (from < 7) {
        await customStatement('''
          CREATE TABLE IF NOT EXISTS activity_subcategories (
            id TEXT PRIMARY KEY NOT NULL,
            household_id TEXT NOT NULL,
            event_type TEXT NOT NULL,
            name_en TEXT NOT NULL,
            name_th TEXT NOT NULL,
            created_by TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT,
            FOREIGN KEY (household_id) REFERENCES households(id) ON DELETE CASCADE
          )
        ''');
        await customStatement('''
          CREATE INDEX IF NOT EXISTS activity_subcategories_household_type_idx
          ON activity_subcategories(household_id, event_type, deleted_at)
        ''');
      }
      if (from < 8) {
        await _createCoreIndexes();
      }
    },
  );

  Future<void> _createCoreIndexes() async {
    const statements = <String>[
      'CREATE INDEX IF NOT EXISTS households_owner_deleted_created_idx ON households(created_by, deleted_at, created_at)',
      'CREATE INDEX IF NOT EXISTS pets_household_deleted_created_idx ON pets(household_id, deleted_at, created_at)',
      'CREATE INDEX IF NOT EXISTS pets_household_updated_idx ON pets(household_id, updated_at)',
      'CREATE INDEX IF NOT EXISTS events_household_deleted_occurred_idx ON events(household_id, deleted_at, occurred_at DESC)',
      'CREATE INDEX IF NOT EXISTS events_pet_deleted_occurred_idx ON events(pet_id, deleted_at, occurred_at DESC)',
      'CREATE INDEX IF NOT EXISTS events_pet_type_deleted_occurred_idx ON events(pet_id, type, deleted_at, occurred_at DESC)',
      'CREATE INDEX IF NOT EXISTS events_household_type_deleted_occurred_idx ON events(household_id, type, deleted_at, occurred_at DESC)',
      'CREATE INDEX IF NOT EXISTS events_household_expense_idx ON events(household_id, deleted_at, occurred_at DESC) WHERE amount_minor > 0',
      'CREATE INDEX IF NOT EXISTS events_group_deleted_idx ON events(group_id, deleted_at)',
      'CREATE INDEX IF NOT EXISTS events_reminder_deleted_created_idx ON events(reminder_id, deleted_at, created_at DESC)',
      'CREATE INDEX IF NOT EXISTS events_household_updated_idx ON events(household_id, updated_at)',
      'CREATE INDEX IF NOT EXISTS reminders_household_status_deleted_due_idx ON reminders(household_id, status, deleted_at, next_due)',
      'CREATE INDEX IF NOT EXISTS reminders_pet_deleted_idx ON reminders(pet_id, deleted_at)',
      'CREATE INDEX IF NOT EXISTS reminders_household_updated_idx ON reminders(household_id, updated_at)',
    ];
    for (final sql in statements) {
      await customStatement(sql);
    }
  }

  static const _uuid = Uuid();

  /// Active signed-in user ID stamped onto newly created local records.
  String? currentUserId;

  final StreamController<void> _localChangesController =
      StreamController<void>.broadcast();
  final StreamController<void> _subcategoryChangesController =
      StreamController<void>.broadcast();

  /// Emits whenever a local mutation occurs that should be pushed to remote sync.
  Stream<void> get localChanges => _localChangesController.stream;

  void _notifyLocalChange() {
    if (!_localChangesController.isClosed) {
      _localChangesController.add(null);
    }
  }

  void _notifySubcategoryChange() {
    if (!_subcategoryChangesController.isClosed) {
      _subcategoryChangesController.add(null);
    }
  }

  /// Refreshes active Drift table streams after another isolate (e.g. Android
  /// Home Screen Widget background callback) wrote directly to SQLite.
  void refreshFromExternalChanges({bool triggerRemoteSync = false}) {
    markTablesUpdated({events, pets, reminders});
    if (triggerRemoteSync) {
      _notifyLocalChange();
    }
  }

  @override
  Future<void> close() async {
    await _localChangesController.close();
    await _subcategoryChangesController.close();
    return super.close();
  }

  /// Ensures an active local household exists for [ownerUserId] (or [currentUserId]).
  Future<String> ensureLocalHousehold({String? ownerUserId}) async {
    final effectiveOwner = ownerUserId ?? currentUserId;
    final query = select(households)..where((h) => h.deletedAt.isNull());
    if (effectiveOwner != null && effectiveOwner.isNotEmpty) {
      query.where((h) => h.createdBy.equals(effectiveOwner));
    } else {
      query.where((h) => h.createdBy.isNull());
    }
    final existing =
        await (query
              ..orderBy([(h) => OrderingTerm.asc(h.createdAt)])
              ..limit(1))
            .getSingleOrNull();
    if (existing != null) return existing.id;

    final now = DateTime.now();
    final id = _uuid.v4();
    await into(households).insert(
      HouseholdsCompanion.insert(
        id: id,
        name: 'My household',
        createdBy: Value(effectiveOwner),
        createdAt: now,
        updatedAt: now,
      ),
    );
    _notifyLocalChange();
    return id;
  }

  /// Always creates a new household owned by [ownerUserId], unlike
  /// [ensureLocalHousehold], which reuses the existing one.
  Future<String> createLocalHousehold({
    required String ownerUserId,
    required String name,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    await into(households).insert(
      HouseholdsCompanion.insert(
        id: id,
        name: name,
        createdBy: Value(ownerUserId),
        createdAt: now,
        updatedAt: now,
      ),
    );
    _notifyLocalChange();
    return id;
  }

  /// Returns the oldest active household ID owned by [ownerUserId], or `null`
  /// if none exists locally yet (without creating a new household).
  Future<String?> findFirstOwnedHouseholdId(String ownerUserId) async {
    if (ownerUserId.isEmpty) return null;
    final existing =
        await (select(households)
              ..where(
                (h) => h.deletedAt.isNull() & h.createdBy.equals(ownerUserId),
              )
              ..orderBy([(h) => OrderingTerm.asc(h.createdAt)])
              ..limit(1))
            .getSingleOrNull();
    return existing?.id;
  }

  /// Returns all active households owned by [ownerUserId], oldest first.
  Future<List<Household>> getOwnedHouseholds(String ownerUserId) async {
    if (ownerUserId.isEmpty) return const <Household>[];
    return (select(households)
          ..where((h) => h.deletedAt.isNull() & h.createdBy.equals(ownerUserId))
          ..orderBy([(h) => OrderingTerm.asc(h.createdAt)]))
        .get();
  }

  /// Erases all cached local records in foreign-key-safe order
  /// without emitting local-change sync notifications.
  Future<void> clearAllLocalData() async {
    await transaction(() async {
      await customStatement('DELETE FROM activity_subcategories');
      _notifySubcategoryChange();
      await delete(reminders).go();
      await delete(events).go();
      await delete(pets).go();
      await delete(households).go();
    });
    await clearAllManagedMediaFiles();
  }

  /// Erases cached local records owned by [userId] (used on account deletion).
  Future<void> clearLocalDataForUser(String userId) async {
    if (userId.isEmpty) return;
    await transaction(() async {
      final ownedHouseholds = await (select(
        households,
      )..where((h) => h.createdBy.equals(userId))).get();
      final householdIds = {for (final h in ownedHouseholds) h.id};
      if (householdIds.isNotEmpty) {
        await customStatement(
          'DELETE FROM activity_subcategories WHERE household_id IN (${List.filled(householdIds.length, '?').join(',')})',
          householdIds.toList(),
        );
        _notifySubcategoryChange();
        await (delete(
          reminders,
        )..where((r) => r.householdId.isIn(householdIds))).go();
        await (delete(
          events,
        )..where((e) => e.householdId.isIn(householdIds))).go();
        await (delete(
          pets,
        )..where((p) => p.householdId.isIn(householdIds))).go();
        await (delete(households)..where((h) => h.id.isIn(householdIds))).go();
      }
    });
    await pruneOrphanedLocalMediaFiles();
  }

  /// Removes managed media files on disk that are no longer referenced by any
  /// local pet or event row (including soft-deleted rows still pending sync).
  Future<void> pruneOrphanedLocalMediaFiles() async {
    final activeHashes = <String>{};
    final petRows = await customSelect(
      'SELECT photo_ref FROM pets WHERE photo_ref IS NOT NULL',
    ).get();
    for (final row in petRows) {
      final raw = row.readNullable<String>('photo_ref');
      for (final ref in decodeEventMediaRefs(raw)) {
        final hash = extractManagedMediaHash(ref);
        if (hash != null) activeHashes.add(hash);
      }
    }
    final eventRows = await customSelect(
      'SELECT media_ref FROM events WHERE media_ref IS NOT NULL',
    ).get();
    for (final row in eventRows) {
      final raw = row.readNullable<String>('media_ref');
      for (final ref in decodeEventMediaRefs(raw)) {
        final hash = extractManagedMediaHash(ref);
        if (hash != null) activeHashes.add(hash);
      }
    }
    await pruneUnreferencedManagedMediaFiles(activeHashes);
  }

  /// Permanently removes soft-deleted tombstone rows older than [maxAge]
  /// without emitting local-change sync notifications.
  Future<int> purgeExpiredTombstones({
    Duration maxAge = const Duration(days: 90),
  }) async {
    final cutoff = DateTime.now().subtract(maxAge);
    final cutoffIso = cutoff.toUtc().toIso8601String();
    var removed = 0;
    await transaction(() async {
      removed += await customUpdate(
        'DELETE FROM activity_subcategories WHERE deleted_at IS NOT NULL AND deleted_at < ?',
        variables: [Variable.withString(cutoffIso)],
      );
      removed += await (delete(reminders)
            ..where(
              (r) =>
                  r.deletedAt.isNotNull() &
                  r.deletedAt.isSmallerThanValue(cutoff),
            ))
          .go();
      removed += await (delete(events)
            ..where(
              (e) =>
                  e.deletedAt.isNotNull() &
                  e.deletedAt.isSmallerThanValue(cutoff),
            ))
          .go();
    });
    return removed;
  }

  /// Atomically claims existing local/email-owned records for [userId] so
  /// linking or signing in with Google later preserves all data for sync.
  Future<void> claimLocalDataForUser(
    String userId, {
    String? previousUserId,
    bool claimLocalEmailRecords = false,
    bool notify = true,
  }) async {
    await transaction(() async {
      final now = DateTime.now();

      Expression<bool> matches(GeneratedColumn<String> col) {
        var expr = col.isNull();
        if (previousUserId != null && previousUserId.isNotEmpty) {
          expr = expr | col.equals(previousUserId);
        }
        if (claimLocalEmailRecords) {
          expr = expr | col.like('email:%');
        }
        return expr;
      }

      await (update(households)..where((h) => matches(h.createdBy))).write(
        HouseholdsCompanion(createdBy: Value(userId), updatedAt: Value(now)),
      );

      await (update(pets)..where((p) => matches(p.createdBy))).write(
        PetsCompanion(createdBy: Value(userId), updatedAt: Value(now)),
      );

      await (update(events)..where((e) => matches(e.createdBy))).write(
        EventsCompanion(createdBy: Value(userId), updatedAt: Value(now)),
      );

      await (update(reminders)..where((r) => matches(r.createdBy))).write(
        RemindersCompanion(createdBy: Value(userId), updatedAt: Value(now)),
      );

      final subConds = <String>['created_by IS NULL'];
      final subArgs = <Object?>[userId, now.toUtc().toIso8601String()];
      if (previousUserId != null && previousUserId.isNotEmpty) {
        subConds.add('created_by = ?');
        subArgs.add(previousUserId);
      }
      if (claimLocalEmailRecords) {
        subConds.add("created_by LIKE 'email:%'");
      }
      await customStatement(
        'UPDATE activity_subcategories SET created_by = ?, updated_at = ? WHERE (${subConds.join(' OR ')})',
        subArgs,
      );
      _notifySubcategoryChange();
    });
    if (notify) {
      _notifyLocalChange();
    }
  }

  Future<String> addPet({
    required String householdId,
    required String name,
    String? gender,
    required String species,
    String? breed,
    DateTime? birthDate,
    DateTime? adoptionDate,
    String? sizeClass,
    String foodPortion = 'medium',
    String? photoRef,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final storedPhotoRef = await offloadMediaRefsToDisk(photoRef);
    await into(pets).insert(
      PetsCompanion.insert(
        id: id,
        householdId: householdId,
        name: name,
        gender: Value(gender),
        species: species,
        breed: Value(breed),
        birthDate: Value(birthDate),
        adoptionDate: Value(adoptionDate),
        sizeClass: Value(sizeClass),
        foodPortion: Value(foodPortion),
        photoRef: Value(storedPhotoRef),
        createdBy: Value(currentUserId),
        createdAt: now,
        updatedAt: now,
      ),
    );
    _notifyLocalChange();
    return id;
  }

  /// Inserts starter care reminders based on species when enabled in Create Pet.
  Future<void> addSuggestedReminders({
    required String householdId,
    required String petId,
    required String species,
  }) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 9, 0);
    final normalized = species.trim().toLowerCase();

    final starters = <RemindersCompanion>[];
    if (normalized == 'dog' || normalized == 'cat') {
      starters.addAll([
        RemindersCompanion.insert(
          id: _uuid.v4(),
          householdId: householdId,
          petId: petId,
          title: 'Flea and tick treatment',
          eventType: EventType.medication,
          subtype: const Value('flea_tick'),
          anchor: today,
          repeatEvery: const Value(1),
          repeatUnit: const Value('month'),
          nextDue: today,
          status: ReminderStatus.active,
          createdBy: Value(currentUserId),
          createdAt: now,
          updatedAt: now,
        ),
        RemindersCompanion.insert(
          id: _uuid.v4(),
          householdId: householdId,
          petId: petId,
          title: 'Rabies booster',
          eventType: EventType.vaccine,
          subtype: const Value('rabies'),
          anchor: today.add(const Duration(days: 5)),
          repeatEvery: const Value(1),
          repeatUnit: const Value('year'),
          nextDue: today.add(const Duration(days: 5)),
          leadDays: const Value(7),
          status: ReminderStatus.active,
          createdBy: Value(currentUserId),
          createdAt: now,
          updatedAt: now,
        ),
      ]);
    } else {
      starters.add(
        RemindersCompanion.insert(
          id: _uuid.v4(),
          householdId: householdId,
          petId: petId,
          title: 'Wellness checkup',
          eventType: EventType.vetVisit,
          subtype: const Value('checkup'),
          anchor: today.add(const Duration(days: 7)),
          repeatEvery: const Value(1),
          repeatUnit: const Value('year'),
          nextDue: today.add(const Duration(days: 7)),
          leadDays: const Value(3),
          status: ReminderStatus.active,
          createdBy: Value(currentUserId),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    await batch((b) => b.insertAll(reminders, starters));
    _notifyLocalChange();
  }

  Future<String> addEvent({
    required String householdId,
    required String petId,
    required EventType type,
    required String title,
    String? subcategoryId,
    DateTime? occurredAt,
    String? note,
    double? value,
    int? amountMinor,
    String? currency,
    String? mediaRef,
    String? reminderId,
    String? groupId,
    bool notify = true,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final storedMediaRef = await offloadMediaRefsToDisk(mediaRef);
    await into(events).insert(
      EventsCompanion.insert(
        id: id,
        householdId: householdId,
        petId: petId,
        type: type,
        subtype: Value(subcategoryId),
        occurredAt: occurredAt ?? now,
        title: title,
        note: Value(note),
        value: Value(value),
        amountMinor: Value(amountMinor),
        currency: Value(currency),
        mediaRef: Value(storedMediaRef),
        reminderId: Value(reminderId),
        groupId: Value(groupId),
        createdBy: Value(currentUserId),
        createdAt: now,
        updatedAt: now,
      ),
    );
    if (notify) _notifyLocalChange();
    return id;
  }

  /// Timeline feed for one pet, newest first, excluding soft-deleted rows.
  Stream<List<Event>> watchTimeline(String petId) {
    return (select(events)
          ..where((e) => e.petId.equals(petId) & e.deletedAt.isNull())
          ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
        .watch();
  }

  /// Timeline feed across all pets in a household ('All pets' filter).
  Stream<List<Event>> watchAllTimeline(String householdId) {
    return (select(events)
          ..where(
            (e) => e.householdId.equals(householdId) & e.deletedAt.isNull(),
          )
          ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
        .watch();
  }

  /// Counts non-deleted events for [petId] using SQL COUNT(*).
  Stream<int> watchPetEventCount(String petId) {
    final countExpr = events.id.count();
    final query = selectOnly(events)
      ..addColumns([countExpr])
      ..where(events.petId.equals(petId) & events.deletedAt.isNull());
    return query.watchSingle().map((row) => row.read(countExpr) ?? 0);
  }

  /// Non-deleted expense events (`amountMinor > 0`), newest first.
  Stream<List<Event>> watchExpenseEvents({
    required String householdId,
    String? petId,
  }) {
    final query = select(events)
      ..where(
        (e) =>
            (petId != null
                ? e.petId.equals(petId)
                : e.householdId.equals(householdId)) &
            e.deletedAt.isNull() &
            e.amountMinor.isBiggerThanValue(0),
      )
      ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]);
    return query.watch();
  }

  /// Non-deleted weight events across [householdId], newest first.
  Stream<List<Event>> watchHouseholdWeightEvents(String householdId) {
    return (select(events)
          ..where(
            (e) =>
                e.householdId.equals(householdId) &
                e.type.equalsValue(EventType.weight) &
                e.deletedAt.isNull(),
          )
          ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
        .watch();
  }

  /// Pending scheduled events (future, scheduled ahead of last save, or updated
  /// today so Undo / completed-today matching keeps working) without scanning
  /// the entire historical timeline.
  Stream<List<Event>> watchPendingScheduledEvents(String householdId) {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    return (select(events)
          ..where(
            (e) =>
                e.householdId.equals(householdId) &
                e.deletedAt.isNull() &
                e.reminderId.isNull() &
                (e.occurredAt.isBiggerOrEqualValue(startOfToday) |
                    const CustomExpression<bool>(
                      'occurred_at > updated_at + 5',
                    ) |
                    e.updatedAt.isBiggerOrEqualValue(startOfToday)),
          )
          ..orderBy([(e) => OrderingTerm.asc(e.occurredAt)]))
        .watch();
  }

  /// Events in a bounded day window around [anchorDate] for the swipeable
  /// Today care card (`-7d .. +2d`).
  Stream<List<Event>> watchCareWindowEvents({
    required String householdId,
    required DateTime anchorDate,
  }) {
    final start = DateTime(anchorDate.year, anchorDate.month, anchorDate.day - 7);
    final end = DateTime(anchorDate.year, anchorDate.month, anchorDate.day + 2);
    return (select(events)
          ..where(
            (e) =>
                e.householdId.equals(householdId) &
                e.deletedAt.isNull() &
                e.occurredAt.isBiggerOrEqualValue(start) &
                e.occurredAt.isSmallerThanValue(end),
          )
          ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
        .watch();
  }

  Stream<List<Pet>> watchPets(String householdId) {
    return (select(pets)
          ..where(
            (p) => p.householdId.equals(householdId) & p.deletedAt.isNull(),
          )
          ..orderBy([(p) => OrderingTerm.asc(p.createdAt)]))
        .watch();
  }

  /// Streams a single non-deleted pet by ID.
  Stream<Pet?> watchPet(String petId) {
    return (select(pets)
          ..where((p) => p.id.equals(petId) & p.deletedAt.isNull())
          ..limit(1))
        .watchSingleOrNull();
  }

  /// Updates an existing pet's profile details.
  Future<void> updatePet({
    required String id,
    required String name,
    String? gender,
    required String species,
    String? breed,
    DateTime? birthDate,
    DateTime? adoptionDate,
    String? sizeClass,
    String? microchip,
    String? notes,
    String? memorialNote,
    bool updateMemorialNote = false,
    String? photoRef,
    bool updatePhoto = false,
  }) async {
    final storedPhotoRef = updatePhoto
        ? await offloadMediaRefsToDisk(photoRef)
        : null;
    await (update(pets)..where((p) => p.id.equals(id))).write(
      PetsCompanion(
        name: Value(name),
        gender: Value(gender),
        species: Value(species),
        breed: Value(breed),
        birthDate: Value(birthDate),
        adoptionDate: Value(adoptionDate),
        sizeClass: Value(sizeClass),
        microchip: Value(microchip),
        notes: Value(notes),
        memorialNote: updateMemorialNote
            ? Value(memorialNote)
            : const Value.absent(),
        photoRef: updatePhoto ? Value(storedPhotoRef) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalChange();
  }

  /// Marks a pet as passed away and pauses its active reminders atomically.
  Future<void> markPetPassedAway({
    required String petId,
    required DateTime passedAwayAt,
    String? memorialNote,
  }) async {
    await transaction(() async {
      final now = DateTime.now();
      await (update(pets)..where((p) => p.id.equals(petId))).write(
        PetsCompanion(
          passedAwayAt: Value(passedAwayAt),
          memorialNote: Value(memorialNote),
          updatedAt: Value(now),
        ),
      );
      await (update(
        reminders,
      )..where((r) => r.petId.equals(petId) & r.deletedAt.isNull())).write(
        RemindersCompanion(
          status: const Value(ReminderStatus.paused),
          updatedAt: Value(now),
        ),
      );
    });
    _notifyLocalChange();
  }

  /// Restores a pet from memorial status and reactivates its paused reminders.
  Future<void> restorePetFromMemorial(String petId) async {
    await transaction(() async {
      final now = DateTime.now();
      await (update(pets)..where((p) => p.id.equals(petId))).write(
        PetsCompanion(
          passedAwayAt: const Value(null),
          memorialNote: const Value(null),
          updatedAt: Value(now),
        ),
      );
      await (update(reminders)..where(
            (r) =>
                r.petId.equals(petId) &
                r.deletedAt.isNull() &
                r.status.equalsValue(ReminderStatus.paused),
          ))
          .write(
            RemindersCompanion(
              status: const Value(ReminderStatus.active),
              updatedAt: Value(now),
            ),
          );
    });
    _notifyLocalChange();
  }

  /// Soft-deletes a pet and pauses its active reminders atomically.
  Future<void> softDeletePet(String petId) async {
    await transaction(() async {
      final now = DateTime.now();
      await (update(pets)..where((p) => p.id.equals(petId))).write(
        PetsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await (update(
        reminders,
      )..where((r) => r.petId.equals(petId) & r.deletedAt.isNull())).write(
        RemindersCompanion(
          status: const Value(ReminderStatus.paused),
          updatedAt: Value(now),
        ),
      );
    });
    _notifyLocalChange();
  }

  /// Updates an existing timeline event.
  Future<void> updateEvent({
    required String id,
    required String petId,
    required String title,
    required DateTime occurredAt,
    EventType? type,
    String? subcategoryId,
    String? note,
    double? value,
    int? amountMinor,
    String? currency,
    String? mediaRef,
    bool updateMedia = false,
    String? groupId,
    bool updateGroupId = false,
  }) async {
    final storedMediaRef = updateMedia
        ? await offloadMediaRefsToDisk(mediaRef)
        : null;
    await (update(events)..where((e) => e.id.equals(id))).write(
      EventsCompanion(
        petId: Value(petId),
        type: type != null ? Value(type) : const Value.absent(),
        title: Value(title),
        occurredAt: Value(occurredAt),
        subtype: Value(subcategoryId),
        note: Value(note),
        value: Value(value),
        amountMinor: Value(amountMinor),
        currency: Value(currency),
        mediaRef: updateMedia ? Value(storedMediaRef) : const Value.absent(),
        groupId: updateGroupId ? Value(groupId) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalChange();
  }

  /// Non-deleted events that share [groupId] (one per pet), oldest first.
  Future<List<Event>> eventsInGroup(String groupId) {
    return (select(events)
          ..where((e) => e.groupId.equals(groupId) & e.deletedAt.isNull())
          ..orderBy([(e) => OrderingTerm.asc(e.createdAt)]))
        .get();
  }

  /// Soft-deletes [event]; when it belongs to a group, deletes every event in
  /// the group. Returns the deleted IDs so callers can offer Undo.
  Future<List<String>> softDeleteEventGroup(Event event) async {
    final ids = <String>{event.id};
    final groupId = event.groupId;
    if (groupId != null) {
      ids.addAll((await eventsInGroup(groupId)).map((e) => e.id));
    }
    final now = DateTime.now();
    await (update(events)..where((e) => e.id.isIn(ids))).write(
      EventsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    _notifyLocalChange();
    return ids.toList();
  }

  /// Restores soft-deleted events (Undo for [softDeleteEventGroup]).
  Future<void> restoreEvents(List<String> ids) async {
    await (update(events)..where((e) => e.id.isIn(ids))).write(
      EventsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalChange();
  }

  /// Updates [occurredAt] for [event] (and any siblings sharing its [groupId]).
  Future<List<String>> setEventGroupOccurredAt(
    Event event,
    DateTime occurredAt,
  ) async {
    final ids = <String>{event.id};
    final groupId = event.groupId;
    if (groupId != null) {
      ids.addAll((await eventsInGroup(groupId)).map((e) => e.id));
    }
    final now = DateTime.now();
    await (update(events)..where((e) => e.id.isIn(ids))).write(
      EventsCompanion(
        occurredAt: Value(occurredAt),
        updatedAt: Value(now),
      ),
    );
    _notifyLocalChange();
    return ids.toList();
  }

  /// Non-deleted events logged from the start of today onward, newest first.
  Stream<List<Event>> watchTodayEvents(String householdId) {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    return (select(events)
          ..where(
            (e) =>
                e.householdId.equals(householdId) &
                e.deletedAt.isNull() &
                e.occurredAt.isBiggerOrEqualValue(startOfToday),
          )
          ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
        .watch();
  }

  /// Latest non-deleted weight entry for a given pet.
  Stream<Event?> watchLatestWeight(String petId) {
    return (select(events)
          ..where(
            (e) =>
                e.petId.equals(petId) &
                e.type.equalsValue(EventType.weight) &
                e.deletedAt.isNull(),
          )
          ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)])
          ..limit(1))
        .watchSingleOrNull();
  }

  /// Active, non-deleted reminders ordered by next due date ascending.
  Stream<List<Reminder>> watchUpcomingReminders(String householdId) {
    return (select(reminders)
          ..where(
            (r) =>
                r.householdId.equals(householdId) &
                r.status.equalsValue(ReminderStatus.active) &
                r.deletedAt.isNull(),
          )
          ..orderBy([(r) => OrderingTerm.asc(r.nextDue)]))
        .watch();
  }

  /// Finds an event created from the same reminder snapshot. This makes
  /// completion/skip safe against double taps and stale UI snapshots.
  Future<Event?> _eventForReminderSnapshot(Reminder reminder) {
    return (select(events)
          ..where(
            (e) =>
                e.reminderId.equals(reminder.id) &
                e.deletedAt.isNull() &
                e.createdAt.isBiggerOrEqualValue(reminder.updatedAt),
          )
          ..orderBy([(e) => OrderingTerm.desc(e.createdAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Completes a reminder atomically and idempotently.
  Future<String> completeReminder(Reminder reminder) async {
    final eventId = await transaction(() async {
      final current =
          await (select(reminders)
                ..where((r) => r.id.equals(reminder.id))
                ..limit(1))
              .getSingleOrNull();
      if (current == null || current.deletedAt != null) {
        throw StateError('Reminder no longer exists.');
      }
      if (current.status != ReminderStatus.active ||
          current.nextDue != reminder.nextDue) {
        final existing = await _eventForReminderSnapshot(reminder);
        if (existing != null && existing.note != 'Skipped') {
          return existing.id;
        }
        throw StateError('Reminder has changed. Refresh before completing it.');
      }

      final now = DateTime.now();
      final createdEventId = await addEvent(
        householdId: current.householdId,
        petId: current.petId,
        type: current.eventType,
        subcategoryId: current.subcategoryId,
        title: current.title,
        note: current.note,
        occurredAt: now,
        reminderId: current.id,
        notify: false,
      );

      final every = current.repeatEvery;
      final unit = current.repeatUnit;
      if (every != null && every > 0 && unit != null) {
        final nextDue = advanceReminderDate(
          current.nextDue,
          every,
          unit,
          anchorDay: current.anchor.day,
        );
        await (update(reminders)..where((r) => r.id.equals(current.id))).write(
          RemindersCompanion(nextDue: Value(nextDue), updatedAt: Value(now)),
        );
      } else {
        await (update(reminders)..where((r) => r.id.equals(current.id))).write(
          RemindersCompanion(
            status: const Value(ReminderStatus.done),
            updatedAt: Value(now),
          ),
        );
      }
      return createdEventId;
    });
    _notifyLocalChange();
    return eventId;
  }

  /// Reverts a completed reminder event: soft-deletes [completedEvent] and
  /// restores its linked reminder back to active / previous occurrence.
  Future<void> uncompleteReminderEvent(Event completedEvent) async {
    await transaction(() async {
      final now = DateTime.now();
      await (update(events)..where((e) => e.id.equals(completedEvent.id)))
          .write(EventsCompanion(deletedAt: Value(now), updatedAt: Value(now)));

      final remId = completedEvent.reminderId;
      if (remId == null) return;
      final reminder =
          await (select(reminders)
                ..where((r) => r.id.equals(remId) & r.deletedAt.isNull())
                ..limit(1))
              .getSingleOrNull();
      if (reminder == null) return;

      final every = reminder.repeatEvery;
      final unit = reminder.repeatUnit;
      if (every != null && every > 0 && unit != null) {
        final prevDue = advanceReminderDate(
          reminder.nextDue,
          -every,
          unit,
          anchorDay: reminder.anchor.day,
        );
        await (update(reminders)..where((r) => r.id.equals(reminder.id))).write(
          RemindersCompanion(
            nextDue: Value(prevDue),
            status: const Value(ReminderStatus.active),
            updatedAt: Value(now),
          ),
        );
      } else {
        await (update(reminders)..where((r) => r.id.equals(reminder.id))).write(
          RemindersCompanion(
            status: const Value(ReminderStatus.active),
            updatedAt: Value(now),
          ),
        );
      }
    });
    _notifyLocalChange();
  }

  /// Soft delete so deletions can sync later.
  Future<void> softDeleteEvent(String eventId) async {
    final now = DateTime.now();
    await (update(events)..where((e) => e.id.equals(eventId))).write(
      EventsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    _notifyLocalChange();
  }

  /// Restores a soft-deleted event (used by Undo snackbars).
  Future<void> restoreEvent(String eventId) async {
    final now = DateTime.now();
    await (update(events)..where((e) => e.id.equals(eventId))).write(
      EventsCompanion(deletedAt: const Value(null), updatedAt: Value(now)),
    );
    _notifyLocalChange();
  }

  /// Inserts an active reminder and returns its UUID.
  Future<String> addReminder({
    required String householdId,
    required String petId,
    required String title,
    required EventType eventType,
    String? subcategoryId,
    required DateTime nextDue,
    int? repeatEvery,
    String? repeatUnit,
    int leadDays = 0,
    int? leadMinutes,
    String? note,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    await into(reminders).insert(
      RemindersCompanion.insert(
        id: id,
        householdId: householdId,
        petId: petId,
        title: title,
        eventType: eventType,
        subtype: Value(subcategoryId),
        anchor: nextDue,
        repeatEvery: Value(repeatEvery),
        repeatUnit: Value(repeatUnit),
        nextDue: nextDue,
        leadDays: Value(leadDays),
        leadMinutes: Value(leadMinutes),
        note: Value(note),
        status: ReminderStatus.active,
        createdBy: Value(currentUserId),
        createdAt: now,
        updatedAt: now,
      ),
    );
    _notifyLocalChange();
    return id;
  }

  /// Snoozes a reminder to [newDue].
  Future<void> snoozeReminder(String reminderId, DateTime newDue) async {
    await (update(reminders)..where((r) => r.id.equals(reminderId))).write(
      RemindersCompanion(
        nextDue: Value(newDue),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalChange();
  }

  /// Updates an existing reminder's pet, title, type, schedule, repeat cadence,
  /// optional lead time, and optional note.
  Future<void> updateReminder({
    required String id,
    required String petId,
    required String title,
    required EventType eventType,
    String? subcategoryId,
    required DateTime nextDue,
    int? repeatEvery,
    String? repeatUnit,
    int? leadDays,
    int? leadMinutes,
    bool updateLead = false,
    String? note,
    bool updateNote = false,
  }) async {
    await (update(reminders)..where((r) => r.id.equals(id))).write(
      RemindersCompanion(
        petId: Value(petId),
        title: Value(title),
        eventType: Value(eventType),
        subtype: Value(subcategoryId),
        anchor: Value(nextDue),
        nextDue: Value(nextDue),
        repeatEvery: Value(repeatEvery),
        repeatUnit: Value(repeatUnit),
        leadDays: updateLead && leadDays != null
            ? Value(leadDays)
            : const Value.absent(),
        leadMinutes: updateLead ? Value(leadMinutes) : const Value.absent(),
        note: updateNote ? Value(note) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalChange();
  }

  /// Skips the current occurrence atomically and idempotently.
  Future<String> skipReminder(Reminder reminder) async {
    final eventId = await transaction(() async {
      final current =
          await (select(reminders)
                ..where((r) => r.id.equals(reminder.id))
                ..limit(1))
              .getSingleOrNull();
      if (current == null || current.deletedAt != null) {
        throw StateError('Reminder no longer exists.');
      }
      if (current.status != ReminderStatus.active ||
          current.nextDue != reminder.nextDue) {
        final existing = await _eventForReminderSnapshot(reminder);
        if (existing != null && existing.note == 'Skipped') {
          return existing.id;
        }
        throw StateError('Reminder has changed. Refresh before skipping it.');
      }

      final now = DateTime.now();
      final createdEventId = await addEvent(
        householdId: current.householdId,
        petId: current.petId,
        type: current.eventType,
        subcategoryId: current.subcategoryId,
        title: current.title,
        note: 'Skipped',
        occurredAt: now,
        reminderId: current.id,
        notify: false,
      );

      final every = current.repeatEvery;
      final unit = current.repeatUnit;
      if (every != null && every > 0 && unit != null) {
        final nextDue = advanceReminderDate(
          current.nextDue,
          every,
          unit,
          anchorDay: current.anchor.day,
        );
        await (update(reminders)..where((r) => r.id.equals(current.id))).write(
          RemindersCompanion(nextDue: Value(nextDue), updatedAt: Value(now)),
        );
      } else {
        await (update(reminders)..where((r) => r.id.equals(current.id))).write(
          RemindersCompanion(
            status: const Value(ReminderStatus.done),
            updatedAt: Value(now),
          ),
        );
      }
      return createdEventId;
    });
    _notifyLocalChange();
    return eventId;
  }

  /// Advances a repeating reminder past [occurrenceDate] (or its current
  /// [Reminder.nextDue]) without logging a skipped event. Used when deleting
  /// or detaching a single occurrence from a recurring series.
  Future<void> skipOccurrenceWithoutEvent(
    Reminder reminder, {
    DateTime? occurrenceDate,
  }) async {
    final every = reminder.repeatEvery;
    final unit = reminder.repeatUnit;
    final now = DateTime.now();
    if (every != null && every > 0 && unit != null) {
      final base = occurrenceDate != null
          ? DateTime(
              occurrenceDate.year,
              occurrenceDate.month,
              occurrenceDate.day,
              reminder.nextDue.hour,
              reminder.nextDue.minute,
            )
          : reminder.nextDue;
      final nextDue = advanceReminderDate(
        base,
        every,
        unit,
        anchorDay: reminder.anchor.day,
      );
      await (update(reminders)..where((r) => r.id.equals(reminder.id))).write(
        RemindersCompanion(nextDue: Value(nextDue), updatedAt: Value(now)),
      );
    } else {
      await (update(reminders)..where((r) => r.id.equals(reminder.id))).write(
        RemindersCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
    }
    _notifyLocalChange();
  }

  /// Soft-deletes a reminder.
  Future<void> softDeleteReminder(String reminderId) async {
    final now = DateTime.now();
    await (update(reminders)..where((r) => r.id.equals(reminderId))).write(
      RemindersCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    _notifyLocalChange();
  }

  /// Remembered per pet: small, medium or large.
  Future<void> setFoodPortion(String petId, String portion) async {
    await (update(pets)..where((p) => p.id.equals(petId))).write(
      PetsCompanion(
        foodPortion: Value(portion),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalChange();
  }

  /// One tap from Today: uses the pet's remembered portion and the time of day.
  Future<String> logMeal({
    required String householdId,
    required String petId,
    DateTime? at,
  }) async {
    final when = at ?? DateTime.now();
    final pet = await (select(
      pets,
    )..where((p) => p.id.equals(petId))).getSingle();
    return addEvent(
      householdId: householdId,
      petId: petId,
      type: EventType.meal,
      title: mealSlotFor(when).label,
      subcategoryId: pet.foodPortion,
      occurredAt: when,
    );
  }

  /// Exports non-deleted households, pets, events, and reminders for the
  /// active user (or explicit [householdIds]) as pretty JSON.
  Future<String> exportAllDataAsJson({Set<String>? householdIds}) async {
    final activeUid = currentUserId;
    final householdQuery = select(households)
      ..where((h) => h.deletedAt.isNull());
    if (householdIds != null) {
      householdQuery.where((h) => h.id.isIn(householdIds));
    } else if (activeUid != null && activeUid.isNotEmpty) {
      householdQuery.where((h) => h.createdBy.equals(activeUid));
    } else {
      householdQuery.where((h) => h.createdBy.isNull());
    }
    final householdRows = await householdQuery.get();
    final scopedIds = {for (final h in householdRows) h.id};

    final petRows = scopedIds.isEmpty
        ? const <Pet>[]
        : await (select(pets)..where(
                (p) => p.deletedAt.isNull() & p.householdId.isIn(scopedIds),
              ))
              .get();
    final eventRows = scopedIds.isEmpty
        ? const <Event>[]
        : await (select(events)
                ..where(
                  (e) => e.deletedAt.isNull() & e.householdId.isIn(scopedIds),
                )
                ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
              .get();
    final subcategoryRows = scopedIds.isEmpty
        ? const <QueryRow>[]
        : await customSelect(
            'SELECT * FROM activity_subcategories WHERE household_id IN (${List.filled(scopedIds.length, '?').join(',')}) AND deleted_at IS NULL',
            variables: scopedIds.map(Variable.withString).toList(),
          ).get();
    final reminderRows = scopedIds.isEmpty
        ? const <Reminder>[]
        : await (select(reminders)
                ..where(
                  (r) => r.deletedAt.isNull() & r.householdId.isIn(scopedIds),
                )
                ..orderBy([(r) => OrderingTerm.asc(r.nextDue)]))
              .get();

    final payload = <String, dynamic>{
      'schemaVersion': exportSchemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'households': [
        for (final h in householdRows)
          {
            'id': h.id,
            'name': h.name,
            'createdAt': h.createdAt.toUtc().toIso8601String(),
            'updatedAt': h.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'pets': [
        for (final p in petRows)
          {
            'id': p.id,
            'householdId': p.householdId,
            'name': p.name,
            'gender': p.gender,
            'species': p.species,
            'breed': p.breed,
            'birthDate': p.birthDate?.toUtc().toIso8601String(),
            'adoptionDate': p.adoptionDate?.toUtc().toIso8601String(),
            'sizeClass': p.sizeClass,
            'foodPortion': p.foodPortion,
            'microchip': p.microchip,
            'notes': p.notes,
            'passedAwayAt': p.passedAwayAt?.toUtc().toIso8601String(),
            'memorialNote': p.memorialNote,
            'photoRef': await inlineManagedMediaRefsForExport(p.photoRef),
            'createdAt': p.createdAt.toUtc().toIso8601String(),
            'updatedAt': p.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'events': [
        for (final e in eventRows)
          {
            'id': e.id,
            'householdId': e.householdId,
            'petId': e.petId,
            'type': e.type.name,
            'subcategoryId': e.subcategoryId,
            'subtype': e.subcategoryId,
            'occurredAt': e.occurredAt.toUtc().toIso8601String(),
            'title': e.title,
            'note': e.note,
            'value': e.value,
            'amountMinor': e.amountMinor,
            'currency': e.currency,
            'mediaRef': await inlineManagedMediaRefsForExport(e.mediaRef),
            'reminderId': e.reminderId,
            'groupId': e.groupId,
            'createdAt': e.createdAt.toUtc().toIso8601String(),
            'updatedAt': e.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'activitySubcategories': [
        for (final row in subcategoryRows)
          {
            'id': row.read<String>('id'),
            'householdId': row.read<String>('household_id'),
            'eventType': row.read<String>('event_type'),
            'nameEn': row.read<String>('name_en'),
            'nameTh': row.read<String>('name_th'),
            'createdAt': row.read<String>('created_at'),
            'updatedAt': row.read<String>('updated_at'),
          },
      ],
      'reminders': [
        for (final r in reminderRows)
          {
            'id': r.id,
            'householdId': r.householdId,
            'petId': r.petId,
            'title': r.title,
            'eventType': r.eventType.name,
            'subcategoryId': r.subcategoryId,
            'subtype': r.subcategoryId,
            'anchor': r.anchor.toUtc().toIso8601String(),
            'repeatEvery': r.repeatEvery,
            'repeatUnit': r.repeatUnit,
            'nextDue': r.nextDue.toUtc().toIso8601String(),
            'leadDays': r.leadDays,
            'leadMinutes': r.leadMinutes,
            'note': r.note,
            'status': r.status.name,
            'createdAt': r.createdAt.toUtc().toIso8601String(),
            'updatedAt': r.updatedAt.toUtc().toIso8601String(),
          },
      ],
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Returns local records (including soft-deleted rows) strictly owned by
  /// [userId] within households owned by [userId]. Invited households and any
  /// foreign rows are excluded so they are never pushed to `users/{userId}`.
  /// Live pets whose household is neither created by [userId] nor listed in
  /// [sharedHouseholdIds]. `pushUserSnapshot` only uploads owned households,
  /// so these pets are never backed up to Firestore.
  Future<List<Pet>> getUnsyncablePets(
    String userId, {
    Set<String> sharedHouseholdIds = const <String>{},
  }) async {
    if (userId.isEmpty) return const <Pet>[];
    final owned = await (select(
      households,
    )..where((h) => h.createdBy.equals(userId))).get();
    final okIds = <String>{for (final h in owned) h.id, ...sharedHouseholdIds};
    final query = select(pets)..where((p) => p.deletedAt.isNull());
    if (okIds.isNotEmpty) {
      query.where((p) => p.householdId.isNotIn(okIds));
    }
    return query.get();
  }

  /// Fast existence check for owned pets without reading full table rows.
  Future<bool> hasAnyPetsForUser(String userId) async {
    if (userId.isEmpty) return false;
    final row = await customSelect(
      '''SELECT 1 FROM pets p
         INNER JOIN households h ON h.id = p.household_id
         WHERE h.created_by = ? LIMIT 1''',
      variables: [Variable.withString(userId)],
    ).getSingleOrNull();
    return row != null;
  }

  /// Fast existence check for pets in a single household.
  Future<bool> hasAnyPetsInHousehold(String householdId) async {
    if (householdId.isEmpty) return false;
    final row = await customSelect(
      'SELECT 1 FROM pets WHERE household_id = ? LIMIT 1',
      variables: [Variable.withString(householdId)],
    ).getSingleOrNull();
    return row != null;
  }

  /// Collects only non-null `photo_ref` / `media_ref` strings for [userId]'s
  /// owned and shared households so sync can index on-device media cheaply.
  Future<List<String>> getAllLocalMediaRefs({
    required String userId,
    Set<String> sharedHouseholdIds = const <String>{},
  }) async {
    final owned = await (select(
      households,
    )..where((h) => h.createdBy.equals(userId))).get();
    final ids = <String>{for (final h in owned) h.id, ...sharedHouseholdIds};
    if (ids.isEmpty) return const <String>[];
    final placeholders = List.filled(ids.length, '?').join(',');
    final vars = ids.map(Variable.withString).toList();
    final refs = <String>[];
    final petRows = await customSelect(
      'SELECT photo_ref FROM pets WHERE household_id IN ($placeholders) AND photo_ref IS NOT NULL',
      variables: vars,
    ).get();
    for (final row in petRows) {
      final ref = row.readNullable<String>('photo_ref');
      if (ref != null && ref.isNotEmpty) refs.add(ref);
    }
    final eventRows = await customSelect(
      'SELECT media_ref FROM events WHERE household_id IN ($placeholders) AND media_ref IS NOT NULL',
      variables: vars,
    ).get();
    for (final row in eventRows) {
      final ref = row.readNullable<String>('media_ref');
      if (ref != null && ref.isNotEmpty) refs.add(ref);
    }
    return refs;
  }

  /// Returns pets whose `photoRef` still contains an unresolved `storage:` ref.
  Future<List<Pet>> getPetsWithPendingStoragePhotos({
    required String userId,
    Set<String> sharedHouseholdIds = const <String>{},
  }) async {
    final owned = await (select(
      households,
    )..where((h) => h.createdBy.equals(userId))).get();
    final ids = <String>{for (final h in owned) h.id, ...sharedHouseholdIds};
    if (ids.isEmpty) return const <Pet>[];
    return (select(pets)..where(
          (p) =>
              p.householdId.isIn(ids) &
              p.photoRef.isNotNull() &
              p.photoRef.like('%storage:%'),
        ))
        .get();
  }

  /// Returns all owned `households` and `pets` (so `ownedHouseholdIds` and
  /// `ownedPetIds` stay complete) plus only `events`, `reminders`, and
  /// `activity_subcategories` updated at or after [since].
  Future<UserSyncSnapshot> getRecordsForUserUpdatedSince(
    String userId,
    DateTime since,
  ) async {
    if (userId.isEmpty) {
      return const UserSyncSnapshot(
        households: [],
        pets: [],
        events: [],
        reminders: [],
        activitySubcategories: [],
      );
    }

    final householdRows = await (select(
      households,
    )..where((h) => h.createdBy.equals(userId))).get();
    if (householdRows.isEmpty) {
      return const UserSyncSnapshot(
        households: [],
        pets: [],
        events: [],
        reminders: [],
        activitySubcategories: [],
      );
    }
    final householdIds = {for (final h in householdRows) h.id};

    final petRows = await (select(
      pets,
    )..where((p) => p.householdId.isIn(householdIds))).get();
    final petIds = {for (final p in petRows) p.id};

    final eventRows = petIds.isEmpty
        ? const <Event>[]
        : await (select(events)..where(
                (e) =>
                    e.householdId.isIn(householdIds) &
                    e.petId.isIn(petIds) &
                    e.updatedAt.isBiggerOrEqualValue(since),
              ))
              .get();

    final sinceIso = since.toUtc().toIso8601String();
    final subcategoryRows = await customSelect(
      'SELECT * FROM activity_subcategories WHERE household_id IN (${List.filled(householdIds.length, '?').join(',')}) AND updated_at >= ?',
      variables: [
        ...householdIds.map(Variable.withString),
        Variable.withString(sinceIso),
      ],
    ).get();
    final reminderRows = petIds.isEmpty
        ? const <Reminder>[]
        : await (select(reminders)..where(
                (r) =>
                    r.householdId.isIn(householdIds) &
                    r.petId.isIn(petIds) &
                    r.updatedAt.isBiggerOrEqualValue(since),
              ))
              .get();

    return UserSyncSnapshot(
      households: householdRows,
      pets: petRows,
      events: eventRows,
      reminders: reminderRows,
      activitySubcategories: subcategoryRows
          .map(_activitySubcategoryFromRow)
          .toList(),
    );
  }

  /// Delta version of [getRecordsForHousehold] for shared household pushes.
  Future<UserSyncSnapshot> getRecordsForHouseholdUpdatedSince(
    String householdId,
    DateTime since,
  ) async {
    if (householdId.isEmpty) {
      return const UserSyncSnapshot(
        households: [],
        pets: [],
        events: [],
        reminders: [],
      );
    }
    final householdRows = await (select(
      households,
    )..where((h) => h.id.equals(householdId))).get();
    final petRows = await (select(
      pets,
    )..where((p) => p.householdId.equals(householdId))).get();
    final petIds = {for (final p in petRows) p.id};
    final eventRows = petIds.isEmpty
        ? const <Event>[]
        : await (select(events)..where(
                (e) =>
                    e.householdId.equals(householdId) &
                    e.petId.isIn(petIds) &
                    e.updatedAt.isBiggerOrEqualValue(since),
              ))
              .get();
    final sinceIso = since.toUtc().toIso8601String();
    final subcategoryRows = await customSelect(
      'SELECT * FROM activity_subcategories WHERE household_id = ? AND updated_at >= ?',
      variables: [Variable.withString(householdId), Variable.withString(sinceIso)],
    ).get();
    final reminderRows = petIds.isEmpty
        ? const <Reminder>[]
        : await (select(reminders)..where(
                (r) =>
                    r.householdId.equals(householdId) &
                    r.petId.isIn(petIds) &
                    r.updatedAt.isBiggerOrEqualValue(since),
              ))
              .get();
    return UserSyncSnapshot(
      households: householdRows,
      pets: petRows,
      events: eventRows,
      reminders: reminderRows,
      activitySubcategories: subcategoryRows
          .map(_activitySubcategoryFromRow)
          .toList(),
    );
  }

  Future<UserSyncSnapshot> getAllRecordsForUser(String userId) async {
    if (userId.isEmpty) {
      return const UserSyncSnapshot(
        households: [],
        pets: [],
        events: [],
        reminders: [],
        activitySubcategories: [],
      );
    }

    final householdRows = await (select(
      households,
    )..where((h) => h.createdBy.equals(userId))).get();
    if (householdRows.isEmpty) {
      return const UserSyncSnapshot(
        households: [],
        pets: [],
        events: [],
        reminders: [],
        activitySubcategories: [],
      );
    }
    final householdIds = {for (final h in householdRows) h.id};

    final petRows = await (select(
      pets,
    )..where((p) => p.householdId.isIn(householdIds))).get();
    final petIds = {for (final p in petRows) p.id};

    final eventRows = petIds.isEmpty
        ? const <Event>[]
        : await (select(events)..where(
                (e) => e.householdId.isIn(householdIds) & e.petId.isIn(petIds),
              ))
              .get();

    final subcategoryRows = await customSelect(
      'SELECT * FROM activity_subcategories WHERE household_id IN (${List.filled(householdIds.length, '?').join(',')})',
      variables: householdIds.map(Variable.withString).toList(),
    ).get();
    final reminderRows = petIds.isEmpty
        ? const <Reminder>[]
        : await (select(reminders)..where(
                (r) => r.householdId.isIn(householdIds) & r.petId.isIn(petIds),
              ))
              .get();

    return UserSyncSnapshot(
      households: householdRows,
      pets: petRows,
      events: eventRows,
      reminders: reminderRows,
      activitySubcategories: subcategoryRows
          .map(_activitySubcategoryFromRow)
          .toList(),
    );
  }

  /// Returns local households, pets, events, reminders and activity
  /// subcategories (including soft-deleted rows) for manual "Back up now".
  /// When [forUserId] is provided, strictly excludes households owned by other
  /// Firebase accounts on the same device while still allowing unclaimed (`null`)
  /// or `email:*` local households.
  Future<UserSyncSnapshot> getAllLocalRecords({
    String? forUserId,
    Set<String> excludeHouseholdIds = const <String>{},
  }) async {
    final subcategoryRows = await customSelect(
      'SELECT * FROM activity_subcategories',
    ).get();
    final allHouseholds = await select(households).get();
    final hasScopedUser = forUserId != null && forUserId.isNotEmpty;
    final keptHouseholds = allHouseholds.where((h) {
      if (excludeHouseholdIds.contains(h.id)) return false;
      if (!hasScopedUser) return true;
      final creator = h.createdBy;
      return creator == null ||
          creator == forUserId ||
          creator.startsWith('email:');
    }).toList();
    final allowedHouseholdIds = hasScopedUser
        ? {for (final h in keptHouseholds) h.id}
        : null;
    bool keep(String householdId) =>
        !excludeHouseholdIds.contains(householdId) &&
        (allowedHouseholdIds == null ||
            allowedHouseholdIds.contains(householdId));
    return UserSyncSnapshot(
      households: keptHouseholds,
      pets: (await select(
        pets,
      ).get()).where((p) => keep(p.householdId)).toList(),
      events: (await select(
        events,
      ).get()).where((e) => keep(e.householdId)).toList(),
      reminders: (await select(
        reminders,
      ).get()).where((r) => keep(r.householdId)).toList(),
      activitySubcategories: subcategoryRows
          .map(_activitySubcategoryFromRow)
          .where((c) => keep(c.householdId))
          .toList(),
    );
  }

  /// Returns all local records (including soft-deleted rows) belonging to
  /// a single [householdId], used to sync invited/shared households.
  Future<UserSyncSnapshot> getRecordsForHousehold(String householdId) async {
    if (householdId.isEmpty) {
      return const UserSyncSnapshot(
        households: [],
        pets: [],
        events: [],
        reminders: [],
      );
    }
    final householdRows = await (select(
      households,
    )..where((h) => h.id.equals(householdId))).get();
    final petRows = await (select(
      pets,
    )..where((p) => p.householdId.equals(householdId))).get();
    final petIds = {for (final p in petRows) p.id};
    final eventRows = petIds.isEmpty
        ? const <Event>[]
        : await (select(events)..where(
                (e) => e.householdId.equals(householdId) & e.petId.isIn(petIds),
              ))
              .get();
    final subcategoryRows = await customSelect(
      'SELECT * FROM activity_subcategories WHERE household_id = ?',
      variables: [Variable.withString(householdId)],
    ).get();
    final reminderRows = petIds.isEmpty
        ? const <Reminder>[]
        : await (select(reminders)..where(
                (r) => r.householdId.equals(householdId) & r.petId.isIn(petIds),
              ))
              .get();
    return UserSyncSnapshot(
      households: householdRows,
      pets: petRows,
      events: eventRows,
      reminders: reminderRows,
      activitySubcategories: subcategoryRows
          .map(_activitySubcategoryFromRow)
          .toList(),
    );
  }

  static DateTime _truncateToSeconds(DateTime dt) =>
      DateTime.fromMillisecondsSinceEpoch(
        (dt.millisecondsSinceEpoch ~/ 1000) * 1000,
        isUtc: dt.isUtc,
      );

  /// Updates [Pet.photoRef] silently (without bumping `updatedAt` or emitting
  /// local sync notifications) after migrating a legacy local path to an
  /// inline syncable `data:` URL.
  Future<void> updatePetPhotoRefSilently(String petId, String photoRef) async {
    final stored = await offloadMediaRefsToDisk(photoRef) ?? photoRef;
    await (update(pets)..where((p) => p.id.equals(petId))).write(
      PetsCompanion(photoRef: Value(stored)),
    );
  }

  /// Updates [Event.mediaRef] silently (without bumping `updatedAt` or emitting
  /// local sync notifications) after migrating a legacy local path to an
  /// inline syncable `data:` URL or managed disk cache path.
  Future<void> updateEventMediaRefSilently(
    String eventId,
    String mediaRef,
  ) async {
    final stored = await offloadMediaRefsToDisk(mediaRef) ?? mediaRef;
    await (update(events)..where((e) => e.id.equals(eventId))).write(
      EventsCompanion(mediaRef: Value(stored)),
    );
  }

  /// Upserts [remote] household using last-write-wins by `updatedAt` without
  /// triggering local sync change notifications.
  Future<void> upsertHouseholdFromRemote(Household remote) async {
    final existing =
        await (select(households)
              ..where((h) => h.id.equals(remote.id))
              ..limit(1))
            .getSingleOrNull();
    if (existing != null &&
        !_truncateToSeconds(remote.updatedAt)
            .isAfter(_truncateToSeconds(existing.updatedAt))) {
      return;
    }
    await into(households).insertOnConflictUpdate(remote);
  }

  /// Live list of active custom subcategories for a household and event type.
  Stream<List<ActivitySubcategory>> watchActivitySubcategories(
    String householdId, {
    EventType? type,
  }) {
    final sql = StringBuffer('''
      SELECT id, household_id, event_type, name_en, name_th, created_by,
             created_at, updated_at, deleted_at
      FROM activity_subcategories
      WHERE household_id = ? AND deleted_at IS NULL
    ''');
    final variables = <Variable<Object>>[Variable.withString(householdId)];
    if (type != null) {
      sql.write(' AND event_type = ?');
      variables.add(Variable.withString(type.name));
    }
    sql.write(' ORDER BY name_en COLLATE NOCASE');
    return _watchActivitySubcategories(sql.toString(), variables);
  }

  Stream<List<ActivitySubcategory>> _watchActivitySubcategories(
    String sql,
    List<Variable<Object>> variables,
  ) async* {
    Future<List<ActivitySubcategory>> readRows() async {
      final rows = await customSelect(sql, variables: variables).get();
      return rows.map(_activitySubcategoryFromRow).toList();
    }

    yield await readRows();
    await for (final _ in _subcategoryChangesController.stream) {
      yield await readRows();
    }
  }

  ActivitySubcategory _activitySubcategoryFromRow(QueryRow row) {
    final typeName = row.read<String>('event_type');
    final deletedAt = row.readNullable<String>('deleted_at');
    return ActivitySubcategory(
      id: row.read<String>('id'),
      householdId: row.read<String>('household_id'),
      eventType: EventType.values.firstWhere(
        (type) => type.name == typeName,
        orElse: () => EventType.note,
      ),
      nameEn: row.read<String>('name_en'),
      nameTh: row.read<String>('name_th'),
      createdBy: row.readNullable<String>('created_by'),
      createdAt: DateTime.parse(row.read<String>('created_at')),
      updatedAt: DateTime.parse(row.read<String>('updated_at')),
      deletedAt: deletedAt == null ? null : DateTime.parse(deletedAt),
    );
  }

  Future<ActivitySubcategory?> getActivitySubcategory(String id) async {
    final row = await customSelect(
      'SELECT * FROM activity_subcategories WHERE id = ? AND deleted_at IS NULL LIMIT 1',
      variables: [Variable.withString(id)],
    ).getSingleOrNull();
    return row == null ? null : _activitySubcategoryFromRow(row);
  }

  Future<String> addActivitySubcategory({
    required String householdId,
    required EventType eventType,
    required String nameEn,
    required String nameTh,
  }) async {
    final en = nameEn.trim();
    final th = nameTh.trim().isEmpty ? en : nameTh.trim();
    if (en.isEmpty) throw ArgumentError('English name is required.');
    if (en.length > 80 || th.length > 80) {
      throw ArgumentError('Subcategory names must be 80 characters or fewer.');
    }
    await _validateActivitySubcategoryName(
      householdId: householdId,
      eventType: eventType,
      nameEn: en,
      nameTh: th,
    );
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await customStatement(
      '''INSERT INTO activity_subcategories
      (id, household_id, event_type, name_en, name_th, created_by, created_at, updated_at, deleted_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL)''',
      [
        id,
        householdId,
        eventType.name,
        en,
        th,
        currentUserId,
        now.toIso8601String(),
        now.toIso8601String(),
      ],
    );
    _notifySubcategoryChange();
    _notifyLocalChange();
    return id;
  }

  Future<void> _validateActivitySubcategoryName({
    required String householdId,
    required EventType eventType,
    required String nameEn,
    required String nameTh,
    String? excludingId,
  }) async {
    final rows = await customSelect(
      '''SELECT id, name_en, name_th FROM activity_subcategories
      WHERE household_id = ? AND event_type = ? AND deleted_at IS NULL''',
      variables: [
        Variable.withString(householdId),
        Variable.withString(eventType.name),
      ],
    ).get();
    for (final row in rows) {
      if (row.read<String>('id') == excludingId) continue;
      final sameEn =
          row.read<String>('name_en').toLowerCase() == nameEn.toLowerCase();
      final sameTh =
          row.read<String>('name_th').toLowerCase() == nameTh.toLowerCase();
      if (sameEn || sameTh) {
        throw StateError('A subcategory with this name already exists.');
      }
    }
  }

  Future<void> renameActivitySubcategory({
    required String id,
    required String nameEn,
    required String nameTh,
  }) async {
    final current = await customSelect(
      'SELECT household_id, event_type FROM activity_subcategories WHERE id = ? AND deleted_at IS NULL',
      variables: [Variable.withString(id)],
    ).getSingleOrNull();
    if (current == null) throw StateError('Subcategory no longer exists.');
    final en = nameEn.trim();
    final th = nameTh.trim().isEmpty ? en : nameTh.trim();
    if (en.isEmpty) throw ArgumentError('English name is required.');
    if (en.length > 80 || th.length > 80) {
      throw ArgumentError('Subcategory names must be 80 characters or fewer.');
    }
    final householdId = current.read<String>('household_id');
    final typeName = current.read<String>('event_type');
    final type = EventType.values.firstWhere((e) => e.name == typeName);
    await _validateActivitySubcategoryName(
      householdId: householdId,
      eventType: type,
      nameEn: en,
      nameTh: th,
      excludingId: id,
    );
    await customStatement(
      'UPDATE activity_subcategories SET name_en = ?, name_th = ?, updated_at = ? WHERE id = ?',
      [en, th, DateTime.now().toUtc().toIso8601String(), id],
    );
    _notifySubcategoryChange();
    _notifyLocalChange();
  }

  Future<void> softDeleteActivitySubcategory(String id) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await customStatement(
      'UPDATE activity_subcategories SET deleted_at = ?, updated_at = ? WHERE id = ? AND deleted_at IS NULL',
      [now, now, id],
    );
    _notifySubcategoryChange();
    _notifyLocalChange();
  }

  Future<void> upsertActivitySubcategoryFromRemote(
    ActivitySubcategory remote,
  ) async {
    final existing = await customSelect(
      'SELECT updated_at FROM activity_subcategories WHERE id = ? LIMIT 1',
      variables: [Variable.withString(remote.id)],
    ).getSingleOrNull();
    if (existing != null &&
        !remote.updatedAt.isAfter(
          DateTime.parse(existing.read<String>('updated_at')),
        )) {
      return;
    }
    await customStatement(
      '''INSERT INTO activity_subcategories
      (id, household_id, event_type, name_en, name_th, created_by, created_at, updated_at, deleted_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        household_id=excluded.household_id, event_type=excluded.event_type,
        name_en=excluded.name_en, name_th=excluded.name_th,
        created_by=excluded.created_by, created_at=excluded.created_at,
        updated_at=excluded.updated_at, deleted_at=excluded.deleted_at''',
      [
        remote.id,
        remote.householdId,
        remote.eventType.name,
        remote.nameEn,
        remote.nameTh,
        remote.createdBy,
        remote.createdAt.toUtc().toIso8601String(),
        remote.updatedAt.toUtc().toIso8601String(),
        remote.deletedAt?.toUtc().toIso8601String(),
      ],
    );
    _notifySubcategoryChange();
  }

  /// Watches the active household row by [householdId].
  Stream<Household?> watchHousehold(String householdId) {
    return (select(households)
          ..where((h) => h.id.equals(householdId) & h.deletedAt.isNull())
          ..limit(1))
        .watchSingleOrNull();
  }

  /// Fetches the active household row by [householdId].
  Future<Household?> getHousehold(String householdId) {
    return (select(households)
          ..where((h) => h.id.equals(householdId) & h.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
  }

  /// Updates the household display name locally and triggers remote sync.
  Future<void> renameHousehold(String householdId, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    await (update(households)..where((h) => h.id.equals(householdId))).write(
      HouseholdsCompanion(
        name: Value(trimmed),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalChange();
  }

  /// Ensures a local active [households] row exists for a switched/joined home.
  Future<void> ensureHouseholdRow({
    required String id,
    required String name,
    String? createdBy,
    bool notify = true,
  }) async {
    final existing =
        await (select(households)
              ..where((h) => h.id.equals(id))
              ..limit(1))
            .getSingleOrNull();
    if (existing != null && existing.deletedAt == null) return;
    final now = DateTime.now();
    await into(households).insertOnConflictUpdate(
      HouseholdsCompanion.insert(
        id: id,
        name: name.trim().isEmpty ? 'My household' : name.trim(),
        createdBy: Value(createdBy),
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        deletedAt: const Value(null),
      ),
    );
    if (notify) {
      _notifyLocalChange();
    }
  }

  /// Soft-deletes [householdId] and all active pets, events, and reminders
  /// inside it, then triggers remote sync.
  Future<void> softDeleteHousehold(String householdId) async {
    final now = DateTime.now();
    await transaction(() async {
      await (update(households)..where((h) => h.id.equals(householdId))).write(
        HouseholdsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await (update(pets)..where(
            (p) => p.householdId.equals(householdId) & p.deletedAt.isNull(),
          ))
          .write(PetsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await (update(events)..where(
            (e) => e.householdId.equals(householdId) & e.deletedAt.isNull(),
          ))
          .write(EventsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await (update(reminders)..where(
            (r) => r.householdId.equals(householdId) & r.deletedAt.isNull(),
          ))
          .write(
            RemindersCompanion(deletedAt: Value(now), updatedAt: Value(now)),
          );
      await customStatement(
        'UPDATE activity_subcategories SET deleted_at = ?, updated_at = ? WHERE household_id = ? AND deleted_at IS NULL',
        [
          now.toUtc().toIso8601String(),
          now.toUtc().toIso8601String(),
          householdId,
        ],
      );
    });
    _notifySubcategoryChange();
    _notifyLocalChange();
  }

  /// Upserts [remote] pet using last-write-wins by `updatedAt` without
  /// triggering local sync change notifications.
  Future<void> upsertPetFromRemote(Pet remote) async {
    final existing =
        await (select(pets)
              ..where((p) => p.id.equals(remote.id))
              ..limit(1))
            .getSingleOrNull();
    if (existing != null &&
        !_truncateToSeconds(remote.updatedAt)
            .isAfter(_truncateToSeconds(existing.updatedAt))) {
      return;
    }
    final offloaded = await offloadMediaRefsToDisk(remote.photoRef);
    await into(pets).insertOnConflictUpdate(
      offloaded == remote.photoRef
          ? remote
          : remote.copyWith(photoRef: Value(offloaded)),
    );
  }

  /// Upserts [remote] event using last-write-wins by `updatedAt` without
  /// triggering local sync change notifications.
  Future<void> upsertEventFromRemote(Event remote) async {
    final existing =
        await (select(events)
              ..where((e) => e.id.equals(remote.id))
              ..limit(1))
            .getSingleOrNull();
    if (existing != null &&
        !_truncateToSeconds(remote.updatedAt)
            .isAfter(_truncateToSeconds(existing.updatedAt))) {
      return;
    }
    final offloaded = await offloadMediaRefsToDisk(remote.mediaRef);
    await into(events).insertOnConflictUpdate(
      offloaded == remote.mediaRef
          ? remote
          : remote.copyWith(mediaRef: Value(offloaded)),
    );
  }

  /// Upserts [remote] reminder using last-write-wins by `updatedAt` without
  /// triggering local sync change notifications.
  Future<void> upsertReminderFromRemote(Reminder remote) async {
    final existing =
        await (select(reminders)
              ..where((r) => r.id.equals(remote.id))
              ..limit(1))
            .getSingleOrNull();
    if (existing != null &&
        !_truncateToSeconds(remote.updatedAt)
            .isAfter(_truncateToSeconds(existing.updatedAt))) {
      return;
    }
    await into(reminders).insertOnConflictUpdate(remote);
  }
}

/// Stable domain-facing names for the legacy Drift `subtype` columns.
/// The SQLite column is intentionally retained to avoid a destructive migration;
/// its values are identifiers, never localized display names.
extension EventSubcategoryId on Event {
  String? get subcategoryId => subtype;
}

extension ReminderSubcategoryId on Reminder {
  String? get subcategoryId => subtype;
}

/// Snapshot of a user's local/remote records used for sync.
class UserSyncSnapshot {
  const UserSyncSnapshot({
    required this.households,
    required this.pets,
    required this.events,
    required this.reminders,
    this.activitySubcategories = const [],
  });

  final List<Household> households;
  final List<Pet> pets;
  final List<Event> events;
  final List<Reminder> reminders;
  final List<ActivitySubcategory> activitySubcategories;

  bool get isEmpty =>
      households.isEmpty &&
      pets.isEmpty &&
      events.isEmpty &&
      reminders.isEmpty &&
      activitySubcategories.isEmpty;
}

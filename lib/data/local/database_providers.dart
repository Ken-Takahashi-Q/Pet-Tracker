import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Singleton Drift database instance, closed when the ProviderContainer disposes.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Ensures a local household exists on first launch and returns its UUID.
final localHouseholdIdProvider = FutureProvider<String>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  return db.ensureLocalHousehold();
});

/// Live stream of active pets in the local household.
final petsStreamProvider = StreamProvider<List<Pet>>((ref) async* {
  final householdId = await ref.watch(localHouseholdIdProvider.future);
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchPets(householdId);
});

/// Live stream of timeline events, optionally filtered to a single pet.
final timelineStreamProvider =
    StreamProvider.family<List<Event>, String?>((ref, petId) async* {
  final householdId = await ref.watch(localHouseholdIdProvider.future);
  final db = ref.watch(appDatabaseProvider);
  if (petId == null) {
    yield* db.watchAllTimeline(householdId);
  } else {
    yield* db.watchTimeline(petId);
  }
});

/// Live stream of events logged today across the local household.
final todayEventsStreamProvider = StreamProvider<List<Event>>((ref) async* {
  final householdId = await ref.watch(localHouseholdIdProvider.future);
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchTodayEvents(householdId);
});

/// Live stream of active upcoming reminders in the local household.
final upcomingRemindersStreamProvider =
    StreamProvider<List<Reminder>>((ref) async* {
  final householdId = await ref.watch(localHouseholdIdProvider.future);
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchUpcomingReminders(householdId);
});

/// Live stream of the latest weight entry for a pet.
final latestWeightProvider =
    StreamProvider.family<Event?, String>((ref, petId) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchLatestWeight(petId);
});

/// Live stream of a single pet by ID.
final petByIdStreamProvider =
    StreamProvider.family<Pet?, String>((ref, petId) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchPet(petId);
});

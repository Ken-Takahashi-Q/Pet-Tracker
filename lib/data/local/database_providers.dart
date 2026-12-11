import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_provider.dart';
import 'app_database.dart';

/// Singleton Drift database instance, closed when the ProviderContainer disposes.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Persists the user's selected active household ID across launches.
final selectedHouseholdIdProvider =
    StateNotifierProvider<SelectedHouseholdNotifier, String?>((ref) {
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  return SelectedHouseholdNotifier(userId);
});

class SelectedHouseholdNotifier extends StateNotifier<String?> {
  SelectedHouseholdNotifier(this._userId, {String? initialId})
      : super(initialId) {
    if (initialId == null) {
      _load();
    } else {
      _userChanged = true;
    }
  }

  final String? _userId;
  bool _userChanged = false;

  String get _prefsKey => 'selected_household_${_userId ?? 'guest'}';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged || !mounted) return;
    final stored = prefs.getString(_prefsKey);
    if (stored != null && stored.isNotEmpty) {
      state = stored;
    }
  }

  Future<void> selectHousehold(String? householdId) async {
    _userChanged = true;
    state = householdId;
    final prefs = await SharedPreferences.getInstance();
    if (householdId == null || householdId.isEmpty) {
      await prefs.remove(_prefsKey);
    } else {
      await prefs.setString(_prefsKey, householdId);
    }
  }
}

/// Ensures an active household exists for the active user (honoring
/// [selectedHouseholdIdProvider] when valid) and returns its UUID.
final localHouseholdIdProvider = FutureProvider<String>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  final selectedId = ref.watch(selectedHouseholdIdProvider);
  if (selectedId != null && selectedId.isNotEmpty) {
    final active = await db.getHousehold(selectedId);
    if (active != null) return active.id;
  }
  return db.ensureLocalHousehold(ownerUserId: userId);
});

/// Live stream of the currently active household record.
final activeHouseholdStreamProvider = StreamProvider<Household?>((ref) async* {
  final householdId = await ref.watch(localHouseholdIdProvider.future);
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchHousehold(householdId);
});

/// Persists user-defined pet ordering across launches.
final petOrderProvider =
    StateNotifierProvider<PetOrderNotifier, List<String>>((ref) {
  return PetOrderNotifier();
});

class PetOrderNotifier extends StateNotifier<List<String>> {
  PetOrderNotifier() : super(const []) {
    _load();
  }

  static const String _key = 'pet_order_v1';
  bool _userChanged = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged || !mounted) return;
    final stored = prefs.getStringList(_key);
    if (stored != null && stored.isNotEmpty) {
      state = List<String>.unmodifiable(stored);
    }
  }

  Future<void> setOrder(List<String> orderedIds) async {
    _userChanged = true;
    final next = List<String>.unmodifiable(orderedIds);
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, next);
  }
}

/// Sorts [pets] by [order], keeping any newly added pets in their original
/// relative order after ordered entries.
List<Pet> applyPetOrder(List<Pet> pets, List<String> order) {
  if (order.isEmpty || pets.length <= 1) return pets;
  final rank = <String, int>{
    for (var i = 0; i < order.length; i++) order[i]: i,
  };
  final sorted = List<Pet>.from(pets);
  sorted.sort((a, b) {
    final ra = rank[a.id];
    final rb = rank[b.id];
    if (ra != null && rb != null) return ra.compareTo(rb);
    if (ra != null) return -1;
    if (rb != null) return 1;
    return 0;
  });
  return sorted;
}

/// Live stream of active pets in the local household, honoring [petOrderProvider].
final petsStreamProvider = StreamProvider<List<Pet>>((ref) async* {
  final householdId = await ref.watch(localHouseholdIdProvider.future);
  final db = ref.watch(appDatabaseProvider);
  final order = ref.watch(petOrderProvider);
  yield* db.watchPets(householdId).map((pets) => applyPetOrder(pets, order));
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

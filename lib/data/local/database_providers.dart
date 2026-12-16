import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:async';

import '../../core/auth/auth_provider.dart';
import '../../domain/activity_subcategory.dart';
import '../remote/firestore_sync_service.dart';
import '../remote/household_invite_service.dart';
import 'app_database.dart';
import 'tables.dart';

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
/// [selectedHouseholdIdProvider] when valid). When signed in with no cached
/// owned home yet, waits for the initial Firestore sync pull and invited-home
/// lookup before falling back to creating 1 empty owned household.
final FutureProvider<String> localHouseholdIdProvider =
    FutureProvider<String>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  final authUser = ref.watch(authProvider.select((s) => s.user));
  final signedOut = ref.watch(authProvider.select((s) => s.signedOut));
  final userId = authUser?.id;
  final selectedId = ref.watch(selectedHouseholdIdProvider);

  // After explicit sign-out, do not create a stray guest household while
  // navigating back to the sign-in screen.
  if (signedOut && userId == null) {
    return Completer<String>().future;
  }

  final inviteRepo = ref.read(householdInviteRepositoryProvider);
  final cachedHomes = (userId != null && userId.isNotEmpty)
      ? await inviteRepo.homesForUser(userId)
      : const [];
  final cachedHomeIds = {for (final h in cachedHomes) h.householdId};

  if (selectedId != null && selectedId.isNotEmpty) {
    final active = await db.getHousehold(selectedId);
    if (active != null && active.deletedAt == null) {
      final belongsToUser = userId == null || userId.isEmpty
          ? active.createdBy == null
          : (active.createdBy == userId || cachedHomeIds.contains(active.id));
      if (belongsToUser) return active.id;
    }
  }

  if (userId != null && userId.isNotEmpty) {
    // Fast local-first path: reopen or offline re-login when data is already cached.
    final cachedOwnedId = await db.findFirstOwnedHouseholdId(userId);
    if (cachedOwnedId != null) return cachedOwnedId;

    for (final cachedHome in cachedHomes) {
      final joined = await db.getHousehold(cachedHome.householdId);
      if (joined != null) return joined.id;
    }

    // Fresh sign-in / new device: wait for Firestore pull before creating a new home.
    await ref.read(firestoreSyncProvider).waitForInitialPull(userId);

    // Also pull invited (and owned) homes from /householdInvites.
    final remoteHomes = await inviteRepo.syncUserHouseholdsFromRemote(
      userId,
      currentUserName: authUser?.displayName,
      currentUserEmail: authUser?.email,
    );
    final sharedOwners = <String, String>{};
    for (final remoteHome in remoteHomes) {
      if (remoteHome.ownerUserId != userId) {
        await db.ensureHouseholdRow(
          id: remoteHome.householdId,
          name: remoteHome.householdName,
          createdBy: remoteHome.ownerUserId,
          notify: false,
        );
        sharedOwners[remoteHome.householdId] = remoteHome.ownerUserId;
      }
    }
    if (sharedOwners.isNotEmpty) {
      await ref
          .read(firestoreSyncProvider)
          .registerAndPullSharedHouseholds(sharedOwners);
    }

    if (selectedId != null && selectedId.isNotEmpty) {
      final activeAfterPull = await db.getHousehold(selectedId);
      if (activeAfterPull != null) return activeAfterPull.id;
    }

    final ownedAfterPull = await db.findFirstOwnedHouseholdId(userId);
    if (ownedAfterPull != null) return ownedAfterPull;

    for (final remoteHome in remoteHomes) {
      final joined = await db.getHousehold(remoteHome.householdId);
      if (joined != null) return joined.id;
    }
  }

  return db.ensureLocalHousehold(ownerUserId: userId);
});

/// Live stream of the currently active household record.
final activeHouseholdStreamProvider = StreamProvider<Household?>((ref) async* {
  final householdId = await ref.watch(localHouseholdIdProvider.future);
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchHousehold(householdId);
});

/// Persists user-defined pet ordering per account across launches.
final petOrderProvider =
    StateNotifierProvider<PetOrderNotifier, List<String>>((ref) {
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  return PetOrderNotifier(userId);
});

class PetOrderNotifier extends StateNotifier<List<String>> {
  PetOrderNotifier([this._userId]) : super(const []) {
    _load();
  }

  final String? _userId;
  static const String _legacyKey = 'pet_order_v1';
  bool _userChanged = false;
  int _localRevision = 0;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _remoteSub;

  String get _key => 'pet_order_${_userId ?? 'guest'}';

  DocumentReference<Map<String, dynamic>>? get _remoteRef {
    final userId = _userId;
    if (userId == null || userId.isEmpty || Firebase.apps.isEmpty) return null;
    if (FirebaseAuth.instance.currentUser?.uid != userId) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('preferences')
        .doc('petOrder');
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged || !mounted) return;

    // Never fall back to the old global key for signed-in accounts: doing so
    // caused one account's order to leak into another account on the same device.
    final stored = prefs.getStringList(_key) ??
        (_userId == null ? prefs.getStringList(_legacyKey) : null);
    if (stored != null && stored.isNotEmpty) {
      state = List<String>.unmodifiable(stored);
    }

    final remoteRef = _remoteRef;
    if (remoteRef == null) return;
    final revisionAtSubscribe = _localRevision;
    _remoteSub = remoteRef.snapshots().listen(
      (snapshot) async {
        if (!mounted) return;
        // Firestore emits a cache snapshot before the server snapshot. Do not
        // treat a cache miss as a missing cloud preference and overwrite data.
        if (snapshot.metadata.isFromCache && !snapshot.exists) return;
        if (!snapshot.exists) {
          // Migrate a pre-existing local order once, or create the cloud
          // preference on the first reorder from this device.
          if (state.isNotEmpty || _localRevision > revisionAtSubscribe) {
            await _writeRemote(remoteRef, state);
          }
          return;
        }
        final rawIds = snapshot.data()?['petIds'];
        final ids = rawIds is List
            ? rawIds.whereType<String>().toList(growable: false)
            : const <String>[];
        state = List<String>.unmodifiable(ids);
        await prefs.setStringList(_key, ids);
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Pet order sync listen failed: $error');
      },
    );
  }

  Future<void> _writeRemote(
    DocumentReference<Map<String, dynamic>> remoteRef,
    List<String> ids,
  ) async {
    try {
      await remoteRef.set({
        'petIds': ids,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (error) {
      debugPrint('Pet order sync write failed: $error');
    }
  }

  Future<void> setOrder(List<String> orderedIds) async {
    _userChanged = true;
    _localRevision++;
    final next = List<String>.unmodifiable(orderedIds);
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, next);
    final remoteRef = _remoteRef;
    if (remoteRef != null) await _writeRemote(remoteRef, next);
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    super.dispose();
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

/// Live custom subcategories for the active household and event type.
final activitySubcategoriesStreamProvider =
    StreamProvider.family<List<ActivitySubcategory>, EventType>((ref, type) async* {
  final householdId = await ref.watch(localHouseholdIdProvider.future);
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchActivitySubcategories(householdId, type: type);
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

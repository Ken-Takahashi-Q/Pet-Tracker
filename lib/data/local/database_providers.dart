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
    : _latestId = initialId,
      super(initialId) {
    if (initialId == null) {
      _loadFuture = _load();
    } else {
      _userChanged = true;
      _loadFuture = Future<void>.value();
    }
  }

  final String? _userId;
  bool _userChanged = false;
  String? _latestId;
  late final Future<void> _loadFuture;

  String get _prefsKey => 'selected_household_${_userId ?? 'guest'}';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userChanged) return;
    final stored = prefs.getString(_prefsKey);
    if (stored != null && stored.isNotEmpty) {
      _latestId = stored;
      if (mounted) {
        state = stored;
      }
    }
  }

  Future<String?> ensureLoaded() async {
    await _loadFuture;
    return _latestId;
  }

  Future<void> reloadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (!mounted) return;
    final stored = prefs.getString(_prefsKey);
    if (stored != null && stored.isNotEmpty && stored != state) {
      _latestId = stored;
      state = stored;
    }
  }

  Future<void> selectHousehold(String? householdId) async {
    _userChanged = true;
    _latestId = (householdId == null || householdId.isEmpty)
        ? null
        : householdId;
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
final FutureProvider<String> localHouseholdIdProvider = FutureProvider<String>((
  ref,
) async {
  final db = ref.watch(appDatabaseProvider);
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  final signedOut = ref.watch(authProvider.select((s) => s.signedOut));
  final selectedId =
      ref.watch(selectedHouseholdIdProvider) ??
      await ref.read(selectedHouseholdIdProvider.notifier).ensureLoaded();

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
    final pullConfirmed = await ref
        .read(firestoreSyncProvider)
        .confirmInitialPull(userId);
    if (!pullConfirmed) {
      // Firestore could not be reached, so we cannot tell "new account" from
      // "existing account". Creating a home now would duplicate it. The
      // coordinator keeps retrying and rebuilds this provider when it works.
      throw StateError('Could not load your homes. Check your connection.');
    }

    // Also pull invited (and owned) homes from /householdInvites.
    final authUser = ref.read(authProvider).user;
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

/// Stable active household ID that only notifies dependents when the
/// resolved household ID actually changes (or on explicit sign-out).
final activeHouseholdIdProvider = Provider<String?>((ref) {
  final isSignedOut = ref.watch(
    authProvider.select((s) => s.signedOut && s.user == null),
  );
  if (isSignedOut) return null;
  return ref.watch(
    localHouseholdIdProvider.select((async) => async.valueOrNull),
  );
});

/// Live stream of the currently active household record.
final activeHouseholdStreamProvider = StreamProvider<Household?>((ref) async* {
  final householdId = ref.watch(activeHouseholdIdProvider);
  if (householdId == null) {
    await Completer<void>().future;
    return;
  }
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchHousehold(householdId);
});

/// Persists pet ordering at household scope so every household member
/// observes the same order on every signed-in device.
final petOrderProvider = StateNotifierProvider<PetOrderNotifier, List<String>>((
  ref,
) {
  final householdId = ref.watch(activeHouseholdIdProvider);
  final db = ref.watch(appDatabaseProvider);
  return PetOrderNotifier(householdId, db);
});

class PetOrderNotifier extends StateNotifier<List<String>> {
  PetOrderNotifier(
    this._householdId,
    this._db, {
    @visibleForTesting this.remoteOrderStream,
    @visibleForTesting this.remoteOrderWriter,
  }) : super(const []) {
    final householdId = _householdId;
    if (householdId != null && householdId.isNotEmpty) _load();
  }

  final String? _householdId;
  final AppDatabase _db;
  @visibleForTesting
  final Stream<List<String>?> Function()? remoteOrderStream;
  @visibleForTesting
  final Future<bool> Function(List<String> ids)? remoteOrderWriter;

  bool _userChanged = false;
  bool _writingRemote = false;
  bool _lastWriteFailed = false;
  bool _pushedInitialLocalOrder = false;
  int _localRevision = 0;
  StreamSubscription<dynamic>? _remoteSub;

  String get _key => 'pet_order_household_${_householdId ?? 'none'}';

  Future<DocumentReference<Map<String, dynamic>>?> _remoteRef() async {
    final householdId = _householdId;
    if (householdId == null || householdId.isEmpty || Firebase.apps.isEmpty) {
      return null;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    final household = await _db.getHousehold(householdId);
    final ownerUserId = household?.createdBy;
    if (ownerUserId == null || ownerUserId.isEmpty) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(ownerUserId)
        .collection('households')
        .doc(householdId);
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (!_userChanged) {
      final stored = prefs.getStringList(_key);
      if (stored != null && stored.isNotEmpty) {
        state = List<String>.unmodifiable(stored);
      }
    }

    final testStream = remoteOrderStream;
    if (testStream != null) {
      _remoteSub = testStream().listen((ids) async {
        await _handleRemoteOrder(
          ids,
          exists: true,
          isFromCache: false,
          hasPendingWrites: false,
          prefs: prefs,
        );
      });
      return;
    }

    final remoteRef = await _remoteRef();
    if (!mounted || remoteRef == null) return;
    _remoteSub = remoteRef.snapshots().listen(
      (snapshot) async {
        final rawIds = snapshot.data()?['petIds'];
        final ids = rawIds is List
            ? rawIds.whereType<String>().toList(growable: false)
            : null;
        await _handleRemoteOrder(
          ids,
          exists: snapshot.exists,
          isFromCache: snapshot.metadata.isFromCache,
          hasPendingWrites: snapshot.metadata.hasPendingWrites,
          prefs: prefs,
          remoteRef: remoteRef,
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Household pet order sync listen failed: $error');
      },
    );
  }

  Future<void> _handleRemoteOrder(
    List<String>? remoteIds, {
    required bool exists,
    required bool isFromCache,
    required bool hasPendingWrites,
    required SharedPreferences prefs,
    DocumentReference<Map<String, dynamic>>? remoteRef,
  }) async {
    if (!mounted || hasPendingWrites || _writingRemote || _lastWriteFailed) {
      return;
    }
    if (isFromCache && !exists) return;

    if (!exists || remoteIds == null) {
      if (state.isNotEmpty && !_pushedInitialLocalOrder) {
        _pushedInitialLocalOrder = true;
        await _pushOrder(remoteRef, state);
      }
      return;
    }
    if (remoteIds.isEmpty || listEquals(remoteIds, state)) return;
    state = List<String>.unmodifiable(remoteIds);
    await prefs.setStringList(_key, remoteIds);
  }

  Future<bool> _pushOrder(
    DocumentReference<Map<String, dynamic>>? remoteRef,
    List<String> ids,
  ) async {
    final writer = remoteOrderWriter;
    if (writer != null) {
      try {
        return await writer(ids);
      } catch (_) {
        return false;
      }
    }
    if (remoteRef == null) return true;
    return _writeRemote(remoteRef, ids);
  }

  Future<bool> _writeRemote(
    DocumentReference<Map<String, dynamic>> remoteRef,
    List<String> ids,
  ) async {
    try {
      await remoteRef.update({
        'petIds': ids,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (error) {
      debugPrint('Household pet order sync write failed: $error');
      return false;
    }
  }

  Future<void> setOrder(List<String> orderedIds) async {
    _userChanged = true;
    _localRevision++;
    final writeRev = _localRevision;
    final next = List<String>.unmodifiable(orderedIds);
    state = next;
    _writingRemote = true;
    _lastWriteFailed = false;
    _pushedInitialLocalOrder = true;
    var ok = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, next);
      final remoteRef = remoteOrderWriter == null ? await _remoteRef() : null;
      ok = await _pushOrder(remoteRef, next);
    } finally {
      if (_localRevision == writeRev) {
        _lastWriteFailed = !ok;
        _writingRemote = false;
      }
    }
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

final _rawPetsStreamProvider = StreamProvider<List<Pet>>((ref) async* {
  final householdId = ref.watch(activeHouseholdIdProvider);
  if (householdId == null) {
    await Completer<void>().future;
    return;
  }
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchPets(householdId);
});

/// Live stream of active pets in the local household, synchronously sorted by
/// [petOrderProvider] so drag-to-reorder updates on the exact same frame.
final petsStreamProvider = Provider<AsyncValue<List<Pet>>>((ref) {
  final rawPetsAsync = ref.watch(_rawPetsStreamProvider);
  final order = ref.watch(petOrderProvider);
  if (rawPetsAsync.hasValue) {
    final data = AsyncData<List<Pet>>(
      applyPetOrder(rawPetsAsync.requireValue, order),
    );
    if (rawPetsAsync.isLoading) {
      return const AsyncLoading<List<Pet>>().copyWithPrevious(
        data,
        isRefresh: rawPetsAsync.isRefreshing,
      );
    }
    if (rawPetsAsync.hasError) {
      return AsyncError<List<Pet>>(
        rawPetsAsync.error!,
        rawPetsAsync.stackTrace!,
      ).copyWithPrevious(data);
    }
    return data;
  }
  return rawPetsAsync.whenData((pets) => applyPetOrder(pets, order));
});

/// Live custom subcategories for the active household and event type.
final activitySubcategoriesStreamProvider =
    StreamProvider.family<List<ActivitySubcategory>, EventType>((
      ref,
      type,
    ) async* {
      final householdId = ref.watch(activeHouseholdIdProvider);
      if (householdId == null) {
        await Completer<void>().future;
        return;
      }
      final db = ref.watch(appDatabaseProvider);
      yield* db.watchActivitySubcategories(householdId, type: type);
    });

/// Live stream of timeline events, optionally filtered to a single pet.
final timelineStreamProvider = StreamProvider.family<List<Event>, String?>((
  ref,
  petId,
) async* {
  final db = ref.watch(appDatabaseProvider);
  if (petId != null) {
    yield* db.watchTimeline(petId);
    return;
  }
  final householdId = ref.watch(activeHouseholdIdProvider);
  if (householdId == null) {
    await Completer<void>().future;
    return;
  }
  yield* db.watchAllTimeline(householdId);
});

/// Live stream of events logged today across the local household.
final todayEventsStreamProvider = StreamProvider<List<Event>>((ref) async* {
  final householdId = ref.watch(activeHouseholdIdProvider);
  if (householdId == null) {
    await Completer<void>().future;
    return;
  }
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchTodayEvents(householdId);
});

/// Live stream of active upcoming reminders in the local household.
final upcomingRemindersStreamProvider = StreamProvider<List<Reminder>>((
  ref,
) async* {
  final householdId = ref.watch(activeHouseholdIdProvider);
  if (householdId == null) {
    await Completer<void>().future;
    return;
  }
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchUpcomingReminders(householdId);
});

/// Live stream of the latest weight entry for a pet.
final latestWeightProvider = StreamProvider.family<Event?, String>((
  ref,
  petId,
) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchLatestWeight(petId);
});

/// Live stream of a single pet by ID.
final petByIdStreamProvider = StreamProvider.family<Pet?, String>((ref, petId) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchPet(petId);
});

/// Live count of non-deleted events for a single pet (`SELECT COUNT(*)`).
final petEventCountStreamProvider = StreamProvider.family<int, String>((
  ref,
  petId,
) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchPetEventCount(petId);
});

/// Live stream of expense events (`amountMinor > 0`), optionally filtered by pet.
final expenseEventsStreamProvider = StreamProvider.family<List<Event>, String?>(
  (ref, petId) async* {
    final householdId = ref.watch(activeHouseholdIdProvider);
    if (householdId == null) {
      await Completer<void>().future;
      return;
    }
    final db = ref.watch(appDatabaseProvider);
    yield* db.watchExpenseEvents(householdId: householdId, petId: petId);
  },
);

/// Live stream of pending scheduled events (future, overdue, or updated today).
final pendingScheduledEventsStreamProvider = StreamProvider<List<Event>>((
  ref,
) async* {
  final householdId = ref.watch(activeHouseholdIdProvider);
  if (householdId == null) {
    await Completer<void>().future;
    return;
  }
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchPendingScheduledEvents(householdId);
});

/// Live stream of weight events across the active household.
final householdWeightEventsStreamProvider = StreamProvider<List<Event>>((
  ref,
) async* {
  final householdId = ref.watch(activeHouseholdIdProvider);
  if (householdId == null) {
    await Completer<void>().future;
    return;
  }
  final db = ref.watch(appDatabaseProvider);
  yield* db.watchHouseholdWeightEvents(householdId);
});

/// Live stream of events within a bounded window (`-7d .. +2d`) around
/// [anchorDate] (normalized to date-only for stable family caching).
final careWindowEventsStreamProvider =
    StreamProvider.family<List<Event>, DateTime>((ref, anchorDate) async* {
      final householdId = ref.watch(activeHouseholdIdProvider);
      if (householdId == null) {
        await Completer<void>().future;
        return;
      }
      final db = ref.watch(appDatabaseProvider);
      yield* db.watchCareWindowEvents(
        householdId: householdId,
        anchorDate: anchorDate,
      );
    });

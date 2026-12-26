import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/core/auth/auth_provider.dart';
import 'package:pet_tracker/core/widgets/app_skeleton.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/database_providers.dart';
import 'package:pet_tracker/data/local/tables.dart';
import 'package:pet_tracker/data/remote/firestore_sync_service.dart';
import 'package:pet_tracker/data/remote/household_invite_service.dart';
import 'package:pet_tracker/data/remote/sync_status.dart';
import 'package:pet_tracker/features/today/today_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryRemoteSyncAdapter implements RemoteSyncAdapter {
  final Map<String, UserSyncSnapshot> store = {};

  @override
  Future<UserSyncSnapshot?> pullUserSnapshot(String userId) async {
    return store[userId];
  }

  @override
  Future<void> pushUserSnapshot(
    String userId,
    UserSyncSnapshot snapshot,
  ) async {
    store[userId] = snapshot;
  }
}

class _FailingRemoteSyncAdapter implements RemoteSyncAdapter {
  @override
  Future<UserSyncSnapshot?> pullUserSnapshot(String userId) async => null;

  @override
  Future<void> pushUserSnapshot(
    String userId,
    UserSyncSnapshot snapshot,
  ) async {
    throw StateError('push rejected');
  }
}

void main() {
  test('sync status becomes synced after a successful push', () async {
    const uid = 'fb-uid-status-ok';
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final coordinator = FirestoreSyncCoordinator(
      db: db,
      adapter: _InMemoryRemoteSyncAdapter(),
    );
    addTearDown(coordinator.dispose);

    db.currentUserId = uid;
    coordinator.setActiveUser(uid);
    final h = await db.ensureLocalHousehold(ownerUserId: uid);
    await db.addPet(householdId: h, name: 'Mochi', species: 'dog');
    await coordinator.syncForUser(uid);

    expect(coordinator.status.value.phase, SyncPhase.synced);
    expect(coordinator.status.value.unsyncablePets, 0);
    expect(coordinator.status.value.lastSyncedAt, isNotNull);
  });

  test('sync status shows error (not synced) when the push fails', () async {
    const uid = 'fb-uid-status-fail';
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final coordinator = FirestoreSyncCoordinator(
      db: db,
      adapter: _FailingRemoteSyncAdapter(),
    );
    addTearDown(coordinator.dispose);

    db.currentUserId = uid;
    coordinator.setActiveUser(uid);
    final h = await db.ensureLocalHousehold(ownerUserId: uid);
    await db.addPet(householdId: h, name: 'Mochi', species: 'dog');
    await coordinator.syncForUser(uid);

    expect(coordinator.status.value.phase, SyncPhase.error);
    expect(coordinator.status.value.lastSyncedAt, isNull);
  });

  test('Email 1 data stays isolated from Email 2 across logout/login and restores on fresh DB', () async {
    final remote = _InMemoryRemoteSyncAdapter();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final coordinator = FirestoreSyncCoordinator(db: db, adapter: remote);
    addTearDown(coordinator.dispose);

    // 1. Email 1 logs in, creates a pet + event + reminder, and syncs to remote.
    const email1 = 'fb-uid-email1';
    db.currentUserId = email1;
    coordinator.setActiveUser(email1);
    final h1 = await db.ensureLocalHousehold(ownerUserId: email1);
    final pet1 = await db.addPet(
      householdId: h1,
      name: 'Mochi',
      species: 'dog',
    );
    final vaccineCategoryId = await db.addActivitySubcategory(
      householdId: h1,
      eventType: EventType.vaccine,
      nameEn: 'Annual booster',
      nameTh: 'วัคซีนประจำปี',
    );
    await db.addEvent(
      householdId: h1,
      petId: pet1,
      type: EventType.vaccine,
      title: 'Rabies',
      subcategoryId: vaccineCategoryId,
    );
    await db.addReminder(
      householdId: h1,
      petId: pet1,
      title: 'Booster',
      eventType: EventType.vaccine,
      nextDue: DateTime(2027, 1, 15, 9, 0),
    );
    await coordinator.syncForUser(email1);

    expect(remote.store[email1]?.pets.length, 1);
    expect(remote.store[email1]?.pets.single.name, 'Mochi');
    expect(
      remote.store[email1]?.activitySubcategories.single.id,
      vaccineCategoryId,
    );

    // 2. Email 1 logs out, Email 2 logs in on the same device.
    db.currentUserId = null;
    coordinator.setActiveUser(null);

    const email2 = 'fb-uid-email2';
    db.currentUserId = email2;
    await coordinator.syncForUser(email2);
    final h2 = await db.ensureLocalHousehold(ownerUserId: email2);

    expect(h2, isNot(equals(h1)));
    expect(await db.watchPets(h2).first, isEmpty);
    expect(await db.watchAllTimeline(h2).first, isEmpty);
    expect(await db.watchUpcomingReminders(h2).first, isEmpty);

    // 3. Email 1 logs in on a brand-new empty DB -> sync restores all records.
    await db.close();
    final freshDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(freshDb.close);
    final freshCoordinator = FirestoreSyncCoordinator(
      db: freshDb,
      adapter: remote,
    );
    addTearDown(freshCoordinator.dispose);

    freshDb.currentUserId = email1;
    await freshCoordinator.syncForUser(email1);
    final restoredHousehold = await freshDb.ensureLocalHousehold(
      ownerUserId: email1,
    );
    expect(restoredHousehold, h1);

    final restoredPets = await freshDb.watchPets(restoredHousehold).first;
    expect(restoredPets.length, 1);
    expect(restoredPets.single.name, 'Mochi');

    final restoredEvents = await freshDb
        .watchAllTimeline(restoredHousehold)
        .first;
    expect(restoredEvents.length, 1);
    expect(restoredEvents.single.title, 'Rabies');

    final restoredReminders = await freshDb
        .watchUpcomingReminders(restoredHousehold)
        .first;
    expect(restoredReminders.length, 1);
    expect(restoredReminders.single.title, 'Booster');
    final restoredCategories = await freshDb
        .watchActivitySubcategories(restoredHousehold, type: EventType.vaccine)
        .first;
    expect(restoredCategories.single.id, vaccineCategoryId);
    expect(restoredCategories.single.nameTh, 'วัคซีนประจำปี');
  });

  test('getAllRecordsForUser strictly excludes foreign and invited household records', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    // Owner 1 creates a household with a pet, event, and reminder.
    db.currentUserId = 'user-1';
    final h1 = await db.ensureLocalHousehold(ownerUserId: 'user-1');
    final pet1 = await db.addPet(
      householdId: h1,
      name: 'Mochi',
      species: 'dog',
    );
    await db.addEvent(
      householdId: h1,
      petId: pet1,
      type: EventType.meal,
      title: 'Breakfast',
    );
    await db.addReminder(
      householdId: h1,
      petId: pet1,
      title: 'Checkup',
      eventType: EventType.vetVisit,
      nextDue: DateTime(2027, 2, 1, 9, 0),
    );

    // Invited household owned by user-2; user-1 also logs an event inside it.
    await db.ensureHouseholdRow(
      id: 'invited-hh',
      name: 'Friend Villa',
      createdBy: 'user-2',
    );
    db.currentUserId = 'user-2';
    final invitedPet = await db.addPet(
      householdId: 'invited-hh',
      name: 'Luna',
      species: 'cat',
    );
    db.currentUserId = 'user-1';
    await db.addEvent(
      householdId: 'invited-hh',
      petId: invitedPet,
      type: EventType.walk,
      title: 'Walk Luna',
    );

    final snap1 = await db.getAllRecordsForUser('user-1');
    expect(snap1.households.map((h) => h.id), [h1]);
    expect(snap1.pets.map((p) => p.id), [pet1]);
    expect(snap1.events.length, 1);
    expect(snap1.events.single.householdId, h1);
    expect(snap1.reminders.length, 1);
    expect(snap1.reminders.single.householdId, h1);

    // User-3 has no owned households -> empty snapshot (even though invited-hh exists).
    final snap3 = await db.getAllRecordsForUser('user-3');
    expect(snap3.isEmpty, isTrue);
  });

  test('signOut clears local DB and user-scoped prefs while preserving device UI settings', () async {
    SharedPreferences.setMockInitialValues({
      'app_language': 'th',
      'theme_mode': 'dark',
      'weight_unit': 'lb',
      'household_sharing_v1': '{"h1":{}}',
      'household_notifications_v1': '[]',
      'pet_order_v1': ['p1'],
      'selected_household_u-1': 'h1',
    });
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        googleAuthAdapterProvider.overrideWithValue(
          _TestGoogleAdapter(
            const AuthUser(
              id: 'u-1',
              email: 'u1@example.com',
              displayName: 'Ken',
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(authProvider.notifier);
    await notifier.ready;
    expect(await notifier.signInWithGoogle(), isTrue);

    final h1 = await db.ensureLocalHousehold(ownerUserId: 'u-1');
    await db.addPet(householdId: h1, name: 'Mochi', species: 'dog');
    expect((await db.select(db.households).get()).length, 1);
    expect((await db.select(db.pets).get()).length, 1);

    await notifier.signOut(purgeLocalUserData: true);

    expect(db.currentUserId, isNull);
    expect(await db.select(db.households).get(), isEmpty);
    expect(await db.select(db.pets).get(), isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('auth_user_v1'), isNull);
    expect(prefs.getString('household_sharing_v1'), isNull);
    expect(prefs.getString('household_notifications_v1'), isNull);
    expect(prefs.getStringList('pet_order_v1'), isNull);
    expect(prefs.getString('selected_household_u-1'), isNull);
    // Device-level UI preferences remain intact.
    expect(prefs.getString('app_language'), 'th');
    expect(prefs.getString('theme_mode'), 'dark');
    expect(prefs.getString('weight_unit'), 'lb');
  });

  testWidgets(
    'localHouseholdIdProvider waits for initial pull before creating home and TodayScreen shows skeleton while loading',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      SharedPreferences.setMockInitialValues({});
      final pullGate = Completer<void>();
      final remote = _GatedRemoteSyncAdapter(pullGate);
      const userId = 'u-returning';
      final now = DateTime(2026, 5, 1, 10, 0);
      remote.store[userId] = UserSyncSnapshot(
        households: [
          Household(
            id: 'remote-hh-1',
            name: 'Remote Paws',
            createdBy: userId,
            createdAt: now,
            updatedAt: now,
          ),
        ],
        pets: [
          Pet(
            id: 'remote-pet-1',
            householdId: 'remote-hh-1',
            name: 'Mochi',
            species: 'dog',
            foodPortion: 'medium',
            createdBy: userId,
            createdAt: now,
            updatedAt: now,
          ),
        ],
        events: const [],
        reminders: const [],
      );

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      const authUser = AuthUser(
        id: userId,
        email: 'u@example.com',
        displayName: 'Ken',
        provider: 'email',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            remoteSyncAdapterProvider.overrideWithValue(remote),
            authProvider.overrideWith((_) => _FixedAuthNotifier(authUser)),
            householdInviteRepositoryProvider.overrideWithValue(
              HouseholdInviteRepository(
                remoteMemberHomesFetcher: (_) async => const [],
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: TodayScreen(selectedPetId: null, onAddTask: () {}),
            ),
          ),
        ),
      );
      await tester.pump();

      // While remote pull has not resolved, skeleton is displayed and no extra
      // empty household was created locally.
      expect(find.byType(TodayLoadingSkeleton), findsOneWidget);
      final rowsBeforePull = await tester.runAsync(
        () => db.select(db.households).get(),
      );
      expect(rowsBeforePull, isEmpty);

      // Complete pull -> remote household + pet load without creating a second home.
      pullGate.complete();
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        if (find.byType(TodayLoadingSkeleton).evaluate().isEmpty &&
            find.text('Mochi').evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();

      expect(find.byType(TodayLoadingSkeleton), findsNothing);
      expect(find.text('Mochi'), findsWidgets);
      final rowsAfterPull = await tester.runAsync(
        () => db.select(db.households).get(),
      );
      expect(rowsAfterPull?.map((h) => h.id).toList(), ['remote-hh-1']);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  test('backupNow claims unclaimed/email records for active user and excludes other Firebase UIDs', () async {
    final remote = _InMemoryRemoteSyncAdapter();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final coordinator = FirestoreSyncCoordinator(db: db, adapter: remote);
    addTearDown(coordinator.dispose);

    // Stray email-owned household on this device -> should be claimed and backed up.
    db.currentUserId = 'email:alice@example.com';
    final emailHousehold = await db.ensureLocalHousehold();
    await db.addPet(householdId: emailHousehold, name: 'Mochi', species: 'dog');

    // Another Firebase UID's household cached on this device -> must stay excluded.
    db.currentUserId = 'other-firebase-uid';
    final otherHousehold = await db.ensureLocalHousehold();
    await db.addPet(
      householdId: otherHousehold,
      name: 'OtherPet',
      species: 'cat',
    );

    const activeUid = 'google-uid-active';
    db.currentUserId = activeUid;
    coordinator.setActiveUser(activeUid);
    await coordinator.waitForInitialPull(activeUid);

    final ok = await coordinator.backupNow();
    expect(ok, isTrue);

    final pushed = remote.store[activeUid];
    expect(pushed, isNotNull);
    expect(pushed!.households.map((h) => h.id), [emailHousehold]);
    expect(pushed.pets.map((p) => p.name), ['Mochi']);
    expect(pushed.households.single.createdBy, activeUid);
    expect(pushed.pets.single.createdBy, activeUid);
  });

  test('pull-before-push preserves newer remote edits from another device when pushing local changes', () async {
    final remote = _InMemoryRemoteSyncAdapter();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final coordinator = FirestoreSyncCoordinator(db: db, adapter: remote);
    addTearDown(coordinator.dispose);

    const uid = 'multi-device-uid';
    db.currentUserId = uid;
    coordinator.setActiveUser(uid);
    final hId = await db.ensureLocalHousehold(ownerUserId: uid);
    final pet1 = await db.addPet(
      householdId: hId,
      name: 'Mochi',
      species: 'dog',
    );
    await coordinator.syncForUser(uid);

    // Another device updates Mochi on remote with a newer timestamp.
    final newerRemoteTime = DateTime.now().add(const Duration(minutes: 5));
    final initialSnap = remote.store[uid]!;
    remote.store[uid] = UserSyncSnapshot(
      households: initialSnap.households,
      pets: [
        initialSnap.pets.single.copyWith(
          name: 'Mochi Renamed Remotely',
          updatedAt: newerRemoteTime,
        ),
      ],
      events: initialSnap.events,
      reminders: initialSnap.reminders,
      activitySubcategories: initialSnap.activitySubcategories,
    );

    // Local device logs an unrelated meal event and flushes.
    await db.addEvent(
      householdId: hId,
      petId: pet1,
      type: EventType.meal,
      title: 'Breakfast',
    );
    await coordinator.flushNow(force: true);

    final localPet = await db.watchPet(pet1).first;
    expect(localPet?.name, 'Mochi Renamed Remotely');
    expect(remote.store[uid]?.pets.single.name, 'Mochi Renamed Remotely');
    expect(remote.store[uid]?.events.length, 1);
  });

  test('events-only remote pull during push/sync does not invoke onRemoteApplied', () async {
    const uid = 'fb-uid-no-home-invalidate';
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    db.currentUserId = uid;
    final hId = await db.ensureLocalHousehold(ownerUserId: uid);
    final petId = await db.addPet(
      householdId: hId,
      name: 'Mochi',
      species: 'dog',
    );
    final eventId = await db.addEvent(
      householdId: hId,
      petId: petId,
      type: EventType.meal,
      title: 'Breakfast',
    );
    final existingEvent = (await db.getAllRecordsForUser(uid)).events.singleWhere(
      (e) => e.id == eventId,
    );

    // Adapter returns an incremental pull containing only events (no households)
    // regardless of what was pushed.
    final remote = _EventsOnlyPullAdapter([existingEvent]);
    var remoteAppliedCount = 0;
    final coordinator = FirestoreSyncCoordinator(
      db: db,
      adapter: remote,
      onRemoteApplied: () => remoteAppliedCount++,
    );
    addTearDown(coordinator.dispose);

    coordinator.setActiveUser(uid);
    await coordinator.syncForUser(uid);
    await coordinator.flushNow(force: true);

    expect(remoteAppliedCount, 0);
  });
}

class _EventsOnlyPullAdapter implements RemoteSyncAdapter {
  _EventsOnlyPullAdapter(this.events);
  final List<Event> events;

  @override
  Future<UserSyncSnapshot?> pullUserSnapshot(String userId) async {
    return UserSyncSnapshot(
      households: const [],
      pets: const [],
      events: events,
      reminders: const [],
    );
  }

  @override
  Future<void> pushUserSnapshot(
    String userId,
    UserSyncSnapshot snapshot,
  ) async {}
}

class _TestGoogleAdapter implements GoogleAuthAdapter {
  _TestGoogleAdapter(this.user);
  final AuthUser user;

  @override
  Future<AuthUser?> signIn() async => user;

  @override
  Future<AuthUser?> signInSilently() async => null;

  @override
  Future<void> signOut() async {}
}

class _FixedAuthNotifier extends AuthNotifier {
  _FixedAuthNotifier(AuthUser user) : super(_TestGoogleAdapter(user)) {
    state = AuthState(isInitialized: true, user: user);
  }
}

class _GatedRemoteSyncAdapter implements RemoteSyncAdapter {
  _GatedRemoteSyncAdapter(this.pullGate);
  final Completer<void> pullGate;
  final Map<String, UserSyncSnapshot> store = {};

  @override
  Future<UserSyncSnapshot?> pullUserSnapshot(String userId) async {
    await pullGate.future;
    return store[userId];
  }

  @override
  Future<void> pushUserSnapshot(
    String userId,
    UserSyncSnapshot snapshot,
  ) async {
    store[userId] = snapshot;
  }
}

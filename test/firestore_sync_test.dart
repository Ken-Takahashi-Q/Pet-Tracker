import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/tables.dart';
import 'package:pet_tracker/data/remote/firestore_sync_service.dart';

class _InMemoryRemoteSyncAdapter implements RemoteSyncAdapter {
  final Map<String, UserSyncSnapshot> store = {};

  @override
  Future<UserSyncSnapshot?> pullUserSnapshot(String userId) async {
    return store[userId];
  }

  @override
  Future<void> pushUserSnapshot(String userId, UserSyncSnapshot snapshot) async {
    store[userId] = snapshot;
  }
}

void main() {
  test(
      'Email 1 data stays isolated from Email 2 across logout/login and restores on fresh DB',
      () async {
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
    await db.addEvent(
      householdId: h1,
      petId: pet1,
      type: EventType.vaccine,
      title: 'Rabies',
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
    final freshCoordinator =
        FirestoreSyncCoordinator(db: freshDb, adapter: remote);
    addTearDown(freshCoordinator.dispose);

    freshDb.currentUserId = email1;
    await freshCoordinator.syncForUser(email1);
    final restoredHousehold =
        await freshDb.ensureLocalHousehold(ownerUserId: email1);
    expect(restoredHousehold, h1);

    final restoredPets = await freshDb.watchPets(restoredHousehold).first;
    expect(restoredPets.length, 1);
    expect(restoredPets.single.name, 'Mochi');

    final restoredEvents =
        await freshDb.watchAllTimeline(restoredHousehold).first;
    expect(restoredEvents.length, 1);
    expect(restoredEvents.single.title, 'Rabies');

    final restoredReminders =
        await freshDb.watchUpcomingReminders(restoredHousehold).first;
    expect(restoredReminders.length, 1);
    expect(restoredReminders.single.title, 'Booster');
  });
}

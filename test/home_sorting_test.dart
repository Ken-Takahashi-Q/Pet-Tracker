import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/core/auth/auth_provider.dart';
import 'package:pet_tracker/core/billing/revenuecat_service.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/database_providers.dart';
import 'package:pet_tracker/data/remote/household_invite_service.dart';
import 'package:pet_tracker/domain/household_sharing.dart';
import 'package:pet_tracker/features/household/household_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGoogleAdapter implements GoogleAuthAdapter {
  const _FakeGoogleAdapter();

  @override
  Future<AuthUser?> signIn() async => null;

  @override
  Future<AuthUser?> signInSilently() async => null;

  @override
  Future<void> signOut() async {}
}

class _FixedAuthNotifier extends AuthNotifier {
  _FixedAuthNotifier(AuthUser user) : super(const _FakeGoogleAdapter()) {
    state = AuthState(isInitialized: true, user: user);
  }
}

HouseholdShareRecord _makeHome({
  required String id,
  required String name,
  required String ownerUserId,
  required List<HouseholdMember> members,
}) {
  return HouseholdShareRecord(
    householdId: id,
    householdName: name,
    ownerUserId: ownerUserId,
    inviteCode: 'ABCDEF',
    members: members,
    requests: const [],
  );
}

void main() {
  late AppDatabase db;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('sortHomesForUser orders oldest owned home first and later-joined homes last', () {
    const uid = 'u-1';
    final oldestOwned = _makeHome(
      id: 'h-own-old',
      name: 'First Owned',
      ownerUserId: uid,
      members: [
        HouseholdMember(
          userId: uid,
          displayName: 'Ken',
          role: 'owner',
          joinedAt: DateTime(2025, 1, 1),
        ),
      ],
    );
    final newerOwned = _makeHome(
      id: 'h-own-new',
      name: 'Second Owned',
      ownerUserId: uid,
      members: [
        HouseholdMember(
          userId: uid,
          displayName: 'Ken',
          role: 'owner',
          joinedAt: DateTime(2025, 6, 1),
        ),
      ],
    );
    // Joined home created by friend even earlier (2024), but user joined in 2026.
    final earlierJoined = _makeHome(
      id: 'h-join-1',
      name: 'Friend Home A',
      ownerUserId: 'friend-1',
      members: [
        HouseholdMember(
          userId: 'friend-1',
          displayName: 'Friend A',
          role: 'owner',
          joinedAt: DateTime(2024, 1, 1),
        ),
        HouseholdMember(
          userId: uid,
          displayName: 'Ken',
          role: 'member',
          joinedAt: DateTime(2026, 1, 1),
        ),
      ],
    );
    final latestJoined = _makeHome(
      id: 'h-join-2',
      name: 'Friend Home B',
      ownerUserId: 'friend-2',
      members: [
        HouseholdMember(
          userId: 'friend-2',
          displayName: 'Friend B',
          role: 'owner',
          joinedAt: DateTime(2023, 5, 1),
        ),
        HouseholdMember(
          userId: uid,
          displayName: 'Ken',
          role: 'member',
          joinedAt: DateTime(2026, 3, 1),
        ),
      ],
    );

    final sorted = sortHomesForUser([
      latestJoined,
      newerOwned,
      earlierJoined,
      oldestOwned,
    ], uid);

    expect(sorted.map((h) => h.householdId).toList(), [
      'h-own-old',
      'h-own-new',
      'h-join-1',
      'h-join-2',
    ]);
  });

  test('HouseholdInviteRepository.homesForUser returns oldest owned home first and joined homes last', () async {
    final repo = HouseholdInviteRepository(random: Random(7));
    const uid = 'u-1';

    final friendOld = await repo.ensureHouseholdShare(
      householdId: 'hh-friend',
      householdName: 'Friend House',
      ownerUserId: 'u-friend',
      ownerName: 'Mina',
      createdAt: DateTime(2024, 1, 1),
    );
    await repo.ensureHouseholdShare(
      householdId: 'hh-own-1',
      householdName: 'First Home',
      ownerUserId: uid,
      ownerName: 'Ken',
      createdAt: DateTime(2025, 2, 1),
    );

    // Join friend's house as member (2 homes total <= free limit).
    final reqRes = await repo.sendJoinRequest(
      rawCode: friendOld.inviteCode,
      requesterUserId: uid,
      requesterName: 'Ken',
    );
    expect(reqRes.ok, isTrue);
    final acceptRes = await repo.respondToRequest(
      householdId: 'hh-friend',
      requestId: reqRes.request!.id,
      actingUserId: 'u-friend',
      accept: true,
    );
    expect(acceptRes.ok, isTrue);

    // Second owned home (Pro user) should sit after First Home but before joined home.
    await repo.ensureHouseholdShare(
      householdId: 'hh-own-2',
      householdName: 'Second Home',
      ownerUserId: uid,
      ownerName: 'Ken',
      createdAt: DateTime(2025, 10, 1),
    );

    final homes = await repo.homesForUser(uid);
    expect(homes.map((h) => h.householdId).toList(), [
      'hh-own-1',
      'hh-own-2',
      'hh-friend',
    ]);
  });

  testWidgets(
    'HouseholdScreen shows homes oldest-to-newest-joined with Join a home button right after the last home',
    (tester) async {
      const user = AuthUser(
        id: 'u-1',
        email: 'ken@example.com',
        displayName: 'Ken',
        provider: 'email',
      );

      await tester.runAsync(() async {
        db.currentUserId = user.id;
        final own1 = await db.ensureLocalHousehold(ownerUserId: user.id);
        await db.renameHousehold(own1, 'Alpha Oldest');
        await (db.update(db.households)..where((h) => h.id.equals(own1))).write(
          HouseholdsCompanion(createdAt: Value(DateTime(2025, 1, 1))),
        );
        await db.ensureHouseholdRow(
          id: 'hh-own-newer',
          name: 'Beta Newer',
          createdBy: user.id,
        );
        await (db.update(db.households)
              ..where((h) => h.id.equals('hh-own-newer')))
            .write(HouseholdsCompanion(createdAt: Value(DateTime(2025, 8, 1))));

        final repo = HouseholdInviteRepository(random: Random(11));

        await repo.ensureHouseholdShare(
          householdId: own1,
          householdName: 'Alpha Oldest',
          ownerUserId: user.id,
          ownerName: 'Ken',
          ownerEmail: user.email,
          createdAt: DateTime(2025, 1, 1),
        );
        final friendHome = await repo.ensureHouseholdShare(
          householdId: 'hh-joined-last',
          householdName: 'Gamma Joined',
          ownerUserId: 'u-friend',
          ownerName: 'Mina',
          createdAt: DateTime(2024, 1, 1),
        );
        final req = await repo.sendJoinRequest(
          rawCode: friendHome.inviteCode,
          requesterUserId: user.id,
          requesterName: 'Ken',
        );
        expect(req.ok, isTrue);
        await repo.respondToRequest(
          householdId: 'hh-joined-last',
          requestId: req.request!.id,
          actingUserId: 'u-friend',
          accept: true,
        );
        await repo.ensureHouseholdShare(
          householdId: 'hh-own-newer',
          householdName: 'Beta Newer',
          ownerUserId: user.id,
          ownerName: 'Ken',
          ownerEmail: user.email,
          createdAt: DateTime(2025, 8, 1),
        );
        final pendingFriendHome = await repo.ensureHouseholdShare(
          householdId: 'hh-pending-home',
          householdName: 'Delta Pending',
          ownerUserId: 'u-friend-2',
          ownerName: 'Bob',
          createdAt: DateTime(2024, 2, 1),
        );
        final pendingReq = await repo.sendJoinRequest(
          rawCode: pendingFriendHome.inviteCode,
          requesterUserId: user.id,
          requesterName: 'Ken',
          ignoreUserHomeLimit: true,
        );
        expect(pendingReq.ok, isTrue);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(user)),
            isProProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final joinFinder = find.text('Join a home');
      expect(joinFinder, findsOneWidget);

      final yOwn1 = tester.getTopLeft(find.text('Alpha Oldest').first).dy;
      final yOwn2 = tester.getTopLeft(find.text('Beta Newer').first).dy;
      final yJoined = tester.getTopLeft(find.text('Gamma Joined').first).dy;
      final yJoinBtn = tester.getTopLeft(joinFinder).dy;
      final yHomeNameCard = tester.getTopLeft(find.text('Home name')).dy;

      expect(yOwn1, lessThan(yOwn2));
      expect(yOwn2, lessThan(yJoined));
      expect(yJoined, lessThan(yJoinBtn));
      expect(yJoinBtn, lessThan(yHomeNameCard));
      expect(find.textContaining('Mina'), findsWidgets);
      expect(find.textContaining('Ken'), findsWidgets);
      // Outgoing sent requests are only shown while pending (accepted requests are hidden).
      expect(find.text('Accepted'), findsNothing);
      expect(find.text('Gamma Joined'), findsOneWidget);
      expect(find.text('Delta Pending'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'HouseholdScreen also shows Join a home button right after the only home for 1-home user',
    (tester) async {
      const user = AuthUser(
        id: 'u-solo',
        email: 'solo@example.com',
        displayName: 'Solo',
        provider: 'email',
      );

      await tester.runAsync(() async {
        db.currentUserId = user.id;
        final ownId = await db.ensureLocalHousehold(ownerUserId: user.id);
        await db.renameHousehold(ownId, 'Solo Home');
        final repo = HouseholdInviteRepository(random: Random(19));
        await repo.ensureHouseholdShare(
          householdId: ownId,
          householdName: 'Solo Home',
          ownerUserId: user.id,
          ownerName: 'Solo',
          ownerEmail: user.email,
          createdAt: DateTime(2025, 1, 1),
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(user)),
          ],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your households'), findsOneWidget);
      expect(find.text('Join a home'), findsOneWidget);
      final yHomeItem = tester.getTopLeft(find.text('Solo Home').first).dy;
      final yJoinBtn = tester.getTopLeft(find.text('Join a home')).dy;
      final yHomeNameCard = tester.getTopLeft(find.text('Home name')).dy;
      expect(yHomeItem, lessThan(yJoinBtn));
      expect(yJoinBtn, lessThan(yHomeNameCard));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  test('resolveMemberDisplayName uses real name, current user profile, email prefix, then role fallback', () {
    final now = DateTime(2026, 1, 1);

    // 1. Real name takes precedence for other members.
    expect(
      resolveMemberDisplayName(
        member: HouseholdMember(
          userId: 'u-2',
          displayName: 'Mina',
          email: 'mina@example.com',
          role: 'member',
          joinedAt: now,
        ),
        currentUserId: 'u-1',
        ownerFallback: 'เจ้าของบ้าน',
        memberFallback: 'สมาชิก',
      ),
      'Mina',
    );

    // 2. Current user's live profile display name overrides cached placeholder.
    expect(
      resolveMemberDisplayName(
        member: HouseholdMember(
          userId: 'u-1',
          displayName: 'สมาชิก',
          role: 'member',
          joinedAt: now,
        ),
        currentUserId: 'u-1',
        currentUserDisplayName: 'Ken',
        ownerFallback: 'เจ้าของบ้าน',
        memberFallback: 'สมาชิก',
      ),
      'Ken',
    );

    // 3. Placeholder name with email falls back to email local-part instead of "สมาชิก".
    expect(
      resolveMemberDisplayName(
        member: HouseholdMember(
          userId: 'u-3',
          displayName: 'Member',
          email: 'nook.cat@example.com',
          role: 'member',
          joinedAt: now,
        ),
        currentUserId: 'u-1',
        ownerFallback: 'เจ้าของบ้าน',
        memberFallback: 'สมาชิก',
      ),
      'nook.cat',
    );

    // 4. Placeholder name without email falls back to role label.
    expect(
      resolveMemberDisplayName(
        member: HouseholdMember(
          userId: 'u-4',
          displayName: 'Owner',
          role: 'owner',
          joinedAt: now,
        ),
        currentUserId: 'u-1',
        ownerFallback: 'เจ้าของบ้าน',
        memberFallback: 'สมาชิก',
      ),
      'เจ้าของบ้าน',
    );
  });

  test('syncUserHouseholdsFromRemote backfills placeholder remote member names from local join requests', () async {
    final localRepo = HouseholdInviteRepository(random: Random(31));
    final owned = await localRepo.ensureHouseholdShare(
      householdId: 'hh-1',
      householdName: 'My Home',
      ownerUserId: 'u-owner',
      ownerName: 'Ken',
      createdAt: DateTime(2025, 1, 1),
    );
    final req = await localRepo.sendJoinRequest(
      rawCode: owned.inviteCode,
      requesterUserId: 'u-guest',
      requesterName: 'May',
      requesterEmail: 'may@example.com',
    );
    expect(req.ok, isTrue);
    await localRepo.respondToRequest(
      householdId: 'hh-1',
      requestId: req.request!.id,
      actingUserId: 'u-owner',
      accept: true,
    );

    // Remote invite doc comes back without memberNames for u-guest ('Member').
    final remoteMissingNamesRepo = HouseholdInviteRepository(
      random: Random(31),
      remoteMemberHomesFetcher: (uid) async => [
        HouseholdShareRecord(
          householdId: 'hh-1',
          householdName: 'My Home',
          ownerUserId: 'u-owner',
          inviteCode: owned.inviteCode,
          members: [
            HouseholdMember(
              userId: 'u-owner',
              displayName: 'Owner',
              role: 'owner',
              joinedAt: DateTime(2025, 1, 1),
            ),
            HouseholdMember(
              userId: 'u-guest',
              displayName: 'Member',
              role: 'member',
              joinedAt: DateTime(2025, 2, 1),
            ),
          ],
          requests: const [],
        ),
      ],
    );

    final homes = await remoteMissingNamesRepo.syncUserHouseholdsFromRemote(
      'u-owner',
      currentUserName: 'Ken',
      currentUserEmail: 'ken@example.com',
    );
    final merged = homes.single;
    final owner = merged.members.firstWhere((m) => m.userId == 'u-owner');
    final guest = merged.members.firstWhere((m) => m.userId == 'u-guest');
    expect(owner.displayName, 'Ken');
    expect(guest.displayName, 'May');
    expect(guest.email, 'may@example.com');
  });
}

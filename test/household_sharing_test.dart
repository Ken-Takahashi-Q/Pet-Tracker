import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/app/app_shell.dart';
import 'package:pet_tracker/core/auth/auth_provider.dart';
import 'package:pet_tracker/core/billing/revenuecat_service.dart';
import 'package:pet_tracker/core/l10n/app_strings.dart';
import 'package:pet_tracker/core/notifications/notification_service.dart';
import 'package:pet_tracker/core/theme/theme_provider.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/database_providers.dart';
import 'package:pet_tracker/data/remote/household_invite_service.dart';
import 'package:pet_tracker/domain/household_sharing.dart';
import 'package:pet_tracker/features/household/household_screen.dart';
import 'package:pet_tracker/features/settings/settings_screen.dart';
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

class _RecordingNotificationService extends NotificationService {
  final List<({int id, String title, String body})> instantShown = [];
  int cancelAllCalls = 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<bool> areOsNotificationsEnabled() async => true;

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }

  @override
  Future<int> rescheduleUpcoming({
    required List<Reminder> reminders,
    required List<Pet> pets,
  }) async => 0;

  @override
  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    instantShown.add((id: id, title: title, body: body));
  }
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

  test('invite code normalization, validation, and 6-letter generation', () {
    expect(normalizeInviteCode(' ab cdef '), 'ABCDEF');
    expect(isValidInviteCode('abcdef'), isTrue);
    expect(isValidInviteCode('ABCDE'), isFalse);
    expect(isValidInviteCode('ABCDEFG'), isFalse);
    expect(isValidInviteCode('ABC123'), isFalse);

    final generated = generateInviteCode(Random(42));
    expect(generated.length, 6);
    expect(isValidInviteCode(generated), isTrue);
  });

  test('repository handles rename, 6-letter join requests, accept/decline, and 4-member cap', () async {
    final repo = HouseholdInviteRepository(random: Random(7));

    final ownerHome = await repo.ensureHouseholdShare(
      householdId: 'hh-1',
      householdName: 'My household',
      ownerUserId: 'u-owner',
      ownerName: 'Ken',
      ownerEmail: 'ken@example.com',
    );
    expect(ownerHome.inviteCode.length, 6);
    expect(isValidInviteCode(ownerHome.inviteCode), isTrue);
    expect(ownerHome.members.length, 1);

    // Rename home updates stored share record.
    await repo.updateHouseholdName('hh-1', 'Sunny Paws');
    var records = await repo.loadAll();
    expect(records['hh-1']?.householdName, 'Sunny Paws');

    // Invalid code / unknown code / owner self-join checks.
    final badCode = await repo.sendJoinRequest(
      rawCode: '123',
      requesterUserId: 'u-2',
      requesterName: 'Alice',
    );
    expect(badCode.ok, isFalse);
    expect(badCode.error, HouseholdInviteError.invalidCode);

    final missingCode = await repo.sendJoinRequest(
      rawCode: 'ZZZZZZ',
      requesterUserId: 'u-2',
      requesterName: 'Alice',
    );
    expect(missingCode.ok, isFalse);
    expect(missingCode.error, HouseholdInviteError.codeNotFound);

    final selfJoin = await repo.sendJoinRequest(
      rawCode: ownerHome.inviteCode.toLowerCase(),
      requesterUserId: 'u-owner',
      requesterName: 'Ken',
    );
    expect(selfJoin.ok, isFalse);
    expect(selfJoin.error, HouseholdInviteError.alreadyMember);

    // User 2 sends valid request -> pending, duplicate request blocked.
    final req2 = await repo.sendJoinRequest(
      rawCode: ownerHome.inviteCode.toLowerCase(),
      requesterUserId: 'u-2',
      requesterName: 'Alice',
      requesterEmail: 'alice@example.com',
    );
    expect(req2.ok, isTrue);
    expect(req2.request?.status, JoinRequestStatus.pending);

    final dupReq2 = await repo.sendJoinRequest(
      rawCode: ownerHome.inviteCode,
      requesterUserId: 'u-2',
      requesterName: 'Alice',
    );
    expect(dupReq2.ok, isFalse);
    expect(dupReq2.error, HouseholdInviteError.alreadyRequested);

    // Non-owner cannot accept.
    final nonOwnerRespond = await repo.respondToRequest(
      householdId: 'hh-1',
      requestId: req2.request!.id,
      actingUserId: 'u-2',
      accept: true,
    );
    expect(nonOwnerRespond.ok, isFalse);
    expect(nonOwnerRespond.error, HouseholdInviteError.notOwner);

    // Owner accepts User 2 (2/4).
    final accept2 = await repo.respondToRequest(
      householdId: 'hh-1',
      requestId: req2.request!.id,
      actingUserId: 'u-owner',
      accept: true,
    );
    expect(accept2.ok, isTrue);
    expect(accept2.request?.status, JoinRequestStatus.accepted);

    // User 3 requests and owner declines -> remains at 2/4 members.
    final req3Decline = await repo.sendJoinRequest(
      rawCode: ownerHome.inviteCode,
      requesterUserId: 'u-3',
      requesterName: 'Bob',
    );
    expect(req3Decline.ok, isTrue);
    final decline3 = await repo.respondToRequest(
      householdId: 'hh-1',
      requestId: req3Decline.request!.id,
      actingUserId: 'u-owner',
      accept: false,
    );
    expect(decline3.ok, isTrue);
    expect(decline3.request?.status, JoinRequestStatus.declined);

    records = await repo.loadAll();
    expect(records['hh-1']?.members.length, 2);

    // Add User 3 (re-requests after decline) and User 4 -> reaches 4/4 cap.
    final req3 = await repo.sendJoinRequest(
      rawCode: ownerHome.inviteCode,
      requesterUserId: 'u-3',
      requesterName: 'Bob',
    );
    expect(req3.ok, isTrue);
    await repo.respondToRequest(
      householdId: 'hh-1',
      requestId: req3.request!.id,
      actingUserId: 'u-owner',
      accept: true,
    );

    final req4 = await repo.sendJoinRequest(
      rawCode: ownerHome.inviteCode,
      requesterUserId: 'u-4',
      requesterName: 'Cara',
    );
    expect(req4.ok, isTrue);
    final req5BeforeAccept = await repo.sendJoinRequest(
      rawCode: ownerHome.inviteCode,
      requesterUserId: 'u-5',
      requesterName: 'Dan',
    );
    expect(req5BeforeAccept.ok, isTrue);

    final accept4 = await repo.respondToRequest(
      householdId: 'hh-1',
      requestId: req4.request!.id,
      actingUserId: 'u-owner',
      accept: true,
    );
    expect(accept4.ok, isTrue);

    // Now home has 4 members: accepting 5th fails with homeFull,
    // and new sendJoinRequest also fails with homeFull.
    final accept5 = await repo.respondToRequest(
      householdId: 'hh-1',
      requestId: req5BeforeAccept.request!.id,
      actingUserId: 'u-owner',
      accept: true,
    );
    expect(accept5.ok, isFalse);
    expect(accept5.error, HouseholdInviteError.homeFull);

    final req6 = await repo.sendJoinRequest(
      rawCode: ownerHome.inviteCode,
      requesterUserId: 'u-6',
      requesterName: 'Eve',
    );
    expect(req6.ok, isFalse);
    expect(req6.error, HouseholdInviteError.homeFull);

    // Removing a member frees a slot and lets the 5th request be accepted.
    final removed = await repo.removeMember(
      householdId: 'hh-1',
      memberUserId: 'u-4',
      actingUserId: 'u-owner',
    );
    expect(removed.ok, isTrue);

    final accept5AfterRemove = await repo.respondToRequest(
      householdId: 'hh-1',
      requestId: req5BeforeAccept.request!.id,
      actingUserId: 'u-owner',
      accept: true,
    );
    expect(accept5AfterRemove.ok, isTrue);
    records = await repo.loadAll();
    expect(records['hh-1']?.members.length, 4);
  });

  testWidgets(
    'HouseholdScreen supports editing home name, displaying 6-letter code & 1/4 members, sending 6-letter request, and owner accept/decline',
    (tester) async {
      const ownerUser = AuthUser(
        id: 'owner-1',
        email: 'owner@example.com',
        displayName: 'Ken',
        provider: 'email',
      );

      late String home1Id;
      late String home2Code;

      await tester.runAsync(() async {
        db.currentUserId = ownerUser.id;
        home1Id = await db.ensureLocalHousehold(ownerUserId: ownerUser.id);
        final repo = HouseholdInviteRepository(random: Random(1));
        await repo.ensureHouseholdShare(
          householdId: home1Id,
          householdName: 'My household',
          ownerUserId: ownerUser.id,
          ownerName: 'Ken',
          ownerEmail: ownerUser.email,
        );
        final otherHome = await repo.ensureHouseholdShare(
          householdId: 'hh-other',
          householdName: 'Luna Villa',
          ownerUserId: 'owner-2',
          ownerName: 'Mina',
          ownerEmail: 'mina@example.com',
        );
        home2Code = otherHome.inviteCode;

        // Incoming request to owner's home.
        final rec1 = (await repo.loadAll())[home1Id]!;
        await repo.sendJoinRequest(
          rawCode: rec1.inviteCode,
          requesterUserId: 'guest-1',
          requesterName: 'May',
          requesterEmail: 'may@example.com',
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(ownerUser)),
            isSubscribedProvider.overrideWith((_) => true),
          ],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Displays 1/4 members and pending request from May.
      await tester.scrollUntilVisible(
        find.text('Members (1/4)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Members (1/4)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Decline'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('May'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);

      // Edit home name to 'Cozy Paws'.
      await tester.scrollUntilVisible(
        find.text('Edit'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Edit'));
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Cozy Paws');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Home name'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Home name'));
      await tester.pumpAndSettle();
      expect(find.text('Cozy Paws'), findsWidgets);

      // Accept pending request from May -> becomes Members (2/4).
      await tester.scrollUntilVisible(
        find.text('Accept'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Accept'));
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();

      expect(find.text('Members (2/4)'), findsOneWidget);
      expect(find.text('No pending requests right now'), findsOneWidget);

      // Send a 6-letter invitation to join home 2 ('Luna Villa') via Join a home modal.
      await tester.scrollUntilVisible(
        find.text('Join a home'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Join a home'));
      await tester.tap(find.text('Join a home'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, home2Code);
      await tester.ensureVisible(find.text('Send request'));
      await tester.tap(find.text('Send request'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Luna Villa'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Luna Villa'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);

      // Switch to Thai dynamically.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HouseholdScreen)),
      );
      container.read(languageProvider.notifier).setLanguage(AppLanguage.th);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('สมาชิก (2/4)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('สมาชิก (2/4)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(AppStrings.of(AppLanguage.th).pendingRequests),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text(AppStrings.of(AppLanguage.th).pendingRequests),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      final updatedHome = await tester.runAsync(
        () => db.watchHousehold(home1Id).first,
      );
      expect(updatedHome?.name, 'Cozy Paws');
    },
  );

  test('repository emits join request notification for owner and acceptance notification back to requester', () async {
    final repo = HouseholdInviteRepository(random: Random(9));
    final home = await repo.ensureHouseholdShare(
      householdId: 'hh-1',
      householdName: 'Sunny Paws',
      ownerUserId: 'u-owner',
      ownerName: 'Ken',
      ownerEmail: 'ken@example.com',
    );

    final reqResult = await repo.sendJoinRequest(
      rawCode: home.inviteCode,
      requesterUserId: 'u-guest',
      requesterName: 'May',
      requesterEmail: 'may@example.com',
    );
    expect(reqResult.ok, isTrue);

    var ownerNotifs = await repo.notificationsForUser('u-owner');
    expect(ownerNotifs.length, 1);
    expect(
      ownerNotifs.single.type,
      HouseholdNotificationType.joinRequestReceived,
    );
    expect(ownerNotifs.single.actorName, 'May');
    expect(ownerNotifs.single.householdName, 'Sunny Paws');
    expect(ownerNotifs.single.isRead, isFalse);
    expect(await repo.notificationsForUser('u-guest'), isEmpty);

    final acceptResult = await repo.respondToRequest(
      householdId: 'hh-1',
      requestId: reqResult.request!.id,
      actingUserId: 'u-owner',
      accept: true,
    );
    expect(acceptResult.ok, isTrue);

    // Owner request notification marked read; guest receives unread accepted notification.
    ownerNotifs = await repo.notificationsForUser('u-owner');
    expect(ownerNotifs.single.isRead, isTrue);

    var guestNotifs = await repo.notificationsForUser('u-guest');
    expect(guestNotifs.length, 1);
    expect(
      guestNotifs.single.type,
      HouseholdNotificationType.joinRequestAccepted,
    );
    expect(guestNotifs.single.householdName, 'Sunny Paws');
    expect(guestNotifs.single.isRead, isFalse);

    await repo.markAllNotificationsRead('u-guest');
    guestNotifs = await repo.notificationsForUser('u-guest');
    expect(guestNotifs.single.isRead, isTrue);
  });

  testWidgets(
    'AppShell displays home notification bell badge, fires instant notification, and notifies requester on accept',
    (tester) async {
      const ownerUser = AuthUser(
        id: 'owner-1',
        email: 'owner@example.com',
        displayName: 'Ken',
        provider: 'email',
      );
      final fakeNotifs = _RecordingNotificationService();
      final repo = HouseholdInviteRepository(random: Random(12));

      await tester.runAsync(() async {
        db.currentUserId = ownerUser.id;
        final homeId = await db.ensureLocalHousehold(ownerUserId: ownerUser.id);
        await db.renameHousehold(homeId, 'Sunny Paws');
        final share = await repo.ensureHouseholdShare(
          householdId: homeId,
          householdName: 'Sunny Paws',
          ownerUserId: ownerUser.id,
          ownerName: 'Ken',
          ownerEmail: ownerUser.email,
        );
        await repo.sendJoinRequest(
          rawCode: share.inviteCode,
          requesterUserId: 'guest-1',
          requesterName: 'May',
          requesterEmail: 'may@example.com',
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(ownerUser)),
            notificationServiceProvider.overrideWithValue(fakeNotifs),
          ],
          child: const MaterialApp(home: AppShell()),
        ),
      );
      await tester.pumpAndSettle();

      // Bell icon & unread badge '1' are visible, and OS instant notification fired.
      expect(find.byIcon(Icons.notifications_active_rounded), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(fakeNotifs.instantShown.length, 1);
      expect(fakeNotifs.instantShown.single.title, 'New home join request');
      expect(
        fakeNotifs.instantShown.single.body,
        'May requested to join Sunny Paws',
      );

      // Open Home notifications inbox sheet and tap Accept.
      await tester.tap(find.byIcon(Icons.notifications_active_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Home notifications'), findsOneWidget);
      expect(find.text('May requested to join Sunny Paws'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);

      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();

      // Unread badge cleared after accepting.
      expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
      expect(find.text('1'), findsNothing);

      // Verify dynamic Thai translation inside the inbox sheet.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      container.read(languageProvider.notifier).setLanguage(AppLanguage.th);
      await tester.pumpAndSettle();
      expect(
        find.text(AppStrings.of(AppLanguage.th).homeNotificationsTitle),
        findsOneWidget,
      );
      expect(
        find.text(
          AppStrings.of(AppLanguage.th)
              .notifJoinRequestBody('May', 'Sunny Paws'),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      final guestNotifs = await tester.runAsync(
        () => repo.notificationsForUser('guest-1'),
      );
      expect(guestNotifs?.length, 1);
      expect(
        guestNotifs?.single.type,
        HouseholdNotificationType.joinRequestAccepted,
      );
      expect(guestNotifs?.single.householdName, 'Sunny Paws');
      expect(guestNotifs?.single.isRead, isFalse);
    },
  );

  test('repository enforces 2-home limit per user and supports leave & delete home', () async {
    final repo = HouseholdInviteRepository(random: Random(21));

    // User A owns Home 1.
    await repo.ensureHouseholdShare(
      householdId: 'hh-a',
      householdName: 'Home Alpha',
      ownerUserId: 'user-a',
      ownerName: 'Alpha',
    );
    // Home 2 and Home 3 are owned by others.
    final homeB = await repo.ensureHouseholdShare(
      householdId: 'hh-b',
      householdName: 'Home Beta',
      ownerUserId: 'user-b',
      ownerName: 'Beta',
    );
    final homeC = await repo.ensureHouseholdShare(
      householdId: 'hh-c',
      householdName: 'Home Gamma',
      ownerUserId: 'user-c',
      ownerName: 'Gamma',
    );

    // User A joins Home 2 -> now in 2/2 homes.
    final joinB = await repo.sendJoinRequest(
      rawCode: homeB.inviteCode,
      requesterUserId: 'user-a',
      requesterName: 'Alpha',
    );
    expect(joinB.ok, isTrue);
    final acceptB = await repo.respondToRequest(
      householdId: 'hh-b',
      requestId: joinB.request!.id,
      actingUserId: 'user-b',
      accept: true,
    );
    expect(acceptB.ok, isTrue);
    expect((await repo.homesForUser('user-a')).length, 2);

    // Requesting to join Home 3 while in 2 homes fails with userHomeLimitReached.
    final joinC = await repo.sendJoinRequest(
      rawCode: homeC.inviteCode,
      requesterUserId: 'user-a',
      requesterName: 'Alpha',
    );
    expect(joinC.ok, isFalse);
    expect(joinC.error, HouseholdInviteError.userHomeLimitReached);

    // Non-owner cannot delete Home B, owner cannot leave Home A.
    final nonOwnerDel = await repo.deleteHousehold(
      householdId: 'hh-b',
      actingUserId: 'user-a',
    );
    expect(nonOwnerDel.ok, isFalse);
    expect(nonOwnerDel.error, HouseholdInviteError.notOwner);

    final ownerLeave = await repo.leaveHousehold(
      householdId: 'hh-a',
      userId: 'user-a',
    );
    expect(ownerLeave.ok, isFalse);
    expect(ownerLeave.error, HouseholdInviteError.notOwner);

    // User A leaves Home B -> drops to 1/2 homes and can now request Home C.
    final leaveB = await repo.leaveHousehold(
      householdId: 'hh-b',
      userId: 'user-a',
    );
    expect(leaveB.ok, isTrue);
    expect((await repo.homesForUser('user-a')).length, 1);

    final joinCAfterLeave = await repo.sendJoinRequest(
      rawCode: homeC.inviteCode,
      requesterUserId: 'user-a',
      requesterName: 'Alpha',
    );
    expect(joinCAfterLeave.ok, isTrue);

    // Owner C deletes Home C.
    final delC = await repo.deleteHousehold(
      householdId: 'hh-c',
      actingUserId: 'user-c',
    );
    expect(delC.ok, isTrue);
    final allAfterDelete = await repo.loadAll();
    expect(allAfterDelete.containsKey('hh-c'), isFalse);
  });

  testWidgets(
    'HouseholdScreen puts Copy/Regen icon-only inline in code box and shows Delete/Leave by role',
    (tester) async {
      const ownerUser = AuthUser(
        id: 'owner-1',
        email: 'owner@example.com',
        displayName: 'Ken',
        provider: 'email',
      );
      const memberUser = AuthUser(
        id: 'member-2',
        email: 'member@example.com',
        displayName: 'May',
        provider: 'email',
      );

      final repo = HouseholdInviteRepository(random: Random(31));
      late String sharedHomeId;

      await tester.runAsync(() async {
        db.currentUserId = ownerUser.id;
        sharedHomeId = await db.ensureLocalHousehold(ownerUserId: ownerUser.id);
        await db.renameHousehold(sharedHomeId, 'Owner Villa');
        final share = await repo.ensureHouseholdShare(
          householdId: sharedHomeId,
          householdName: 'Owner Villa',
          ownerUserId: ownerUser.id,
          ownerName: 'Ken',
          ownerEmail: ownerUser.email,
        );
        final req = await repo.sendJoinRequest(
          rawCode: share.inviteCode,
          requesterUserId: memberUser.id,
          requesterName: 'May',
        );
        await repo.respondToRequest(
          householdId: sharedHomeId,
          requestId: req.request!.id,
          actingUserId: ownerUser.id,
          accept: true,
        );
      });

      // 1. Owner view: inline Copy + Refresh icons (no text buttons) & Delete home.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(ownerUser)),
            isSubscribedProvider.overrideWith((_) => true),
          ],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
      expect(find.text('Copy code'), findsNothing);
      expect(find.text('New code'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Delete home'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Delete home'), findsOneWidget);
      expect(find.text('Leave home'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      // 2. Non-owner member view: inline Copy icon only (no Refresh), shows Leave home.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(memberUser)),
            selectedHouseholdIdProvider.overrideWith(
              (ref) => SelectedHouseholdNotifier(
                memberUser.id,
                initialId: sharedHomeId,
              ),
            ),
          ],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Leave home'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Leave home'), findsOneWidget);
      expect(find.text('Delete home'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AppShell lets a 2-home user select which home data to view on main page',
    (tester) async {
      const user = AuthUser(
        id: 'user-1',
        email: 'u1@example.com',
        displayName: 'Ken',
        provider: 'email',
      );
      final fakeNotifs = _RecordingNotificationService();
      final repo = HouseholdInviteRepository(random: Random(44));
      late String home1Id;
      late String home2Id;

      await tester.runAsync(() async {
        db.currentUserId = user.id;
        home1Id = await db.ensureLocalHousehold(ownerUserId: user.id);
        await db.renameHousehold(home1Id, 'Ken Home');
        await db.addPet(householdId: home1Id, name: 'Mochi', species: 'dog');

        await repo.ensureHouseholdShare(
          householdId: home1Id,
          householdName: 'Ken Home',
          ownerUserId: user.id,
          ownerName: 'Ken',
          ownerEmail: user.email,
        );

        // Second home owned by 'owner-2', joined by 'user-1', with pet 'Luna'.
        home2Id = 'home-2-uuid';
        await db.ensureHouseholdRow(
          id: home2Id,
          name: 'Partner Villa',
          createdBy: 'owner-2',
        );
        await db.addPet(householdId: home2Id, name: 'Luna', species: 'cat');
        final share2 = await repo.ensureHouseholdShare(
          householdId: home2Id,
          householdName: 'Partner Villa',
          ownerUserId: 'owner-2',
          ownerName: 'May',
        );
        final req = await repo.sendJoinRequest(
          rawCode: share2.inviteCode,
          requesterUserId: user.id,
          requesterName: 'Ken',
        );
        await repo.respondToRequest(
          householdId: home2Id,
          requestId: req.request!.id,
          actingUserId: 'owner-2',
          accept: true,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(user)),
            notificationServiceProvider.overrideWithValue(fakeNotifs),
          ],
          child: const MaterialApp(home: AppShell()),
        ),
      );
      await tester.pumpAndSettle();

      // Initially viewing Home 1 ('Ken Home ▾' + pet 'Mochi').
      expect(find.text('Ken Home ▾'), findsOneWidget);
      expect(find.text('Mochi'), findsWidgets);
      expect(find.text('Luna'), findsNothing);

      // Tap home chip on main page to see both homes and switch to 'Partner Villa'.
      await tester.tap(find.text('Ken Home ▾'));
      await tester.pumpAndSettle();

      expect(find.text('Ken Home'), findsOneWidget);
      expect(find.text('Partner Villa'), findsOneWidget);

      await tester.tap(find.text('Partner Villa'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Partner Villa ▾'), findsOneWidget);
      expect(find.text('Luna'), findsWidgets);
      expect(find.text('Mochi'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'HouseholdScreen confirms member removal and requires matching email to delete home',
    (tester) async {
      const ownerUser = AuthUser(
        id: 'owner-1',
        email: 'owner@example.com',
        displayName: 'Ken',
        provider: 'email',
      );
      final repo = HouseholdInviteRepository(random: Random(51));
      late String homeId;

      await tester.runAsync(() async {
        db.currentUserId = ownerUser.id;
        homeId = await db.ensureLocalHousehold(ownerUserId: ownerUser.id);
        await db.renameHousehold(homeId, 'Email Guard Home');
        final share = await repo.ensureHouseholdShare(
          householdId: homeId,
          householdName: 'Email Guard Home',
          ownerUserId: ownerUser.id,
          ownerName: 'Ken',
          ownerEmail: ownerUser.email,
        );
        final req = await repo.sendJoinRequest(
          rawCode: share.inviteCode,
          requesterUserId: 'member-2',
          requesterName: 'May',
        );
        await repo.respondToRequest(
          householdId: homeId,
          requestId: req.request!.id,
          actingUserId: ownerUser.id,
          accept: true,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(ownerUser)),
            isSubscribedProvider.overrideWith((_) => true),
          ],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Tapping remove member opens confirmation dialog first.
      await tester.scrollUntilVisible(
        find.byIcon(Icons.person_remove_outlined),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byIcon(Icons.person_remove_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.person_remove_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Remove member?'), findsOneWidget);
      expect(find.text('Remove May from this home?'), findsOneWidget);

      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Members (1/4)'), findsOneWidget);

      // Tapping Delete home requires entering the owner's email to enable confirm.
      await tester.scrollUntilVisible(
        find.text('Delete home'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Delete home'));
      await tester.pumpAndSettle();

      expect(find.text('Delete this home?'), findsOneWidget);
      expect(find.text('Type your email to confirm deletion'), findsOneWidget);

      final confirmFinder = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Delete home'),
      );
      expect(tester.widget<FilledButton>(confirmFinder).onPressed, isNull);

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'wrong@example.com',
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(confirmFinder).onPressed, isNull);

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'owner@example.com',
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(confirmFinder).onPressed, isNotNull);

      await tester.tap(confirmFinder);
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      final remaining = await tester.runAsync(() => repo.loadAll());
      expect(remaining?.containsKey(homeId), isFalse);
    },
  );

  testWidgets(
    'SettingsScreen provides Allow/Do not allow notifications (without test noti) and Subscription features modal',
    (tester) async {
      const user = AuthUser(
        id: 'u-settings',
        email: 'u@example.com',
        displayName: 'Ken',
        provider: 'email',
      );
      final fakeNotifs = _RecordingNotificationService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(user)),
            notificationServiceProvider.overrideWithValue(fakeNotifs),
          ],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Notifications modal: Allow / Do not allow, no Send test notification.
      await tester.scrollUntilVisible(
        find.text('Notifications'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();

      expect(find.text('Allow'), findsWidgets);
      expect(find.text('Do not allow'), findsOneWidget);
      expect(find.text('Send a test notification'), findsNothing);

      await tester.tap(find.text('Do not allow'));
      await tester.pumpAndSettle();

      expect(fakeNotifs.cancelAllCalls, 1);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      expect(container.read(notificationsEnabledProvider), isFalse);

      // Subscription modal lists account-level Premium features.
      await tester.scrollUntilVisible(
        find.text('Subscription'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Subscription'));
      await tester.pumpAndSettle();

      expect(find.text('Up to 3 photos per activity'), findsOneWidget);
      expect(find.text('Be in 4 homes'), findsOneWidget);
      if (kBillingPurchaseEnabled) {
        expect(find.text('Coming soon'), findsNothing);
        expect(find.text('Upgrade to Premium'), findsOneWidget);
        expect(find.text('Restore purchases'), findsOneWidget);
        Navigator.of(tester.element(find.text('Upgrade to Premium'))).pop();
      } else {
        expect(find.text('Coming soon'), findsWidgets);
        Navigator.of(
          tester.element(find.text('Up to 3 photos per activity')),
        ).pop();
      }
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'HouseholdScreen shows invite input for 1-home free user and Premium banner when free user has 2+ homes',
    (tester) async {
      const ownerUser = AuthUser(
        id: 'owner-free',
        email: 'free@example.com',
        displayName: 'Ken',
        provider: 'email',
      );
      final repo = HouseholdInviteRepository(random: Random(77));

      await tester.runAsync(() async {
        db.currentUserId = ownerUser.id;
        final homeId = await db.ensureLocalHousehold(ownerUserId: ownerUser.id);
        await repo.ensureHouseholdShare(
          householdId: homeId,
          householdName: 'Ken Home',
          ownerUserId: ownerUser.id,
          ownerName: 'Ken',
          ownerEmail: ownerUser.email,
        );
      });

      // 1 home & not subscribed: Premium banner is visible, and Join a home opens
      // the invite-code modal instead of showing the form inline.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(ownerUser)),
          ],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Premium membership'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Pending join requests'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pending join requests'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Join a home'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Join a home'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join a home'));
      await tester.pumpAndSettle();
      expect(find.text('Join a home'), findsWidgets);
      expect(find.text('Send request'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      Navigator.of(tester.element(find.text('Send request'))).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      // Join a second home so the free user reaches the 2-home limit.
      await tester.runAsync(() async {
        final secondHome = await repo.ensureHouseholdShare(
          householdId: 'other-home-pro-gate',
          householdName: 'Second Home',
          ownerUserId: 'other-owner',
          ownerName: 'Bob',
          ownerEmail: 'bob@example.com',
        );
        final req = await repo.sendJoinRequest(
          rawCode: secondHome.inviteCode,
          requesterUserId: ownerUser.id,
          requesterName: 'Ken',
        );
        await repo.respondToRequest(
          householdId: secondHome.householdId,
          requestId: req.request!.id,
          actingUserId: 'other-owner',
          accept: true,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authProvider.overrideWith((_) => _FixedAuthNotifier(ownerUser)),
          ],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pending join requests'), findsNothing);

      // Premium remains available as an account-level upgrade; home membership
      // limits do not change with Premium, so Join a home opens the join form.
      await tester.scrollUntilVisible(
        find.text('Premium membership'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Join a home'), findsOneWidget);
      expect(find.text('Premium membership'), findsOneWidget);
      await tester.tap(find.text('Join a home'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Enter the 6-letter invite code to request access to a home.',
        ),
        findsOneWidget,
      );
      expect(find.text('Send request'), findsOneWidget);
      Navigator.of(tester.element(find.text('Send request'))).pop();
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  test('syncUserHouseholdsFromRemote pulls invited households and enforces the 2-home account limit', () async {
    final repo = HouseholdInviteRepository(
      random: Random(88),
      remoteMemberHomesFetcher: (userId) async {
        if (userId != 'user-1') return const [];
        return [
          HouseholdShareRecord(
            householdId: 'hh-invited-1',
            householdName: 'Buddy Villa',
            ownerUserId: 'owner-other',
            inviteCode: 'ABCDEF',
            members: [
              HouseholdMember(
                userId: 'owner-other',
                displayName: 'Owner',
                role: 'owner',
                joinedAt: DateTime(2026, 1, 1),
              ),
              HouseholdMember(
                userId: 'user-1',
                displayName: 'Member',
                role: 'member',
                joinedAt: DateTime(2026, 1, 2),
              ),
            ],
            requests: const [],
          ),
        ];
      },
    );

    // User-1 owns 1 home locally and has been accepted into 1 remote invited home.
    await repo.ensureHouseholdShare(
      householdId: 'hh-own-1',
      householdName: 'Ken Home',
      ownerUserId: 'user-1',
      ownerName: 'Ken',
      ownerEmail: 'ken@example.com',
    );

    final synced = await repo.syncUserHouseholdsFromRemote(
      'user-1',
      currentUserName: 'Ken',
      currentUserEmail: 'ken@example.com',
    );
    expect(synced.length, 2);
    final invited = synced.firstWhere((h) => h.householdId == 'hh-invited-1');
    expect(invited.householdName, 'Buddy Villa');
    expect(
      invited.members.firstWhere((m) => m.userId == 'user-1').displayName,
      'Ken',
    );

    // Free user with 1 owned + 1 joined (= 2 homes) cannot join a 3rd home.
    final thirdHome = await repo.ensureHouseholdShare(
      householdId: 'hh-third',
      householdName: 'Third Home',
      ownerUserId: 'owner-3',
      ownerName: 'Bob',
    );
    final freeBlocked = await repo.sendJoinRequest(
      rawCode: thirdHome.inviteCode,
      requesterUserId: 'user-1',
      requesterName: 'Ken',
    );
    expect(freeBlocked.ok, isFalse);
    expect(freeBlocked.error, HouseholdInviteError.userHomeLimitReached);

    // Pro user can still send a join request beyond 2 homes.
    final proAllowed = await repo.sendJoinRequest(
      rawCode: thirdHome.inviteCode,
      requesterUserId: 'user-1',
      requesterName: 'Ken',
      ignoreUserHomeLimit: true,
    );
    expect(proAllowed.ok, isTrue);
  });
}

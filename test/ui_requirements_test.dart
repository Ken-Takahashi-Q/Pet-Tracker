import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/app/app.dart';
import 'package:pet_tracker/app/app_shell.dart';
import 'package:pet_tracker/core/auth/auth_provider.dart';
import 'package:pet_tracker/core/billing/revenuecat_service.dart';
import 'package:pet_tracker/core/notifications/notification_service.dart';
import 'package:pet_tracker/core/theme/app_theme.dart';
import 'package:pet_tracker/core/theme/event_type_style.dart';
import 'package:pet_tracker/core/theme/theme_provider.dart';
import 'package:pet_tracker/core/widgets/app_skeleton.dart';
import 'package:pet_tracker/core/widgets/breed_picker_field.dart';
import 'package:pet_tracker/core/widgets/glass_surface.dart';
import 'package:pet_tracker/core/widgets/google_logo.dart';
import 'package:pet_tracker/core/widgets/liquid_glass_nav_bar.dart';
import 'package:pet_tracker/core/widgets/pet_avatar_art.dart';
import 'package:pet_tracker/core/widgets/pet_filter_bar.dart';
import 'package:pet_tracker/core/widgets/pet_photo_image.dart';
import 'package:pet_tracker/core/widgets/photo_crop_ref.dart';
import 'package:pet_tracker/core/widgets/subscription_modal.dart';
import 'package:pet_tracker/core/widgets/weight_insights_card.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/database_providers.dart';
import 'package:pet_tracker/data/local/tables.dart';
import 'package:pet_tracker/features/auth/auth_screen.dart';
import 'package:pet_tracker/features/costs/costs_screen.dart';
import 'package:pet_tracker/features/events/add_event_form_sheet.dart';
import 'package:pet_tracker/features/events/add_event_sheet.dart';
import 'package:pet_tracker/features/household/household_screen.dart';
import 'package:pet_tracker/features/pets/create_pet_screen.dart';
import 'package:pet_tracker/features/pets/pet_profile_screen.dart';
import 'package:pet_tracker/features/pets/pets_screen.dart';
import 'package:pet_tracker/features/reminders/reminders_screen.dart';
import 'package:pet_tracker/features/settings/settings_screen.dart';
import 'package:pet_tracker/features/timeline/timeline_screen.dart';
import 'package:pet_tracker/features/today/log_weight_sheet.dart';
import 'package:pet_tracker/features/today/today_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGoogleAuthAdapter implements GoogleAuthAdapter {
  _FakeGoogleAuthAdapter({this.signInResult});

  AuthUser? signInResult;

  @override
  Future<AuthUser?> signIn() async => signInResult;

  @override
  Future<AuthUser?> signInSilently() async => null;

  @override
  Future<void> signOut() async {}
}

class _FakeEmailAuthAdapter implements EmailAuthAdapter {
  _FakeEmailAuthAdapter({this.verified = false});

  bool verified;
  String? _pendingEmail;

  @override
  Future<EmailAuthResult> registerWithEmail({
    required String email,
    required String password,
  }) async {
    _pendingEmail = email.trim().toLowerCase();
    if (verified) {
      return EmailAuthResult.verified(
        AuthUser(
          id: 'fb:$_pendingEmail',
          email: _pendingEmail!,
          displayName: 'Ken',
          provider: 'email',
        ),
      );
    }
    return EmailAuthResult.verificationRequired(_pendingEmail);
  }

  @override
  Future<EmailAuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _pendingEmail = email.trim().toLowerCase();
    if (!verified) {
      return EmailAuthResult.verificationRequired(_pendingEmail);
    }
    return EmailAuthResult.verified(
      AuthUser(
        id: 'fb:$_pendingEmail',
        email: _pendingEmail!,
        displayName: 'Ken',
        provider: 'email',
      ),
    );
  }

  @override
  Future<AuthUser?> checkEmailVerified() async {
    if (!verified || _pendingEmail == null) return null;
    return AuthUser(
      id: 'fb:$_pendingEmail',
      email: _pendingEmail!,
      displayName: 'Ken',
      provider: 'email',
    );
  }

  @override
  Future<void> resendVerificationEmail() async {}

  @override
  Future<void> signOut() async {
    _pendingEmail = null;
  }
}

class _NoopNotificationService extends NotificationService {
  @override
  Future<void> initialize() async {}

  @override
  Future<bool> areOsNotificationsEnabled() async => true;

  @override
  Future<int> rescheduleUpcoming({
    required List<Reminder> reminders,
    required List<Pet> pets,
  }) async => 0;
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

  testWidgets(
    'forces login before accessing app and redirects back on sign out',
    (tester) async {
      const mockUser = AuthUser(
        id: 'u1',
        email: 'ken@example.com',
        displayName: 'Ken',
      );
      final adapter = _FakeGoogleAuthAdapter(signInResult: mockUser);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            googleAuthAdapterProvider.overrideWithValue(adapter),
            emailAuthAdapterProvider.overrideWithValue(_FakeEmailAuthAdapter()),
            notificationServiceProvider.overrideWithValue(
              _NoopNotificationService(),
            ),
          ],
          child: const PetTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_left), findsNothing);

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(find.text('Continue with Google'), findsNothing);
      expect(find.text('My Home ▾'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.text('My Home ▾')),
      );
      await tester.runAsync(
        () => container.read(authProvider.notifier).signOut(),
      );
      await tester.pumpAndSettle();

      expect(find.text('Continue with Google'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'CreatePetScreen updates: breed type-to-find, birthday & adoption boxes, no approx age/schedule, inline warning',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: CreatePetScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Not sure? Use an approximate age instead'),
        findsNothing,
      );
      expect(find.text('Add suggested care schedule'), findsNothing);
      expect(find.text('Breed'), findsOneWidget);

      // Type into breed field to filter species breeds.
      final mainScrollable = find
          .descendant(
            of: find.byType(Expanded),
            matching: find.byType(Scrollable),
          )
          .first;
      final breedField = find.descendant(
        of: find.byType(BreedPickerField),
        matching: find.byType(TextField),
      );
      expect(breedField, findsOneWidget);
      await tester.scrollUntilVisible(
        breedField,
        150,
        scrollable: mainScrollable,
      );
      await tester.tap(breedField);
      await tester.pumpAndSettle();
      // Default dropdown opens without popping up keyboard and is sorted A-Z.
      expect(tester.widget<TextField>(breedField).readOnly, isTrue);
      expect(find.text('Akita'), findsOneWidget);

      // Tapping search enables keyboard input and filtering.
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(breedField).readOnly, isFalse);

      await tester.enterText(breedField, 'Gold');
      await tester.pumpAndSettle();
      expect(find.text('Golden Retriever'), findsOneWidget);
      expect(find.text('Akita'), findsNothing);

      await tester.ensureVisible(find.text('Golden Retriever'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Golden Retriever'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Birthday'),
        150,
        scrollable: mainScrollable,
      );
      expect(find.text('Birthday'), findsOneWidget);
      expect(find.text('Adoption date'), findsOneWidget);

      // Tapping Save with empty Name shows inline error, not SnackBar.
      await tester.tap(find.text('Save pet'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Please enter your pet’s name'),
        -150,
        scrollable: mainScrollable,
      );
      expect(find.text('Please enter your pet’s name'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'LogWeightSheet warns inline without SnackBar when weight is empty',
    (tester) async {
      final now = DateTime.now();
      final pet = Pet(
        id: 'p1',
        householdId: 'h1',
        name: 'Mochi',
        species: 'dog',
        foodPortion: 'medium',
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showLogWeightSheet(context, pet: pet),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save weight'));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid weight'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'Thai theme uses the exact same font family for headers and body',
    (tester) async {
      final thaiTheme = AppTheme.lightTheme(isThai: true);
      final headingRegular = AppTheme.headingStyle(fontWeight: FontWeight.w400);
      expect(
        headingRegular.fontFamily,
        equals(thaiTheme.textTheme.bodyMedium?.fontFamily),
      );
      expect(AppTheme.headingStyle().fontFamily, startsWith('NotoSansThai_'));
      expect(
        thaiTheme.textTheme.headlineMedium?.fontFamily,
        startsWith('NotoSansThai_'),
      );
      expect(
        thaiTheme.textTheme.bodyMedium?.fontFamily,
        startsWith('NotoSansThai_'),
      );
      await tester.pump();
    },
  );

  testWidgets('LiquidGlassNavBar centers add icon instead of text plus', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: LiquidGlassNavBar(
            selectedIndex: 0,
            onTabSelected: (_) {},
            onAddPressed: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    expect(find.text('+'), findsNothing);
  });

  testWidgets('AddEventSheet uses Material icons instead of letter badges', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showAddEventSheet(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.local_hospital_rounded), findsOneWidget);
    expect(find.byIcon(Icons.vaccines_rounded), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is EventTypeIcon && w.type == EventType.medication,
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
    expect(find.text('H'), findsNothing);
    expect(find.text('V'), findsNothing);
    expect(find.text('R'), findsNothing);
  });

  testWidgets('SettingsScreen removes Export Data tile', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          googleAuthAdapterProvider.overrideWithValue(_FakeGoogleAuthAdapter()),
          notificationServiceProvider.overrideWithValue(
            _NoopNotificationService(),
          ),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Data & export'), findsNothing);
    expect(find.text('Privacy Policy'), findsNothing);
  });

  testWidgets('AppShell swipes left/right between tabs skipping plus button', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          googleAuthAdapterProvider.overrideWithValue(_FakeGoogleAuthAdapter()),
          notificationServiceProvider.overrideWithValue(
            _NoopNotificationService(),
          ),
        ],
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PageView), findsOneWidget);

    // Swipe left from Today (0) -> Timeline (1) -> Costs (2)
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text("Our pets' story"), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets(
    'First-time login has top-right language switch, centered 2-step Google/Email flow, email verification activation, and fixed eye icon',
    (tester) async {
      final emailAdapter = _FakeEmailAuthAdapter(verified: false);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            googleAuthAdapterProvider.overrideWithValue(
              _FakeGoogleAuthAdapter(),
            ),
            emailAuthAdapterProvider.overrideWithValue(emailAdapter),
            notificationServiceProvider.overrideWithValue(
              _NoopNotificationService(),
            ),
          ],
          child: const PetTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Account'), findsNothing);
      expect(find.textContaining('Apple'), findsNothing);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Sign in with Email'), findsOneWidget);
      expect(find.byType(GoogleLogoMark), findsOneWidget);
      expect(find.text('G'), findsNothing);

      // Top-right language switcher toggles EN <-> ไทย.
      expect(find.text('EN'), findsOneWidget);
      expect(find.text('ไทย'), findsOneWidget);
      final langSwitchRect = tester.getRect(find.text('ไทย'));
      final screenCenter = tester.getCenter(find.byType(PetTrackerApp));
      expect(langSwitchRect.center.dx, greaterThan(screenCenter.dx));
      expect(langSwitchRect.center.dy, lessThan(screenCenter.dy));

      await tester.tap(find.text('ไทย'));
      await tester.pumpAndSettle();
      expect(find.text('เข้าสู่ระบบ'), findsOneWidget);

      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);

      // Card should be centered horizontally & vertically inside the viewport.
      final cardRect = tester.getRect(
        find.byKey(const ValueKey('auth_login_card')),
      );
      expect((cardRect.center.dx - screenCenter.dx).abs(), lessThan(2.0));
      expect((cardRect.center.dy - screenCenter.dy).abs(), lessThan(2.0));

      // Open email/password step (defaults to Register mode).
      await tester.tap(find.text('Sign in with Email'));
      await tester.pumpAndSettle();
      expect(find.text('Create account'), findsOneWidget);

      // Password starts obscured with visibility_off icon; tapping toggles to visibility.
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      expect(find.byIcon(Icons.visibility_outlined), findsNothing);
      await tester.tap(find.byIcon(Icons.visibility_off_outlined));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

      // Invalid email format & short password show inline warnings and no SnackBar.
      await tester.enterText(
        find.widgetWithText(TextField, 'Email'),
        'bad-email',
      );
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a valid email'), findsOneWidget);
      expect(
        find.text('Please enter your password (min 6 characters)'),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);

      // Valid registration sends verification email and holds at Verify step.
      await tester.enterText(
        find.widgetWithText(TextField, 'Email'),
        'ken@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Password'),
        'secret123',
      );
      await tester.tap(find.text('Create account'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Verify your email'), findsOneWidget);
      expect(find.text('Waiting for verification...'), findsOneWidget);
      expect(find.text('I’ve verified my email'), findsNothing);
      expect(find.text('My Home ▾'), findsNothing);

      // Simulate user clicking the verification link in email; polling activates & signs in.
      emailAdapter.verified = true;
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.text('My Home ▾'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'Email user can connect Google on Account screen and keep local pet data',
    (tester) async {
      const googleUser = AuthUser(
        id: 'google-sub-999',
        email: 'ken@gmail.com',
        displayName: 'Ken',
      );
      final adapter = _FakeGoogleAuthAdapter(signInResult: googleUser);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            googleAuthAdapterProvider.overrideWithValue(adapter),
            emailAuthAdapterProvider.overrideWithValue(
              _FakeEmailAuthAdapter(verified: true),
            ),
            notificationServiceProvider.overrideWithValue(
              _NoopNotificationService(),
            ),
          ],
          child: const MaterialApp(home: AuthScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AuthScreen)),
      );
      final petId = await tester.runAsync(() async {
        await container
            .read(authProvider.notifier)
            .signInWithEmail(email: 'ken@example.com', password: 'secret123');
        final householdId = await db.ensureLocalHousehold();
        return db.addPet(
          householdId: householdId,
          name: 'Mochi',
          species: 'dog',
        );
      });
      await tester.pumpAndSettle();

      expect(find.text('Signed in with Email'), findsOneWidget);
      expect(find.text('Connect Google account'), findsOneWidget);
      expect(find.byType(GoogleLogoMark), findsNWidgets(2));

      await tester.tap(find.text('Connect Google account'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Signed in with Google'), findsOneWidget);
      expect(find.text('Back up now'), findsOneWidget);

      final migratedPet = await tester.runAsync(
        () => db.watchPet(petId!).first,
      );
      expect(migratedPet, isNotNull);
      expect(migratedPet!.name, 'Mochi');
      expect(migratedPet.createdBy, 'google-sub-999');

      await tester.runAsync(
        () => container.read(authProvider.notifier).unlinkGoogleAccount(),
      );
      await tester.pumpAndSettle();

      expect(find.text('Signed in with Email'), findsOneWidget);
      expect(find.text('Connect Google for sync'), findsOneWidget);

      final restoredPet = await tester.runAsync(
        () => db.watchPet(petId!).first,
      );
      expect(restoredPet, isNotNull);
      expect(restoredPet!.name, 'Mochi');
      expect(restoredPet.createdBy, 'fb:ken@example.com');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  test('applyPetOrder sorts pets by saved order and preserves new pets', () {
    final now = DateTime.now();
    Pet makePet(String id, String name) => Pet(
      id: id,
      householdId: 'h1',
      name: name,
      species: 'dog',
      foodPortion: 'medium',
      createdAt: now,
      updatedAt: now,
    );
    final pets = [
      makePet('p1', 'Alpha'),
      makePet('p2', 'Beta'),
      makePet('p3', 'Gamma'),
    ];
    final reordered = applyPetOrder(pets, ['p3', 'p1']);
    expect(reordered.map((p) => p.id).toList(), ['p3', 'p1', 'p2']);
  });

  testWidgets('PetsScreen reorder persists and updates TodayScreen order', (
    tester,
  ) async {
    final ids = await tester.runAsync(() async {
      final hId = await db.ensureLocalHousehold();
      final id1 = await db.addPet(
        householdId: hId,
        name: 'Alpha',
        species: 'dog',
      );
      final id2 = await db.addPet(
        householdId: hId,
        name: 'Beta',
        species: 'cat',
      );
      return (id1, id2);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(body: PetsScreen(onAddPet: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.drag_handle_rounded), findsNWidgets(2));
    // Initially alphabetical: Alpha above Beta.
    expect(
      tester.getTopLeft(find.text('Alpha')).dy,
      lessThan(tester.getTopLeft(find.text('Beta')).dy),
    );

    // Reorder Beta before Alpha via petOrderProvider (same call PetsScreen.onReorder makes).
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PetsScreen)),
    );
    await tester.runAsync(
      () =>
          container.read(petOrderProvider.notifier).setOrder([ids!.$2, ids.$1]),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('Beta')).dy,
      lessThan(tester.getTopLeft(find.text('Alpha')).dy),
    );

    // Main page (TodayScreen) uses the exact same custom pet order (Beta first).
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(
            body: TodayScreen(selectedPetId: null, onAddTask: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('Beta').first).dx,
      lessThan(tester.getTopLeft(find.text('Alpha').first).dx),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets(
    'Timeline shows Important by default without search, plus Daily heatmap and Weight graph',
    (tester) async {
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        final now = DateTime.now();
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.vaccine,
          title: 'Rabies Shot',
          occurredAt: now,
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.meal,
          title: 'Morning Kibble',
          occurredAt: now,
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.water,
          title: 'Fresh Water',
          occurredAt: now,
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.treat,
          title: 'Training Biscuits',
          occurredAt: now,
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.weight,
          title: 'Weight check 1',
          value: 5.2,
          occurredAt: now.subtract(const Duration(days: 7)),
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.weight,
          title: 'Weight check 2',
          value: 5.6,
          occurredAt: now,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TimelineScreen(selectedPetId: null, onAddEvent: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // No search field exists.
      expect(find.byType(TextField), findsNothing);
      expect(find.byIcon(Icons.search), findsNothing);

      // Important tab is default: vaccine shown, daily/weight hidden.
      expect(find.text('Rabies Shot'), findsOneWidget);
      expect(find.text('Morning Kibble'), findsNothing);
      expect(find.text('Weight check 2'), findsNothing);

      // Switch to Daily heatmap tab.
      await tester.tap(find.text('Daily'));
      await tester.pumpAndSettle();
      expect(find.text('Meals'), findsOneWidget);
      expect(find.text('Water'), findsOneWidget);
      expect(find.text('Snacks'), findsOneWidget);
      expect(find.text('Morning Kibble'), findsOneWidget);
      expect(find.text('Fresh Water'), findsOneWidget);
      expect(find.text('Training Biscuits'), findsOneWidget);

      // Switch to Weight tab.
      await tester.tap(find.text('Weight'));
      await tester.pumpAndSettle();
      expect(find.text('5.6 kg'), findsWidgets);
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.text('Weight check 2'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'RemindersScreen displays projected repeating occurrences on calendar',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      // Pick a start day earlier in the focused month so +7 days falls inside
      // the exact same visible month grid.
      final startDay = DateTime(now.year, now.month, 2, 9, 0);
      final repeatDay = startDay.add(const Duration(days: 7));

      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        await db.addReminder(
          householdId: hId,
          petId: petId,
          title: 'Weekly Brush',
          eventType: EventType.grooming,
          nextDue: startDay,
          repeatEvery: 1,
          repeatUnit: 'week',
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: RemindersScreen()),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      // Default week start is Sunday before Monday.
      expect(
        tester.getTopLeft(find.text('Sun')).dx,
        lessThan(tester.getTopLeft(find.text('Mon')).dx),
      );

      // Switching weekStartProvider to Monday puts Mon first.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(RemindersScreen)),
      );
      await tester.runAsync(
        () => container
            .read(weekStartProvider.notifier)
            .setWeekStart(CalendarWeekStart.monday),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Mon')).dx,
        lessThan(tester.getTopLeft(find.text('Sun')).dx),
      );

      // Tap the projected repeat date in the month grid.
      await tester.tap(find.text('${repeatDay.day}').first);
      await tester.pumpAndSettle();

      // Appears in selected day list AND All Upcoming list -> at least 2 occurrences of title.
      expect(find.text('Weekly Brush'), findsAtLeastNWidgets(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets('SettingsScreen compact single-line rows fit without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('EN'), findsOneWidget);
    expect(find.text('ไทย'), findsOneWidget);
    expect(find.text('kg'), findsOneWidget);
    expect(find.text('lb'), findsOneWidget);
    expect(find.byIcon(Icons.brightness_auto_rounded), findsOneWidget);
    expect(find.byIcon(Icons.wb_sunny_rounded), findsOneWidget);
    expect(find.byIcon(Icons.nightlight_round), findsOneWidget);
    expect(find.text('Sun'), findsOneWidget);
    expect(find.text('Mon'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AddEventFormSheet exposes 1-photo upload option', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final hId = await db.ensureLocalHousehold();
      await db.addPet(householdId: hId, name: 'Mochi', species: 'dog');
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showAddEventFormSheet(context, type: EventType.vetVisit),
                child: const Text('Open Form'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Form'));
    await tester.pumpAndSettle();

    expect(find.text('Add photo'), findsOneWidget);
    expect(find.text('0/1'), findsOneWidget);
    expect(find.text('1 photo'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('PetsScreen renders Add pet button under the last pet', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final hId = await db.ensureLocalHousehold();
      await db.addPet(householdId: hId, name: 'Alpha', species: 'dog');
      await db.addPet(householdId: hId, name: 'Beta', species: 'cat');
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(body: PetsScreen(onAddPet: () {})),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add pet'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Add pet')).dy,
      greaterThan(tester.getTopLeft(find.text('Beta')).dy),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets(
    'TodayScreen care card swipes left/right and taps date label to jump capped at adoption date',
    (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = DateTime(now.year, now.month, now.day - 1);

      final petId = await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        return db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
          adoptionDate: yesterday,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TodayScreen(selectedPetId: petId, onAddTask: () {}),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Today'), findsOneWidget);

      // Swipe right inside the reversed care card PageView -> Yesterday.
      await tester.drag(find.text('Breakfast'), const Offset(450, 0));
      await tester.pumpAndSettle();
      expect(find.text('Yesterday'), findsOneWidget);

      // Swiping right again is capped at adoptionDate (yesterday), so it stays on Yesterday.
      await tester.drag(find.text('Breakfast'), const Offset(450, 0));
      await tester.pumpAndSettle();
      expect(find.text('Yesterday'), findsOneWidget);

      // Tapping Breakfast logs the meal on yesterday's date.
      await tester.tap(find.text('Breakfast'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final events = await tester.runAsync(
        () => db.watchTimeline(petId!).first,
      );
      expect(events, isNotNull);
      expect(events!.length, 1);
      final loggedDate = DateTime(
        events.first.occurredAt.year,
        events.first.occurredAt.month,
        events.first.occurredAt.day,
      );
      expect(loggedDate, yesterday);

      // Swiping left returns back to Today.
      await tester.drag(find.text('Breakfast'), const Offset(-450, 0));
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);

      // Tapping the date label opens the app date picker and jumps to Yesterday.
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      if (yesterday.month != today.month) {
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('${yesterday.day}'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Yesterday'), findsOneWidget);

      expect(
        DateTime(today.year, today.month, today.day) != loggedDate,
        isTrue,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets('TodayScreen upcoming reminder opens detail sheet and edits', (
    tester,
  ) async {
    final now = DateTime.now();
    late String hId;
    await tester.runAsync(() async {
      hId = await db.ensureLocalHousehold();
      final petId = await db.addPet(
        householdId: hId,
        name: 'Mochi',
        species: 'dog',
      );
      await db.addReminder(
        householdId: hId,
        petId: petId,
        title: 'Heartworm pill',
        eventType: EventType.medication,
        nextDue: DateTime(now.year, now.month, now.day + 1, 9, 0),
        repeatEvery: 1,
        repeatUnit: 'month',
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(
            body: TodayScreen(selectedPetId: null, onAddTask: () {}),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).first, const Offset(0, -250));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Heartworm pill'));
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Save changes'), findsOneWidget);
    await tester.ensureVisible(find.text('Weekly'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly'));
    await tester.ensureVisible(find.byType(TextField).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'With food');
    await tester.tap(find.text('Save changes'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    final reminders = await tester.runAsync(
      () => db.watchUpcomingReminders(hId).first,
    );
    expect(reminders?.length, 1);
    expect(reminders?.single.repeatUnit, 'week');
    expect(reminders?.single.note, 'With food');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets(
    'TodayScreen Coming up + button invokes onAddTask and shows Cost and Photo',
    (tester) async {
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        await db.addPet(householdId: hId, name: 'Mochi', species: 'dog');
      });

      var addTaskCalls = 0;
      late BuildContext hostContext;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                hostContext = context;
                return Scaffold(
                  body: TodayScreen(
                    selectedPetId: null,
                    onAddTask: () {
                      addTaskCalls++;
                      showAddEventFormSheet(
                        hostContext,
                        type: EventType.expense,
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pumpAndSettle();

      expect(find.text('Coming up'), findsOneWidget);

      // Tap the '+' button in Coming up header.
      final comingUpHeaderRow = find
          .ancestor(of: find.text('Coming up'), matching: find.byType(Row))
          .first;
      final plusIcon = find.descendant(
        of: comingUpHeaderRow,
        matching: find.byIcon(Icons.add),
      );
      await tester.ensureVisible(plusIcon);
      await tester.pumpAndSettle();
      await tester.tap(plusIcon);
      await tester.pumpAndSettle();

      expect(addTaskCalls, 1);
      expect(find.text('Amount (THB)'), findsOneWidget);
      expect(find.byIcon(Icons.add_photo_alternate_outlined), findsOneWidget);

      // Close sheet.
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'TodayScreen Coming up displays all upcoming reminders and future events across all pets',
    (tester) async {
      final now = DateTime.now();
      late String mochiId;
      late String lunaId;
      late String futureEventId;

      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        mochiId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        lunaId = await db.addPet(
          householdId: hId,
          name: 'Luna',
          species: 'cat',
        );

        for (var i = 1; i <= 6; i++) {
          await db.addReminder(
            householdId: hId,
            petId: i.isOdd ? mochiId : lunaId,
            title: 'Reminder $i',
            eventType: EventType.medication,
            nextDue: DateTime(now.year, now.month, now.day + i, 9, 0),
          );
        }

        futureEventId = await db.addEvent(
          householdId: hId,
          petId: lunaId,
          type: EventType.vetVisit,
          title: 'Luna Future Vet',
          occurredAt: DateTime(now.year, now.month, now.day + 2, 14, 0),
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TodayScreen(selectedPetId: mochiId, onAddTask: () {}),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final listFinder = find.byType(Scrollable).first;
      for (var i = 1; i <= 6; i++) {
        await tester.scrollUntilVisible(
          find.text('Reminder $i'),
          150,
          scrollable: listFinder,
        );
        expect(find.text('Reminder $i'), findsOneWidget);
      }

      await tester.scrollUntilVisible(
        find.text('Luna Future Vet'),
        150,
        scrollable: listFinder,
      );
      await tester.ensureVisible(find.text('Luna Future Vet'));
      await tester.pumpAndSettle();
      expect(find.text('Luna Future Vet'), findsOneWidget);

      // Tapping a future event opens the Delete / Edit / Close detail sheet.
      await tester.tap(find.text('Luna Future Vet'));
      await tester.pumpAndSettle();
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);

      // Edit opens the form sheet with Save changes.
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Save changes'), findsOneWidget);

      Navigator.of(tester.element(find.text('Save changes'))).pop();
      await tester.pumpAndSettle();

      // The future event row uses the circular checkmark button (no event icon).
      final eventRow = find
          .ancestor(
            of: find.text('Luna Future Vet'),
            matching: find.byType(GlassSurface),
          )
          .first;
      final checkIcon = find.descendant(
        of: eventRow,
        matching: find.byIcon(Icons.check),
      );
      expect(checkIcon, findsOneWidget);
      await tester.tap(checkIcon);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Done'), findsOneWidget);
      final updatedEvents = await tester.runAsync(
        () => db.watchTimeline(lunaId).first,
      );
      final updated = updatedEvents!.singleWhere((e) => e.id == futureEventId);
      expect(updated.occurredAt.isAfter(DateTime.now()), isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'WeightInsightsCard displays range chips, healthy-range band in kg/lb, and 10%/30d alert',
    (tester) async {
      final now = DateTime.now();
      final pet = Pet(
        id: 'pet-1',
        householdId: 'hh-1',
        name: 'Mochi',
        species: 'dog',
        breed: 'Shiba Inu',
        birthDate: null,
        adoptionDate: null,
        sizeClass: 'medium',
        foodPortion: 'medium',
        microchip: null,
        photoRef: null,
        notes: null,
        createdBy: null,
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      );

      final events = [
        Event(
          id: 'w-2',
          householdId: 'hh-1',
          petId: 'pet-1',
          type: EventType.weight,
          subtype: null,
          occurredAt: now,
          title: 'Weight check 2',
          note: null,
          value: 11.5,
          amountMinor: null,
          currency: null,
          mediaRef: null,
          reminderId: null,
          createdBy: null,
          createdAt: now,
          updatedAt: now,
          deletedAt: null,
        ),
        Event(
          id: 'w-1',
          householdId: 'hh-1',
          petId: 'pet-1',
          type: EventType.weight,
          subtype: null,
          occurredAt: now.subtract(const Duration(days: 14)),
          title: 'Weight check 1',
          note: null,
          value: 10.0,
          amountMinor: null,
          currency: null,
          mediaRef: null,
          reminderId: null,
          createdBy: null,
          createdAt: now,
          updatedAt: now,
          deletedAt: null,
        ),
        Event(
          id: 'w-old',
          householdId: 'hh-1',
          petId: 'pet-1',
          type: EventType.weight,
          subtype: null,
          occurredAt: now.subtract(const Duration(days: 400)),
          title: 'Weight check old',
          note: null,
          value: 9.5,
          amountMinor: null,
          currency: null,
          mediaRef: null,
          reminderId: null,
          createdBy: null,
          createdAt: now,
          updatedAt: now,
          deletedAt: null,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: WeightInsightsCard(
                  allEvents: events,
                  pet: pet,
                  weightUnit: 'kg',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3M'), findsOneWidget);
      expect(find.text('1Y'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('11.5 kg'), findsOneWidget);
      expect(find.text('Dots'), findsOneWidget);
      expect(
        find.textContaining('Weight changed 15% in 14 days'),
        findsOneWidget,
      );

      // Tap 3M range chip
      await tester.tap(find.text('3M'));
      await tester.pumpAndSettle();
      expect(find.byType(CustomPaint), findsWidgets);

      // Re-pump with lb units
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: WeightInsightsCard(
                  allEvents: events,
                  pet: pet,
                  weightUnit: 'lb',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('25.4 lb'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets('PetProfileScreen Health tab renders WeightInsightsCard', (
    tester,
  ) async {
    late String petId;
    await tester.runAsync(() async {
      final hId = await db.ensureLocalHousehold();
      petId = await db.addPet(
        householdId: hId,
        name: 'Mochi',
        species: 'cat',
        sizeClass: 'medium',
      );
      final now = DateTime.now();
      await db.addEvent(
        householdId: hId,
        petId: petId,
        type: EventType.weight,
        title: 'Cat weigh-in',
        value: 4.2,
        occurredAt: now,
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(home: PetProfileScreen(petId: petId)),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Health'));
    await tester.pumpAndSettle();

    expect(find.byType(WeightInsightsCard), findsOneWidget);
    expect(find.text('3M'), findsOneWidget);
    expect(find.text('4.2 kg'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets(
    'PetFilterBar, TimelineScreen, and CostsScreen pass pet photoRef to PetAvatarArt',
    (tester) async {
      const customPhoto = '/tmp/mochi_avatar.jpg';
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
          photoRef: customPhoto,
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.vetVisit,
          title: 'Annual Exam',
          amountMinor: 5000,
          currency: 'USD',
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.expense,
          title: 'Kibble Bag',
          amountMinor: 2500,
          currency: 'USD',
        );
      });

      final pets = await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        return db.watchPets(hId).first;
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PetFilterBar(
              pets: pets!,
              selectedPetId: null,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final filterAvatar = tester.widget<PetAvatarArt>(
        find.byType(PetAvatarArt),
      );
      expect(filterAvatar.photoRef, customPhoto);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TimelineScreen(selectedPetId: null, onAddEvent: () {}),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final timelineAvatars = tester
          .widgetList<PetAvatarArt>(find.byType(PetAvatarArt))
          .toList();
      expect(timelineAvatars, isNotEmpty);
      expect(timelineAvatars.every((a) => a.photoRef == customPhoto), isTrue);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: CostsScreen(selectedPetId: null, onAddExpense: () {}),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final costAvatars = tester
          .widgetList<PetAvatarArt>(find.byType(PetAvatarArt))
          .toList();
      expect(costAvatars, isNotEmpty);
      expect(costAvatars.every((a) => a.photoRef == customPhoto), isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AuthScreen shows Backup, Unlink Google, Sign out, and Delete account at bottom',
    (tester) async {
      const googleUser = AuthUser(
        id: 'google-sub-account-ui',
        email: 'ken@gmail.com',
        displayName: 'Ken',
        provider: 'google',
      );
      final adapter = _FakeGoogleAuthAdapter(signInResult: googleUser);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            googleAuthAdapterProvider.overrideWithValue(adapter),
            emailAuthAdapterProvider.overrideWithValue(
              _FakeEmailAuthAdapter(verified: true),
            ),
            notificationServiceProvider.overrideWithValue(
              _NoopNotificationService(),
            ),
          ],
          child: const MaterialApp(home: AuthScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AuthScreen)),
      );
      await tester.runAsync(
        () => container.read(authProvider.notifier).signInWithGoogle(),
      );
      await tester.pumpAndSettle();

      expect(find.text('Back up now'), findsOneWidget);
      expect(find.text('Unlink Google account'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('Delete account'), findsOneWidget);

      final signOutY = tester.getTopLeft(find.text('Sign out')).dy;
      final privacyY = tester.getTopLeft(find.text('Privacy Policy')).dy;
      final deleteY = tester.getTopLeft(find.text('Delete account')).dy;
      expect(privacyY, greaterThan(signOutY));
      expect(deleteY, greaterThan(privacyY));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  test('dailyHeatmapLevel scales log counts relative to average', () {
    expect(dailyHeatmapLevel(0, 6), 0);
    expect(dailyHeatmapLevel(3, 6), 1); // 0.5x avg
    expect(dailyHeatmapLevel(5, 6), 2); // < 1.0x avg
    expect(dailyHeatmapLevel(6, 6), 3); // 1.0x avg
    expect(dailyHeatmapLevel(8, 6), 3); // < 1.5x avg
    expect(dailyHeatmapLevel(9, 6), 4); // >= 1.5x avg
    // High-average multi-pet day still differentiates levels.
    expect(dailyHeatmapLevel(2, 6), 1);
    expect(dailyHeatmapLevel(10, 6), 4);
  });

  testWidgets(
    'TimelineScreen Daily heatmap displays average and scales cell alpha from average',
    (tester) async {
      final now = DateTime.now();
      final day1 = DateTime(now.year, now.month, now.day, 8, 0);
      final day2 = now.day > 1
          ? DateTime(now.year, now.month, now.day - 1, 8, 0)
          : DateTime(now.year, now.month, now.day + 1, 8, 0);

      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        // day1: 2 logs, day2: 10 logs -> average = 6 logs/day.
        for (var i = 0; i < 2; i++) {
          await db.addEvent(
            householdId: hId,
            petId: petId,
            type: EventType.meal,
            title: 'Meal A$i',
            occurredAt: day1.add(Duration(minutes: i)),
          );
        }
        for (var i = 0; i < 10; i++) {
          await db.addEvent(
            householdId: hId,
            petId: petId,
            type: EventType.water,
            title: 'Water B$i',
            occurredAt: day2.add(Duration(minutes: i)),
          );
        }
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TimelineScreen(selectedPetId: null, onAddEvent: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Daily'));
      await tester.pumpAndSettle();

      expect(find.text('Avg 6/day'), findsOneWidget);

      // Verify day1 (2 logs, ratio 0.33 -> level 1, alpha 0.26) is lighter than
      // day2 (10 logs, ratio 1.67 -> level 4, alpha 0.94).
      Color? cellColorForDay(int dayNumber) {
        final cellFinder = find
            .ancestor(
              of: find.text('$dayNumber'),
              matching: find.byType(Container),
            )
            .first;
        final container = tester.widget<Container>(cellFinder);
        return (container.decoration as BoxDecoration?)?.color;
      }

      final day1Color = cellColorForDay(day1.day);
      final day2Color = cellColorForDay(day2.day);
      expect(day1Color?.a, closeTo(0.26, 0.02));
      expect(day2Color?.a, closeTo(0.94, 0.02));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'TodayScreen tapping selected pet name opens pet profile while unselected pill switches pet',
    (tester) async {
      late String mochiId;
      late String lunaId;
      final visitedPaths = <String>[];

      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        mochiId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        lunaId = await db.addPet(
          householdId: hId,
          name: 'Luna',
          species: 'cat',
        );
      });

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: TodayScreen(selectedPetId: mochiId, onAddTask: () {}),
            ),
          ),
          GoRoute(
            path: '/pets/:petId',
            builder: (context, state) {
              final id = state.pathParameters['petId']!;
              visitedPaths.add('/pets/$id');
              return Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => context.pop(),
                    child: Text('Profile $id'),
                  ),
                ),
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      // 1. Tap selected pet's name on top cover-flow card -> opens Mochi's profile.
      final mochiTexts = find.text('Mochi');
      await tester.tap(mochiTexts.first);
      await tester.pumpAndSettle();
      expect(find.text('Profile $mochiId'), findsOneWidget);

      await tester.tap(find.text('Profile $mochiId'));
      await tester.pumpAndSettle();

      // 2. Tap selected pet's pill in the Today care card -> also opens Mochi's profile.
      await tester.tap(find.text('Mochi').last);
      await tester.pumpAndSettle();
      expect(find.text('Profile $mochiId'), findsOneWidget);

      await tester.tap(find.text('Profile $mochiId'));
      await tester.pumpAndSettle();

      // 3. Tap unselected pet's pill ('Luna') -> selects Luna without navigating.
      await tester.tap(find.text('Luna').last);
      await tester.pumpAndSettle();
      expect(visitedPaths, ['/pets/$mochiId', '/pets/$mochiId']);

      // 4. Tap now-selected 'Luna' pill -> opens Luna's profile.
      await tester.tap(find.text('Luna').last);
      await tester.pumpAndSettle();
      expect(find.text('Profile $lunaId'), findsOneWidget);
      expect(visitedPaths, [
        '/pets/$mochiId',
        '/pets/$mochiId',
        '/pets/$lunaId',
      ]);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'TodayScreen Coming up keeps just-passed unchecked reminders and scheduled events visible as Overdue',
    (tester) async {
      final now = DateTime.now();
      final tenMinsAgo = now.subtract(const Duration(minutes: 10));
      final oneHourAgo = now.subtract(const Duration(hours: 1));
      final fiveMinsAgo = now.subtract(const Duration(minutes: 5));

      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );

        await db.addReminder(
          householdId: hId,
          petId: petId,
          title: 'Overdue Reminder',
          eventType: EventType.medication,
          nextDue: tenMinsAgo,
        );

        await db.into(db.events).insert(
          EventsCompanion.insert(
            id: 'sched-overdue-evt',
            householdId: hId,
            petId: petId,
            type: EventType.vetVisit,
            title: 'Overdue Scheduled Vet',
            occurredAt: tenMinsAgo,
            createdAt: oneHourAgo,
            updatedAt: oneHourAgo,
          ),
        );

        await db.into(db.events).insert(
          EventsCompanion.insert(
            id: 'normal-logged-evt',
            householdId: hId,
            petId: petId,
            type: EventType.expense,
            title: 'Normal Past Expense',
            occurredAt: fiveMinsAgo,
            createdAt: fiveMinsAgo,
            updatedAt: fiveMinsAgo,
          ),
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TodayScreen(selectedPetId: null, onAddTask: () {}),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final listFinder = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Overdue Reminder'),
        150,
        scrollable: listFinder,
      );
      await tester.ensureVisible(find.text('Overdue Reminder'));
      await tester.pumpAndSettle();

      expect(find.text('Overdue Reminder'), findsOneWidget);
      expect(find.text('Overdue Scheduled Vet'), findsOneWidget);
      expect(find.text('Normal Past Expense'), findsNothing);

      final overdueTexts = tester
          .widgetList<Text>(find.textContaining('Overdue •'))
          .toList();
      expect(overdueTexts.length, 2);
      for (final t in overdueTexts) {
        expect(t.style?.color, AppColors.overdue);
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'TimelineScreen renders all milestones chronologically as hero cards instead of pinning only the latest',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.milestone,
          title: 'Park Adventure',
          occurredAt: now.subtract(const Duration(days: 10)),
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.vetVisit,
          title: 'Vet Clinic Visit',
          occurredAt: now.subtract(const Duration(days: 5)),
        );
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.milestone,
          title: 'Beach Day',
          occurredAt: now.subtract(const Duration(days: 1)),
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TimelineScreen(selectedPetId: null, onAddEvent: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Milestone'), findsNWidgets(2));
      expect(find.text('Beach Day'), findsOneWidget);
      expect(find.text('Vet Clinic Visit'), findsOneWidget);
      expect(find.text('Park Adventure'), findsOneWidget);

      final swimY = tester.getTopLeft(find.text('Beach Day')).dy;
      final vetY = tester.getTopLeft(find.text('Vet Clinic Visit')).dy;
      final walkY = tester.getTopLeft(find.text('Park Adventure')).dy;
      expect(swimY, lessThan(vetY));
      expect(vetY, lessThan(walkY));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'TimelineScreen loads storage photos lazily on scroll, caches them, and crops Milestone only in feed',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(resetPhotoImageCachesForTest);

      const sampleDataUrl =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC';
      final crop = const NormalizedCropRect(
        left: 0.1,
        top: 0.1,
        width: 0.8,
        height: 0.5,
      );
      final croppedSample = withPhotoCropFragment(sampleDataUrl, crop);
      const farStoragePath = 'users/u1/households/h1/media/far_photo_hash';
      final requestedPaths = <String>[];
      configureStoragePhotoResolver((path, {eventId}) async {
        requestedPaths.add(path);
        return sampleDataUrl;
      });

      final now = DateTime.now();
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        // Top Milestone with non-destructive crop fragment.
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.milestone,
          title: 'Cropped Hero',
          mediaRef: croppedSample,
          occurredAt: now,
        );
        // Filler events push the storage: event far below viewport.
        for (var i = 1; i <= 18; i++) {
          await db.addEvent(
            householdId: hId,
            petId: petId,
            type: EventType.vetVisit,
            title: 'Filler Visit $i',
            occurredAt: now.subtract(Duration(hours: i)),
          );
        }
        await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.vetVisit,
          title: 'Far Storage Photo',
          mediaRef: 'storage:$farStoragePath',
          occurredAt: now.subtract(const Duration(days: 5)),
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TimelineScreen(selectedPetId: null, onAddEvent: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Timeline uses CustomScrollView + SliverList.builder and does NOT fetch off-screen storage photo yet.
      expect(find.byType(CustomScrollView), findsOneWidget);
      final builderSlivers = tester
          .widgetList<SliverList>(find.byType(SliverList))
          .where((s) => s.delegate is SliverChildBuilderDelegate);
      expect(builderSlivers.length, 1);
      expect(requestedPaths, isEmpty);

      // 2. Milestone card applies non-destructive crop; detail sheet shows FULL photo.
      expect(find.byType(CroppedPhotoBox), findsOneWidget);
      await tester.tap(find.text('Cropped Hero'));
      await tester.pumpAndSettle();
      // Only the feed Milestone card uses CroppedPhotoBox, not the opened detail sheet.
      expect(find.byType(CroppedPhotoBox), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // 3. Scrolling down to the far event triggers exactly 1 resolver call.
      final listFinder = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Far Storage Photo'),
        300,
        scrollable: listFinder,
      );
      await tester.pumpAndSettle();
      expect(requestedPaths, [farStoragePath]);

      // 4. Scrolling back up and down again reuses cache (still 1 call total).
      await tester.scrollUntilVisible(
        find.text('Cropped Hero'),
        -300,
        scrollable: listFinder,
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Far Storage Photo'),
        300,
        scrollable: listFinder,
      );
      await tester.pumpAndSettle();
      expect(requestedPaths.length, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  test(
    'isPremiumUiEnabled is hidden on Apple platforms when billing is disabled',
    () {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(isPremiumUiEnabled, isFalse);

      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(isPremiumUiEnabled, isFalse);

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(isPremiumUiEnabled, isTrue);
    },
  );

  testWidgets(
    'Apple devices (iOS) hide all Premium/Subscription/PRO UI across Settings, Household, AddEventFormSheet, and modal',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      const sampleDataUrl =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC';
      late Event existingEvent;
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        final evtId = await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.vetVisit,
          title: 'Vet Visit',
          mediaRef: sampleDataUrl,
          occurredAt: DateTime.now(),
        );
        existingEvent = (await db.watchTimeline(petId).first).singleWhere(
          (e) => e.id == evtId,
        );
      });

      // 1. SettingsScreen hides Subscription tile.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Subscription'), findsNothing);
      expect(find.byIcon(Icons.workspace_premium_outlined), findsNothing);

      // 2. HouseholdScreen hides Premium membership card.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Premium membership'), findsNothing);
      expect(find.byIcon(Icons.workspace_premium_rounded), findsNothing);

      // 3. AddEventFormSheet with 1 photo hides PRO (3) upgrade tile & modal is a no-op.
      late BuildContext hostContext;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return ElevatedButton(
                    onPressed: () => showAddEventFormSheet(
                      context,
                      type: EventType.vetVisit,
                      existingEvent: existingEvent,
                    ),
                    child: const Text('Open event'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open event'));
      await tester.pumpAndSettle();
      expect(find.text('PRO (3)'), findsNothing);
      expect(find.byIcon(Icons.workspace_premium_outlined), findsNothing);

      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();

      await showSubscriptionModal(hostContext);
      await tester.pumpAndSettle();
      expect(find.text('Subscription'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'TodayScreen birthday and adoption cards share birthday design with small bottom-right Log milestone text',
    (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      DateTime yearsAgo(int years) {
        final year = today.year - years;
        final maxDay = DateTime(year, today.month + 1, 0).day;
        final day = today.day > maxDay ? maxDay : today.day;
        return DateTime(year, today.month, day);
      }

      late String petId;
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
          birthDate: yearsAgo(2),
          adoptionDate: yearsAgo(1),
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TodayScreen(selectedPetId: petId, onAddTask: () {}),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final bdayKey = ValueKey('anniversary-card-bday:$petId:${today.year}');
      final gotchaKey = ValueKey(
        'anniversary-card-gotcha:$petId:${today.year}',
      );
      final bdayCardFinder = find.byKey(bdayKey);
      final gotchaCardFinder = find.byKey(gotchaKey);

      expect(bdayCardFinder, findsOneWidget);
      expect(gotchaCardFinder, findsOneWidget);
      expect(find.text('Add memory'), findsNothing);
      expect(find.byIcon(Icons.close_rounded), findsNWidgets(2));

      for (final entry in [
        (
          finder: bdayCardFinder,
          bgColor: AppColors.peach.withValues(alpha: 0.18),
          accentColor: AppColors.ctaEnd,
        ),
        (
          finder: gotchaCardFinder,
          bgColor: AppColors.secondary.withValues(alpha: 0.12),
          accentColor: AppColors.secondary,
        ),
      ]) {
        final cardFinder = entry.finder;
        final cardContainer = tester.widget<Container>(cardFinder);
        final decoration = cardContainer.decoration! as BoxDecoration;
        expect(decoration.borderRadius, BorderRadius.circular(24));
        expect(decoration.color, entry.bgColor);

        final avatar = tester.widget<PetAvatarArt>(
          find.descendant(of: cardFinder, matching: find.byType(PetAvatarArt)),
        );
        expect(avatar.size, 58);

        final milestoneFinder = find.descendant(
          of: cardFinder,
          matching: find.text('Log milestone'),
        );
        expect(milestoneFinder, findsOneWidget);
        final milestoneText = tester.widget<Text>(milestoneFinder);
        expect(milestoneText.style?.fontSize, 12);
        expect(milestoneText.style?.color, entry.accentColor);

        final alignFinder = find.descendant(
          of: cardFinder,
          matching: find.ancestor(
            of: milestoneFinder,
            matching: find.byType(Align),
          ),
        );
        expect(alignFinder, findsOneWidget);
        final alignWidget = tester.widget<Align>(alignFinder);
        expect(alignWidget.alignment, Alignment.centerRight);

        final cardRect = tester.getRect(cardFinder);
        final textRect = tester.getRect(milestoneFinder);
        expect(textRect.center.dx, greaterThan(cardRect.center.dx));
        expect(textRect.center.dy, greaterThan(cardRect.center.dy));
      }

      // Dismissing adoption card removes only that card.
      await tester.tap(
        find.descendant(
          of: gotchaCardFinder,
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      await tester.pumpAndSettle();

      expect(gotchaCardFinder, findsNothing);
      expect(bdayCardFinder, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'TodayScreen stays mounted without skeleton flash or scroll jump on household invalidate and Breakfast tap',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 620));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.now();
      late String hId;
      late String petId;
      await tester.runAsync(() async {
        hId = await db.ensureLocalHousehold();
        petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        for (var i = 0; i < 6; i++) {
          await db.addReminder(
            householdId: hId,
            petId: petId,
            title: 'Reminder $i',
            eventType: EventType.medication,
            nextDue: now.add(Duration(hours: i + 1)),
          );
        }
      });

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: TodayScreen(selectedPetId: petId, onAddTask: () {}),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      final listFinder = find.byKey(const PageStorageKey<String>('today_list'));
      expect(listFinder, findsOneWidget);
      final scrollController = tester
          .state<ScrollableState>(
            find.descendant(of: listFinder, matching: find.byType(Scrollable)).first,
          )
          .position;
      scrollController.jumpTo(140);
      await tester.pump();
      final offsetBefore = scrollController.pixels;
      expect(offsetBefore, greaterThan(100));

      // 1. Invalidating localHouseholdIdProvider (resolving to the same hId)
      // must NOT flash TodayLoadingSkeleton or jump back to top.
      container.invalidate(localHouseholdIdProvider);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byType(TodayLoadingSkeleton), findsNothing);
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TodayLoadingSkeleton), findsNothing);
      expect(scrollController.pixels, closeTo(offsetBefore, 0.5));

      // 2. Tapping Breakfast updates tile to ✓ without flashing skeleton or jumping.
      await tester.ensureVisible(find.text('Breakfast'));
      await tester.pumpAndSettle();
      final offsetAtBreakfast = scrollController.pixels;
      await tester.tap(find.text('Breakfast'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byType(TodayLoadingSkeleton), findsNothing);
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(find.text('✓'), findsOneWidget);
      expect(find.byType(TodayLoadingSkeleton), findsNothing);
      expect(scrollController.pixels, closeTo(offsetAtBreakfast, 0.5));

      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(Duration.zero);
    },
  );
}

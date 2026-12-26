import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/core/widgets/weight_insights_card.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/database_providers.dart';
import 'package:pet_tracker/data/local/tables.dart';
import 'package:pet_tracker/domain/currency.dart';
import 'package:pet_tracker/domain/presets.dart';
import 'package:pet_tracker/domain/weight_insights.dart';
import 'package:pet_tracker/features/costs/costs_screen.dart';
import 'package:pet_tracker/features/events/add_event_form_sheet.dart';
import 'package:pet_tracker/features/timeline/timeline_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  test('formatThb formats satang to THB with commas and optional code', () {
    expect(formatThb(45000), '฿450');
    expect(formatThb(125050), '฿1,250.50');
    expect(formatThb(45000, showCode: true), '฿450 THB');
    expect(formatThb(0), '฿0');
  });

  test(
    'presets, searchPresets, and presetLabelForSubtype support EN and TH',
    () {
      expect(subcategoryNameForId('rabies', isThai: false), 'Rabies');
      expect(subcategoryNameForId('rabies', isThai: true), 'วัคซีนพิษสุนัขบ้า');
      expect(subcategoryNameForId('food_bag', isThai: true), 'ค่าอาหารและขนม');

      final thaiSearch = searchPresets('เห็บ');
      expect(thaiSearch.any((p) => p.subcategoryId == 'flea_tick'), isTrue);

      final clinicSearch = searchPresets('clinic');
      expect(clinicSearch.any((p) => p.subcategoryId == 'illness_visit'), isTrue);
    },
  );

  testWidgets(
    'Timeline Weight auto-selects first pet and never combines multiple pets',
    (tester) async {
      late String pet1Id;
      late String pet2Id;

      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        pet1Id = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
          sizeClass: 'small',
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        pet2Id = await db.addPet(
          householdId: hId,
          name: 'Biscuit',
          species: 'cat',
          sizeClass: 'medium',
        );

        final now = DateTime.now();
        await db.addEvent(
          householdId: hId,
          petId: pet1Id,
          type: EventType.weight,
          title: 'Mochi weigh-in',
          value: 5.6,
          occurredAt: now,
        );
        await db.addEvent(
          householdId: hId,
          petId: pet2Id,
          type: EventType.weight,
          title: 'Biscuit weigh-in',
          value: 4.2,
          occurredAt: now,
        );
      });

      String? selectedPetCallback;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: TimelineScreen(
                selectedPetId: null,
                onAddEvent: () {},
                onSelectPet: (id) => selectedPetCallback = id,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Weight'));
      await tester.pumpAndSettle();

      expect(selectedPetCallback, pet1Id);
      expect(find.text('5.6 kg'), findsWidgets);
      expect(find.text('Mochi weigh-in'), findsOneWidget);
      expect(find.text('4.2 kg'), findsNothing);
      expect(find.text('Biscuit weigh-in'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets('CostsScreen formats expenses in THB (฿) instead of USD (\$)', (
    tester,
  ) async {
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
        type: EventType.expense,
        subcategoryId: 'food_bag',
        title: 'Pet food & treats',
        amountMinor: 125000,
        currency: 'THB',
        occurredAt: DateTime.now(),
      );
    });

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
    await tester.pumpAndSettle();

    expect(find.text('฿1,250'), findsWidgets);
    expect(find.textContaining('\$'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  test(
    'computeNiceWeightAxis produces clean rounded ticks without decimals noise',
    () {
      final scale1 = computeNiceWeightAxis([2.1, 2.9]);
      expect(scale1.ticks, [2.0, 2.5, 3.0]);
      expect(scale1.ticks.map(formatAxisTick).toList(), ['2', '2.5', '3']);

      final scale2 = computeNiceWeightAxis([10.2, 11.4]);
      expect(scale2.ticks, [10.0, 10.5, 11.0, 11.5]);
      expect(scale2.ticks.map(formatAxisTick).toList(), [
        '10',
        '10.5',
        '11',
        '11.5',
      ]);
    },
  );

  testWidgets(
    'WeightInsightsCard omits healthy range band and provides Dots toggle chip',
    (tester) async {
      final now = DateTime.now();
      final pet = Pet(
        id: 'pet-1',
        householdId: 'hh-1',
        name: 'Mochi',
        species: 'dog',
        breed: null,
        birthDate: null,
        adoptionDate: null,
        sizeClass: 'small',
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
          id: 'w1',
          householdId: 'hh-1',
          petId: 'pet-1',
          type: EventType.weight,
          subtype: null,
          occurredAt: now.subtract(const Duration(days: 10)),
          title: 'Weight 1',
          note: null,
          value: 2.1,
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
          id: 'w2',
          householdId: 'hh-1',
          petId: 'pet-1',
          type: EventType.weight,
          subtype: null,
          occurredAt: now,
          title: 'Weight 2',
          note: null,
          value: 2.9,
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

      expect(find.textContaining('Healthy range:'), findsNothing);
      expect(find.text('Dots'), findsOneWidget);

      await tester.tap(find.text('Dots'));
      await tester.pumpAndSettle();
      expect(find.text('Dots'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AddEventFormSheet supports multi-pet selection and equal THB cost splitting',
    (tester) async {
      late String dogId;
      late String cat1Id;
      late String cat2Id;

      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        dogId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));
        cat1Id = await db.addPet(
          householdId: hId,
          name: 'Biscuit',
          species: 'cat',
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));
        cat2Id = await db.addPet(
          householdId: hId,
          name: 'Luna',
          species: 'cat',
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        showAddEventFormSheet(context, type: EventType.expense),
                    child: const Text('Open form'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open form'));
      await tester.pumpAndSettle();

      expect(find.text('Mochi'), findsOneWidget);
      expect(find.text('Biscuit'), findsOneWidget);
      expect(find.text('Luna'), findsOneWidget);

      // Deselect Mochi (default first pet) and select both cats.
      await tester.tap(find.text('Mochi'));
      await tester.tap(find.text('Biscuit'));
      await tester.tap(find.text('Luna'));
      await tester.pumpAndSettle();

      expect(find.text('Split equally'), findsOneWidget);
      expect(find.text('Full amount each'), findsOneWidget);

      // Enter 1000 THB in the Amount (THB) field (first TextField when Title is removed).
      await tester.enterText(find.byType(TextField).first, '1000');
      await tester.pumpAndSettle();
      expect(find.text('฿500 per pet (2 pets)'), findsOneWidget);

      await tester.tap(find.text('Save event'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final dogEvents = await tester.runAsync(
        () => db.watchTimeline(dogId).first,
      );
      final cat1Events = await tester.runAsync(
        () => db.watchTimeline(cat1Id).first,
      );
      final cat2Events = await tester.runAsync(
        () => db.watchTimeline(cat2Id).first,
      );

      expect(dogEvents, isEmpty);
      expect(cat1Events?.length, 1);
      expect(cat1Events?.single.amountMinor, 50000);
      expect(cat1Events?.single.currency, 'THB');
      expect(cat2Events?.length, 1);
      expect(cat2Events?.single.amountMinor, 50000);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets('CostsScreen totals all pets and filters by selectedPetId', (
    tester,
  ) async {
    late String cat1Id;
    await tester.runAsync(() async {
      final hId = await db.ensureLocalHousehold();
      final dogId = await db.addPet(
        householdId: hId,
        name: 'Mochi',
        species: 'dog',
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      cat1Id = await db.addPet(
        householdId: hId,
        name: 'Biscuit',
        species: 'cat',
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final cat2Id = await db.addPet(
        householdId: hId,
        name: 'Luna',
        species: 'cat',
      );

      final now = DateTime.now();
      await db.addEvent(
        householdId: hId,
        petId: dogId,
        type: EventType.expense,
        title: 'Dog grooming',
        amountMinor: 80000,
        currency: 'THB',
        occurredAt: now,
      );
      await db.addEvent(
        householdId: hId,
        petId: cat1Id,
        type: EventType.expense,
        title: 'Cat food A',
        amountMinor: 50000,
        currency: 'THB',
        occurredAt: now,
      );
      await db.addEvent(
        householdId: hId,
        petId: cat2Id,
        type: EventType.expense,
        title: 'Cat food B',
        amountMinor: 50000,
        currency: 'THB',
        occurredAt: now,
      );
    });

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
    await tester.pumpAndSettle();

    // All pets total: 800 + 500 + 500 = 1,800 THB
    expect(find.text('฿1,800'), findsWidgets);
    expect(find.text('Dog grooming'), findsOneWidget);

    // Filter to cat1Id via selectedPetId -> 500 THB (Cat food A only).
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(
            body: CostsScreen(selectedPetId: cat1Id, onAddExpense: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('฿500'), findsWidgets);
    expect(find.text('Cat food A'), findsOneWidget);
    expect(find.text('Cat food B'), findsNothing);
    expect(find.text('Dog grooming'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}

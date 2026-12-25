import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/core/l10n/app_strings.dart';
import 'package:pet_tracker/core/theme/theme_provider.dart';
import 'package:pet_tracker/core/widgets/photo_crop_ref.dart';
import 'package:pet_tracker/core/widgets/photo_viewer.dart';
import 'package:pet_tracker/core/widgets/subcategory_chip_list.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/database_providers.dart';
import 'package:pet_tracker/data/local/tables.dart';
import 'package:pet_tracker/domain/event_display.dart';
import 'package:pet_tracker/features/costs/costs_screen.dart';
import 'package:pet_tracker/features/events/add_event_form_sheet.dart';
import 'package:pet_tracker/features/events/add_event_sheet.dart';
import 'package:pet_tracker/features/pets/edit_pet_sheet.dart';
import 'package:pet_tracker/features/today/today_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Event _makeEvent({
  required EventType type,
  required String title,
  String? subcategoryId,
  double? value,
}) {
  final now = DateTime.now();
  return Event(
    id: 'evt-1',
    householdId: 'hh-1',
    petId: 'pet-1',
    type: type,
    subtype: subcategoryId,
    occurredAt: now,
    title: title,
    note: null,
    value: value,
    amountMinor: null,
    currency: null,
    mediaRef: null,
    reminderId: null,
    createdBy: null,
    createdAt: now,
    updatedAt: now,
    deletedAt: null,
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

  test('canonicalizeEventTitle and localizedEventTitle translate dynamically', () {
    final en = AppStrings.of(AppLanguage.en);
    final th = AppStrings.of(AppLanguage.th);

    // Preset typed/saved in Thai canonicalizes to English and renders per lang.
    final canonicalRabies = canonicalizeEventTitle(
      type: EventType.vaccine,
      rawTitle: 'วัคซีนพิษสุนัขบ้า',
      subcategoryId: 'rabies',
    );
    expect(canonicalRabies, 'Rabies');

    final rabiesEvent = _makeEvent(
      type: EventType.vaccine,
      subcategoryId: 'rabies',
      title: canonicalRabies,
    );
    expect(localizedEventTitle(rabiesEvent, en), 'Rabies');
    expect(localizedEventTitle(rabiesEvent, th), 'วัคซีนพิษสุนัขบ้า');

    // Weight canonicalizes and renders with active unit + language.
    final canonicalWeight = canonicalizeEventTitle(
      type: EventType.weight,
      rawTitle: 'น้ำหนัก: 5.5 kg',
      valueKg: 5.5,
    );
    expect(canonicalWeight, 'Weight');

    final weightEvent = _makeEvent(
      type: EventType.weight,
      subcategoryId: 'weigh_in',
      title: canonicalWeight,
      value: 5.5,
    );
    expect(
      localizedEventTitle(weightEvent, en, weightUnit: 'kg'),
      'Weight: 5.5 kg',
    );
    expect(
      localizedEventTitle(weightEvent, th, weightUnit: 'kg'),
      'น้ำหนัก: 5.5 kg',
    );
    expect(
      localizedEventTitle(weightEvent, en, weightUnit: 'lb'),
      'Weight: 12.1 lb',
    );

    // Meal & Water translate in both directions (canonical or legacy title).
    final breakfast = _makeEvent(
      type: EventType.meal,
      subcategoryId: 'breakfast',
      title: 'Breakfast',
    );
    expect(localizedEventTitle(breakfast, en), 'Breakfast');
    expect(localizedEventTitle(breakfast, th), 'มื้อเช้า');

    final legacyWater = _makeEvent(type: EventType.water, title: 'Drink water');
    expect(localizedEventTitle(legacyWater, en), 'Drink water');
    expect(localizedEventTitle(legacyWater, th), 'ดื่มน้ำ');

    // Custom user titles are never overwritten.
    final customTitle = canonicalizeEventTitle(
      type: EventType.vetVisit,
      rawTitle: 'Dr. Somchai Clinic',
      subcategoryId: 'checkup',
    );
    expect(customTitle, 'Dr. Somchai Clinic');
    final customEvent = _makeEvent(
      type: EventType.vetVisit,
      subcategoryId: 'checkup',
      title: customTitle,
    );
    expect(localizedEventTitle(customEvent, en), 'Dr. Somchai Clinic');
    expect(localizedEventTitle(customEvent, th), 'Dr. Somchai Clinic');
  });

  testWidgets(
    'AddEventSheet omits Weight & Photo and shows 6 tiles in 3x2 grid',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showAddEventSheet(context),
                    child: const Text('Open add sheet'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open add sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Vet visit'), findsOneWidget);
      expect(find.text('Vaccine'), findsOneWidget);
      expect(find.text('Medication'), findsOneWidget);
      expect(find.text('Expense'), findsOneWidget);
      expect(find.text('Milestone'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);

      expect(find.text('Weight'), findsNothing);
      expect(find.text('Photo'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AddEventFormSheet hides ChoiceChip tick icons and allows unselecting subcategory',
    (tester) async {
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late String petId;
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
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
                    onPressed: () => showAddEventFormSheet(
                      context,
                      type: EventType.vaccine,
                      initialPetId: petId,
                    ),
                    child: const Text('Open vaccine form'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open vaccine form'));
      await tester.pumpAndSettle();

      // Shared SubcategoryChipList is rendered for subcategories; any remaining
      // ChoiceChips must disable the checkmark tick icon.
      expect(find.byType(SubcategoryChipList), findsOneWidget);
      expect(find.byType(SubcategoryChip), findsWidgets);
      final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
      for (final chip in chips) {
        expect(chip.showCheckmark, isFalse);
      }

      // Title field is removed; subcategory selection derives title automatically.
      expect(find.text('Title'), findsNothing);

      // Select 'Rabies' subcategory chip.
      await tester.ensureVisible(find.text('Rabies'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rabies'));
      await tester.pumpAndSettle();

      var rabiesChip = tester.widget<SubcategoryChip>(
        find.widgetWithText(SubcategoryChip, 'Rabies'),
      );
      expect(rabiesChip.selected, isTrue);

      // Tap 'Rabies' again to unselect it.
      await tester.tap(find.widgetWithText(SubcategoryChip, 'Rabies'));
      await tester.pumpAndSettle();

      rabiesChip = tester.widget<SubcategoryChip>(
        find.widgetWithText(SubcategoryChip, 'Rabies'),
      );
      expect(rabiesChip.selected, isFalse);

      // Selecting 'Rabies' in Thai mode and entering a Note stores canonical 'Rabies' + note.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TextField).first),
      );
      container.read(languageProvider.notifier).setLanguage(AppLanguage.th);
      await tester.pumpAndSettle();

      await tester.tap(find.text('วัคซีนพิษสุนัขบ้า'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'Right shoulder');
      await tester.pumpAndSettle();

      await tester.tap(find.text('บันทึกกิจกรรม'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      final saved = await tester.runAsync(() => db.watchTimeline(petId).first);
      expect(saved?.length, 1);
      expect(saved?.single.subcategoryId, 'rabies');
      expect(saved?.single.title, 'Rabies');
      expect(saved?.single.note, 'Right shoulder');
    },
  );

  testWidgets(
    'CostsScreen filter sheet uses shared SubcategoryChipList with All toggle',
    (tester) async {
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
          title: 'Food & treats',
          subcategoryId: 'food_bag',
          amountMinor: 50000,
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
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.filter_alt));
      await tester.pumpAndSettle();

      // Select 'Expense' category to reveal SubcategoryChipList.
      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();

      expect(find.byType(SubcategoryChipList), findsOneWidget);
      var allChip = tester.widget<SubcategoryChip>(
        find.widgetWithText(SubcategoryChip, 'All'),
      );
      expect(allChip.selected, isTrue);

      // Toggle a preset subcategory chip: 'All' becomes unselected.
      final foodChipFinder = find.widgetWithText(
        SubcategoryChip,
        'Food & treats',
      );
      await tester.ensureVisible(foodChipFinder);
      await tester.pumpAndSettle();
      await tester.tap(foodChipFinder);
      await tester.pumpAndSettle();

      allChip = tester.widget<SubcategoryChip>(
        find.widgetWithText(SubcategoryChip, 'All'),
      );
      var foodChip = tester.widget<SubcategoryChip>(foodChipFinder);
      expect(allChip.selected, isFalse);
      expect(foodChip.selected, isTrue);

      // Tap 'All' to clear the subcategory selection.
      await tester.tap(find.widgetWithText(SubcategoryChip, 'All'));
      await tester.pumpAndSettle();

      allChip = tester.widget<SubcategoryChip>(
        find.widgetWithText(SubcategoryChip, 'All'),
      );
      foodChip = tester.widget<SubcategoryChip>(foodChipFinder);
      expect(allChip.selected, isTrue);
      expect(foodChip.selected, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'TodayScreen care card fits content cleanly in EN and TH without overflow',
    (tester) async {
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        await db.addPet(householdId: hId, name: 'Mochi', species: 'dog');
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
      await tester.pumpAndSettle();

      expect(find.text('Breakfast'), findsOneWidget);
      expect(find.text('Drink water'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Thai and verify live translation without overflow.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TodayScreen)),
      );
      container.read(languageProvider.notifier).setLanguage(AppLanguage.th);
      await tester.pumpAndSettle();

      expect(find.text('มื้อเช้า'), findsOneWidget);
      expect(find.text('ดื่มน้ำ'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AddEventFormSheet picking a future date switches to Set reminder and saves one-off reminder',
    (tester) async {
      late String hId;
      late String petId;
      await tester.runAsync(() async {
        hId = await db.ensureLocalHousehold();
        petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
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
                    onPressed: () => showAddEventFormSheet(
                      context,
                      type: EventType.vaccine,
                      initialPetId: petId,
                    ),
                    child: const Text('Open vaccine form'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open vaccine form'));
      await tester.pumpAndSettle();

      expect(find.text('None'), findsOneWidget);
      expect(find.text('Daily'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Yearly'), findsOneWidget);
      expect(find.text('Save event'), findsOneWidget);

      await tester.ensureVisible(find.text('Today'));
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();

      expect(find.byType(CalendarDatePicker), findsOneWidget);
      final now = DateTime.now();
      final daysInMonth = DateUtils.getDaysInMonth(now.year, now.month);
      final nextDayLabel = now.day < daysInMonth ? '${now.day + 1}' : '1';
      if (now.day >= daysInMonth) {
        await tester.tap(find.byTooltip('Next month'));
        await tester.pumpAndSettle();
      }
      await tester.tap(
        find.descendant(
          of: find.byType(CalendarDatePicker),
          matching: find.text(nextDayLabel),
        ),
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Today'), findsNothing);
      expect(find.text('Set reminder'), findsOneWidget);

      await tester.ensureVisible(find.text('Set reminder'));
      await tester.tap(find.text('Set reminder'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      final reminders = await tester.runAsync(
        () => db.watchUpcomingReminders(hId).first,
      );
      expect(reminders?.length, 1);
      expect(reminders?.single.repeatEvery, isNull);
      expect(reminders?.single.repeatUnit, isNull);
    },
  );

  testWidgets(
    'EditPetSheet shows icon-only re-crop badge at bottom-right of pet photo without text label',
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
        photoRef: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC',
        notes: null,
        createdBy: null,
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showEditPetSheet(context, pet: pet),
                    child: const Text('Open edit'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open edit'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.crop_rounded), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byIcon(Icons.crop_rounded),
          matching: find.byType(Positioned),
        ),
        findsOneWidget,
      );
      expect(find.text('Re-crop'), findsNothing);
      expect(find.text('Change photo'), findsOneWidget);
      expect(find.text('Remove photo'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AddEventFormSheet Medication shows Cost and Pill count (1-5) selector and saves both',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late String petId;
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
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
                    onPressed: () => showAddEventFormSheet(
                      context,
                      type: EventType.medication,
                      initialPetId: petId,
                    ),
                    child: const Text('Open medication form'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open medication form'));
      await tester.pumpAndSettle();

      expect(find.text('Cost (optional, THB)'), findsOneWidget);
      expect(find.text('Pills'), findsOneWidget);
      expect(find.text('Select'), findsOneWidget);

      // Enter cost.
      final textFields = find.byType(TextField);
      await tester.ensureVisible(textFields.first);
      await tester.enterText(textFields.first, '350');
      await tester.pumpAndSettle();

      // Open pill-count selector (1-5) and pick 3.
      await tester.ensureVisible(find.text('Select'));
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();

      expect(find.text('Number of pills'), findsOneWidget);
      for (var i = 1; i <= 5; i++) {
        expect(find.text('$i'), findsOneWidget);
      }
      await tester.tap(find.text('3'));
      await tester.pumpAndSettle();

      expect(find.text('3'), findsOneWidget);
      expect(find.text('pills'), findsOneWidget);

      // Enter dose note and save.
      await tester.ensureVisible(textFields.last);
      await tester.enterText(textFields.last, 'After meal');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save event'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final savedList = await tester.runAsync(
        () => db.watchTimeline(petId).first,
      );
      expect(savedList?.length, 1);
      final saved = savedList!.single;
      expect(saved.type, EventType.medication);
      expect(saved.amountMinor, 35000);
      expect(saved.currency, 'THB');
      expect(saved.value, 3.0);
      expect(saved.note, 'After meal');

      // Reopen in edit mode and confirm values are pre-populated.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showAddEventFormSheet(
                      context,
                      type: EventType.medication,
                      existingEvent: saved,
                    ),
                    child: const Text('Edit medication'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Edit medication'));
      await tester.pumpAndSettle();

      expect(find.text('350.00'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('pills'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  test('relativeDueLabel marks same-day past time as Overdue', () {
    final now = DateTime(2026, 12, 25, 13, 30);
    final past5m = now.subtract(const Duration(minutes: 5));
    final future5m = now.add(const Duration(minutes: 5));

    final en = AppStrings.of(AppLanguage.en);
    final th = AppStrings.of(AppLanguage.th);

    expect(en.relativeDueLabel(past5m, now: now), 'Overdue');
    expect(th.relativeDueLabel(past5m, now: now), 'เลยกำหนด');
    expect(en.relativeDueLabel(future5m, now: now), 'Today');
    expect(th.relativeDueLabel(future5m, now: now), 'วันนี้');
  });

  testWidgets(
    'AddEventFormSheet note field grows vertically when typing long multiline text',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late String petId;
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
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
                    onPressed: () => showAddEventFormSheet(
                      context,
                      type: EventType.medication,
                      initialPetId: petId,
                    ),
                    child: const Text('Open medication form'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open medication form'));
      await tester.pumpAndSettle();

      final noteField = find.byType(TextField).last;
      await tester.ensureVisible(noteField);
      await tester.pumpAndSettle();
      final heightBefore = tester.getSize(noteField).height;

      await tester.enterText(
        noteField,
        'Line 1\nLine 2\nLine 3\nLine 4\nLine 5\nLine 6',
      );
      await tester.pumpAndSettle();
      final heightAfter = tester.getSize(noteField).height;

      expect(heightAfter, greaterThan(heightBefore));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AddEventFormSheet Milestone shows crop button on photo and saves cropped photo',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const sampleDataUrl =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC';

      late String petId;
      late Event milestoneEvent;
      late Event vetEvent;
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        final milestoneId = await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.milestone,
          title: 'First Walk',
          mediaRef: sampleDataUrl,
          occurredAt: DateTime.now(),
        );
        final vetId = await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.vetVisit,
          title: 'Checkup',
          mediaRef: sampleDataUrl,
          occurredAt: DateTime.now(),
        );
        final all = await db.watchTimeline(petId).first;
        milestoneEvent = all.singleWhere((e) => e.id == milestoneId);
        vetEvent = all.singleWhere((e) => e.id == vetId);
      });

      // 1. Non-milestone event photo must NOT show crop badge.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showAddEventFormSheet(
                    context,
                    type: EventType.vetVisit,
                    existingEvent: vetEvent,
                  ),
                  child: const Text('Edit vet'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit vet'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.crop_rounded), findsNothing);
      Navigator.of(tester.element(find.text('Save changes'))).pop();
      await tester.pumpAndSettle();

      // 2. Milestone event photo shows crop badge, opens Timeline cropper, saves cropped PNG.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showAddEventFormSheet(
                    context,
                    type: EventType.milestone,
                    existingEvent: milestoneEvent,
                  ),
                  child: const Text('Edit milestone'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit milestone'));
      await tester.pumpAndSettle();

      final cropIcon = find.byIcon(Icons.crop_rounded);
      await tester.ensureVisible(cropIcon);
      await tester.pumpAndSettle();
      expect(cropIcon, findsOneWidget);

      await tester.tap(cropIcon);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Drag or zoom to frame the photo for Timeline'),
        findsOneWidget,
      );
      await tester.tap(find.text('Use photo'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      final updated = (await tester.runAsync(
        () => db.watchTimeline(petId).first,
      ))!
          .singleWhere((e) => e.id == milestoneEvent.id);
      final refs = decodeEventMediaRefs(updated.mediaRef);
      expect(refs.length, 1);
      // Full uncropped image is preserved; crop metadata is attached via #crop=.
      expect(stripPhotoCropFragment(refs.first), sampleDataUrl);
      expect(parsePhotoCropFragment(refs.first), isNotNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AddEventFormSheet photo delete uses trash icon and asks confirmation before removing',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const sampleDataUrl =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP435H2H4QZ0lb9/w/CAGh2C/XZD2jEAAAAAElFTkSuQmCC';

      late Event existing;
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        final eventId = await db.addEvent(
          householdId: hId,
          petId: petId,
          type: EventType.vetVisit,
          title: 'Vet Visit',
          mediaRef: sampleDataUrl,
          occurredAt: DateTime.now(),
        );
        existing = (await db.watchTimeline(petId).first).singleWhere(
          (e) => e.id == eventId,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showAddEventFormSheet(
                    context,
                    type: EventType.vetVisit,
                    existingEvent: existing,
                  ),
                  child: const Text('Open event'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open event'));
      await tester.pumpAndSettle();

      final trashIcon = find.byIcon(Icons.delete_outline_rounded);
      await tester.ensureVisible(trashIcon);
      await tester.pumpAndSettle();
      expect(trashIcon, findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNothing);

      // Cancel keeps the photo.
      await tester.tap(trashIcon);
      await tester.pumpAndSettle();
      expect(find.text('Delete this photo?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('1/1'), findsOneWidget);

      // Confirm removes the photo.
      await tester.tap(trashIcon);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('0/1'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}

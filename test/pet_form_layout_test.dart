import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/database_providers.dart';
import 'package:pet_tracker/data/local/tables.dart';
import 'package:pet_tracker/features/events/add_event_form_sheet.dart';
import 'package:pet_tracker/features/pets/create_pet_screen.dart';
import 'package:pet_tracker/features/pets/edit_pet_sheet.dart';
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

  testWidgets(
    'CreatePetScreen fits on 390x844 mobile viewport without needing to scroll',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: CreatePetScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final scrollable = tester.widget<Scrollable>(
        find
            .descendant(
              of: find.byType(Expanded),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final position = scrollable.controller?.position;
      // Check via ScrollableState from context if controller is internal.
      final state = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(Expanded),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(position ?? state.position, isNotNull);
      expect(state.position.maxScrollExtent, 0);

      // Both top avatar controls and bottom Size / CTA must be visible on screen.
      expect(find.text('Choose photo'), findsOneWidget);
      expect(find.text('Medium'), findsOneWidget);
      expect(find.text('Save pet'), findsOneWidget);
    },
  );

  testWidgets(
    'EditPetSheet places Save changes on the same top-right row as Edit <petname> and saves changes',
    (tester) async {
      late Pet pet;
      await tester.runAsync(() async {
        final hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        pet = (await db.watchPet(petId).first)!;
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showEditPetSheet(context, pet: pet),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final titleFinder = find.text('Edit Mochi');
      final saveFinder = find.text('Save changes');
      expect(titleFinder, findsOneWidget);
      expect(saveFinder, findsOneWidget);

      final titleCenter = tester.getCenter(titleFinder);
      final saveCenter = tester.getCenter(saveFinder);
      expect((titleCenter.dy - saveCenter.dy).abs(), lessThan(8));
      expect(saveCenter.dx, greaterThan(titleCenter.dx));

      // Edit the pet name and tap top-right Save changes.
      await tester.enterText(find.byType(TextField).first, 'Mochi Jr');
      await tester.tap(saveFinder);
      await tester.pumpAndSettle();

      final updated = await tester.runAsync(() => db.watchPet(pet.id).first);
      expect(updated?.name, 'Mochi Jr');
    },
  );

  testWidgets(
    'showAddEventFormSheet edits an existing reminder with activity UI and updates DB',
    (tester) async {
      late String hId;
      late String remId;
      late Reminder reminder;
      final due = DateTime(2027, 5, 10, 9, 30);

      await tester.runAsync(() async {
        hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        remId = await db.addReminder(
          householdId: hId,
          petId: petId,
          title: 'Rabies booster',
          eventType: EventType.vaccine,
          subcategoryId: 'rabies',
          nextDue: due,
          repeatEvery: 1,
          repeatUnit: 'year',
          leadMinutes: 30,
          note: 'Initial note',
        );
        reminder = (await db.watchUpcomingReminders(hId).first).single;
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
                    type: reminder.eventType,
                    existingReminder: reminder,
                  ),
                  child: const Text('Edit reminder'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Edit reminder'));
      await tester.pumpAndSettle();

      // Uses the Activity form UI: Repeat row, notification lead bell, note, and Save changes.
      expect(find.text('Repeat'), findsOneWidget);
      expect(find.text('30 min'), findsOneWidget);
      expect(find.text('Save changes'), findsOneWidget);
      expect(find.text('Initial note'), findsOneWidget);

      // Change repeat cadence to Monthly and update the note.
      await tester.ensureVisible(find.text('Monthly'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Monthly'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'Bring vet card');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save changes'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final updatedList = await tester.runAsync(
        () => db.watchUpcomingReminders(hId).first,
      );
      expect(updatedList?.length, 1);
      final updated = updatedList!.single;
      expect(updated.id, remId);
      expect(updated.repeatUnit, 'month');
      expect(updated.repeatEvery, 1);
      expect(updated.leadMinutes, 30);
      expect(updated.note, 'Bring vet card');
      expect(updated.nextDue, due);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'showAddEventFormSheet editThisOccurrenceOnly hides repeat pills and creates one-off reminder',
    (tester) async {
      late String hId;
      late String remId;
      late Reminder reminder;
      final due = DateTime(2027, 5, 10, 9, 30);

      await tester.runAsync(() async {
        hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        remId = await db.addReminder(
          householdId: hId,
          petId: petId,
          title: 'Heartworm pill',
          eventType: EventType.medication,
          subcategoryId: 'heartworm',
          nextDue: due,
          repeatEvery: 1,
          repeatUnit: 'month',
          leadMinutes: 15,
        );
        reminder = (await db.watchUpcomingReminders(hId).first).single;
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
                    type: reminder.eventType,
                    existingReminder: reminder,
                    editThisOccurrenceOnly: true,
                    occurrenceDate: due,
                  ),
                  child: const Text('Edit single'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Edit single'));
      await tester.pumpAndSettle();

      expect(find.text('Repeat'), findsNothing);
      expect(find.text('Save changes'), findsOneWidget);
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'Double check dose');
      await tester.tap(find.text('Save changes'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final list = await tester.runAsync(
        () => db.watchUpcomingReminders(hId).first,
      );
      expect(list?.length, 2);
      final series = list!.firstWhere((r) => r.id == remId);
      final detached = list.firstWhere((r) => r.id != remId);
      expect(series.nextDue, DateTime(2027, 6, 10, 9, 30));
      expect(detached.repeatUnit, isNull);
      expect(detached.note, 'Double check dose');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'reminder lead selector supports On time (0) and Off (-1) distinctly',
    (tester) async {
      late String hId;
      late String remId;
      final due = DateTime(2027, 5, 10, 9, 30);

      await tester.runAsync(() async {
        hId = await db.ensureLocalHousehold();
        final petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        remId = await db.addReminder(
          householdId: hId,
          petId: petId,
          title: 'Rabies booster',
          eventType: EventType.vaccine,
          subcategoryId: 'rabies',
          nextDue: due,
          leadMinutes: 30,
        );
      });

      Future<void> openSheet() async {
        final reminder = (await tester.runAsync(
          () => db.watchUpcomingReminders(hId).first,
        ))!.singleWhere((r) => r.id == remId);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => showAddEventFormSheet(
                      context,
                      type: reminder.eventType,
                      existingReminder: reminder,
                    ),
                    child: const Text('Open reminder'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open reminder'));
        await tester.pumpAndSettle();
      }

      // 1. Change from 30 min -> On time (0).
      await openSheet();
      await tester.tap(find.byIcon(Icons.notifications_active_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('On time'), findsOneWidget);
      await tester.tap(find.text('On time'));
      await tester.pumpAndSettle();
      expect(find.text('On time'), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final afterOnTime = (await tester.runAsync(
        () => db.watchUpcomingReminders(hId).first,
      ))!.singleWhere((r) => r.id == remId);
      expect(afterOnTime.leadMinutes, 0);

      // 2. Re-open (should show active bell with "On time") and switch to Off (-1).
      await openSheet();
      expect(find.byIcon(Icons.notifications_active_rounded), findsOneWidget);
      expect(find.text('On time'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.notifications_active_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final afterOff = (await tester.runAsync(
        () => db.watchUpcomingReminders(hId).first,
      ))!.singleWhere((r) => r.id == remId);
      expect(afterOff.leadMinutes, -1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AddEventFormSheet remembers last selected notification lead time across new entries and restarts',
    (tester) async {
      late String hId;
      late String petId;
      late String existingRemId;
      final futureDue = DateTime.now().add(const Duration(days: 7));

      await tester.runAsync(() async {
        hId = await db.ensureLocalHousehold();
        petId = await db.addPet(
          householdId: hId,
          name: 'Mochi',
          species: 'dog',
        );
        existingRemId = await db.addReminder(
          householdId: hId,
          petId: petId,
          title: 'Heartworm pill',
          eventType: EventType.medication,
          nextDue: futureDue,
          leadMinutes: 30,
        );
      });

      Future<void> openSheet({
        Key? scopeKey,
        Reminder? existingReminder,
      }) async {
        await tester.pumpWidget(
          ProviderScope(
            key: scopeKey,
            overrides: [appDatabaseProvider.overrideWithValue(db)],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => showAddEventFormSheet(
                      context,
                      type: existingReminder?.eventType ?? EventType.vaccine,
                      initialPetId: petId,
                      initialDate: futureDue,
                      existingReminder: existingReminder,
                    ),
                    child: const Text('Open form'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open form'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
      }

      Future<List<Reminder>> fetchReminders() async {
        return (await tester.runAsync(
          () => db.watchUpcomingReminders(hId).first,
        ))!;
      }

      // 1. New entry defaults to On time; pick 15 min and save.
      final scope1 = UniqueKey();
      await openSheet(scopeKey: scope1);
      expect(find.byIcon(Icons.notifications_active_rounded), findsOneWidget);
      expect(find.text('On time'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.notifications_active_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15 min'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set reminder'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      var prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('last_reminder_lead_minutes'), 15);
      final saved1 = (await fetchReminders())
          .where((r) => r.id != existingRemId)
          .toList();
      expect(saved1.length, 1);
      expect(saved1.first.leadMinutes, 15);

      // 2. Second new entry pre-selects 15 min and saves 15 without tapping bell.
      await openSheet(scopeKey: scope1);
      expect(find.byIcon(Icons.notifications_active_rounded), findsOneWidget);
      expect(find.text('15 min'), findsOneWidget);
      await tester.tap(find.text('Set reminder'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final saved2 = (await fetchReminders())
          .where((r) => r.id != existingRemId && r.id != saved1.first.id)
          .toList();
      expect(saved2.length, 1);
      expect(saved2.first.leadMinutes, 15);

      // 3. Change to Off and save -> persists -1. Fresh ProviderScope loads Off.
      await openSheet(scopeKey: scope1);
      await tester.tap(find.byIcon(Icons.notifications_active_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
      await tester.tap(find.text('Set reminder'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('last_reminder_lead_minutes'), -1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      final scope2 = UniqueKey();
      await openSheet(scopeKey: scope2);
      expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
      await tester.tap(find.text('Set reminder'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final afterRestart = (await fetchReminders())
          .where((r) => r.id != existingRemId)
          .toList();
      expect(afterRestart.where((r) => r.leadMinutes == -1).length, 2);

      // 4. Existing reminder (30 min) keeps 30 min; saving without changing bell keeps saved pref as Off (-1).
      final existingReminder = (await fetchReminders()).singleWhere(
        (r) => r.id == existingRemId,
      );
      await openSheet(scopeKey: scope2, existingReminder: existingReminder);
      expect(find.byIcon(Icons.notifications_active_rounded), findsOneWidget);
      expect(find.text('30 min'), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('last_reminder_lead_minutes'), -1);
      final unchangedExisting = (await fetchReminders()).singleWhere(
        (r) => r.id == existingRemId,
      );
      expect(unchangedExisting.leadMinutes, 30);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}

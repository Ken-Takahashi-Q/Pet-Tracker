import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/database_providers.dart';
import 'package:pet_tracker/features/pets/pets_screen.dart';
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

  test('petsStreamProvider updates synchronously on setOrder without loading gap', () async {
    final hId = await db.ensureLocalHousehold();
    final id1 = await db.addPet(
      householdId: hId,
      name: 'Alpha',
      species: 'dog',
    );
    final id2 = await db.addPet(householdId: hId, name: 'Beta', species: 'cat');

    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    // Wait for localHouseholdIdProvider and _rawPetsStreamProvider to emit.
    await container.read(localHouseholdIdProvider.future);
    final sub = container.listen(petsStreamProvider, (_, _) {});
    addTearDown(sub.close);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(
      container.read(petsStreamProvider).valueOrNull?.map((p) => p.id).toList(),
      [id1, id2],
    );

    final observedStates = <AsyncValue<List<Pet>>>[];
    final watchSub = container.listen<AsyncValue<List<Pet>>>(
      petsStreamProvider,
      (_, next) => observedStates.add(next),
    );
    addTearDown(watchSub.close);

    // Trigger setOrder without awaiting SharedPreferences; reading
    // petsStreamProvider immediately returns the new order with no AsyncLoading
    // gap.
    final future = container.read(petOrderProvider.notifier).setOrder([
      id2,
      id1,
    ]);
    final immediate = container.read(petsStreamProvider);
    expect(immediate.isLoading, isFalse);
    expect(immediate.valueOrNull?.map((p) => p.id).toList(), [id2, id1]);
    expect(observedStates, isNotEmpty);
    expect(observedStates.any((s) => s.isLoading), isFalse);
    await future;
  });

  test('PetOrderNotifier keeps local order in state and prefs when remote write fails and rollback snapshot arrives', () async {
    final controller = StreamController<List<String>?>.broadcast();
    addTearDown(controller.close);

    SharedPreferences.setMockInitialValues({
      'pet_order_household_h1': ['p1', 'p2'],
    });

    final notifier = PetOrderNotifier(
      'h1',
      db,
      remoteOrderStream: () => controller.stream,
      remoteOrderWriter: (_) async => false,
    );
    addTearDown(notifier.dispose);

    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(notifier.state, ['p1', 'p2']);

    await notifier.setOrder(['p2', 'p1']);
    expect(notifier.state, ['p2', 'p1']);

    // Simulate Firestore rollback snapshot emitting old order or null.
    controller.add(['p1', 'p2']);
    controller.add(null);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(notifier.state, ['p2', 'p1']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('pet_order_household_h1'), ['p2', 'p1']);
  });

  test('PetOrderNotifier preserves SharedPreferences order when initial remote snapshot lacks petIds', () async {
    final controller = StreamController<List<String>?>.broadcast();
    addTearDown(controller.close);

    SharedPreferences.setMockInitialValues({
      'pet_order_household_h1': ['p2', 'p1'],
    });

    final pushed = <List<String>>[];
    final notifier = PetOrderNotifier(
      'h1',
      db,
      remoteOrderStream: () => controller.stream,
      remoteOrderWriter: (ids) async {
        pushed.add(ids);
        return true;
      },
    );
    addTearDown(notifier.dispose);

    await Future<void>.delayed(const Duration(milliseconds: 20));
    controller.add(null);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(notifier.state, ['p2', 'p1']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('pet_order_household_h1'), ['p2', 'p1']);
    expect(pushed, [
      ['p2', 'p1'],
    ]);
  });

  test(
    'PetOrderNotifier applies genuine remote order update when no write failed',
    () async {
      final controller = StreamController<List<String>?>.broadcast();
      addTearDown(controller.close);

      final notifier = PetOrderNotifier(
        'h1',
        db,
        remoteOrderStream: () => controller.stream,
        remoteOrderWriter: (_) async => true,
      );
      addTearDown(notifier.dispose);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      controller.add(['p3', 'p1', 'p2']);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(notifier.state, ['p3', 'p1', 'p2']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('pet_order_household_h1'), ['p3', 'p1', 'p2']);
    },
  );

  testWidgets(
    'dragging a pet card on PetsScreen keeps the new order without snapping back',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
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

      expect(
        tester.getTopLeft(find.text('Alpha')).dy,
        lessThan(tester.getTopLeft(find.text('Beta')).dy),
      );

      final dragHandles = find.byIcon(Icons.drag_handle_rounded);
      expect(dragHandles, findsNWidgets(2));

      // Drag the first pet handle down past the second card in smooth finger steps.
      final start = tester.getCenter(dragHandles.first);
      final secondY = tester.getCenter(dragHandles.last).dy;
      final totalDelta = secondY - start.dy;
      final gesture = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 50));
      const steps = 6;
      for (var i = 0; i < steps; i++) {
        await gesture.moveBy(Offset(0, totalDelta / steps));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('Beta')).dy,
        lessThan(tester.getTopLeft(find.text('Alpha')).dy),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}

import 'package:flutter_test/flutter_test.dart';
import 'package:pet_tracker/core/l10n/app_strings.dart';
import 'package:pet_tracker/core/theme/theme_provider.dart';
import 'package:pet_tracker/data/local/app_database.dart';
import 'package:pet_tracker/data/local/tables.dart';
import 'package:pet_tracker/domain/breeds.dart';
import 'package:pet_tracker/domain/meal.dart';
import 'package:pet_tracker/domain/presets.dart';
import 'package:pet_tracker/domain/reminder_schedule.dart';
import 'package:pet_tracker/domain/weight_insights.dart';

void main() {
  test('meal slot follows time of day', () {
    expect(mealSlotFor(DateTime(2027, 1, 1, 7)), MealSlot.breakfast);
    expect(mealSlotFor(DateTime(2027, 1, 1, 12)), MealSlot.lunch);
    expect(mealSlotFor(DateTime(2027, 1, 1, 18)), MealSlot.dinner);
    expect(mealSlotFor(DateTime(2027, 1, 1, 23)), MealSlot.snack);
  });

  test(
    'preset subcategory IDs are unique and separate from localized names',
    () {
      final ids = presets.map((preset) => preset.subcategoryId).toList();
      expect(ids.toSet().length, ids.length);
      expect(presetForSubcategoryId('rabies')?.nameEn, 'Rabies');
      expect(presetForSubcategoryId('rabies')?.nameTh, 'วัคซีนพิษสุนัขบ้า');
    },
  );

  test('search finds presets by keyword', () {
    expect(searchPresets('nails').first.subcategoryId, 'nail_trim');
    expect(searchPresets('shot').length, greaterThan(1));
    expect(searchPresets('').length, presets.length);
  });

  test('AppStrings provides English and Thai translations', () {
    final en = AppStrings.of(AppLanguage.en);
    final th = AppStrings.of(AppLanguage.th);

    expect(en.navToday, 'Today');
    expect(th.navToday, 'วันนี้');
    expect(en.eventTypeLabel(EventType.vaccine), 'Vaccine');
    expect(th.eventTypeLabel(EventType.vaccine), 'วัคซีน');
    expect(en.water, 'Drink water');
    expect(th.water, 'ดื่มน้ำ');
  });

  test('breedsForSpecies and filterBreeds support type-to-find', () {
    expect(breedsForSpecies('dog'), isNotEmpty);
    expect(breedsForSpecies('cat'), isNotEmpty);
    expect(filterBreeds('dog', 'gold'), contains('Golden Retriever'));
    expect(filterBreeds('cat', 'fold'), contains('Scottish Fold'));
    expect(filterBreeds('other', 'anything'), isEmpty);
  });

  test('advanceReminderDate clamps month-end dates using anchorDay', () {
    final jan31 = DateTime(2027, 1, 31, 9, 0);
    final feb = advanceReminderDate(jan31, 1, 'month', anchorDay: 31);
    expect(feb, DateTime(2027, 2, 28, 9, 0));

    final mar = advanceReminderDate(feb, 1, 'month', anchorDay: 31);
    expect(mar, DateTime(2027, 3, 31, 9, 0));

    final leapFeb = advanceReminderDate(
      DateTime(2024, 1, 31, 9, 0),
      1,
      'month',
      anchorDay: 31,
    );
    expect(leapFeb, DateTime(2024, 2, 29, 9, 0));
  });

  test(
    'reminderOccursOnDay projects repeat occurrences and ignores before-start',
    () {
      Reminder makeReminder({
        required DateTime nextDue,
        DateTime? anchor,
        int? repeatEvery,
        String? repeatUnit,
      }) {
        final now = DateTime(2026, 1, 1);
        return Reminder(
          id: 'rem-1',
          householdId: 'hh-1',
          petId: 'pet-1',
          title: 'Heartworm',
          eventType: EventType.medication,
          subtype: null,
          anchor: anchor ?? nextDue,
          repeatEvery: repeatEvery,
          repeatUnit: repeatUnit,
          nextDue: nextDue,
          leadDays: 0,
          status: ReminderStatus.active,
          createdBy: null,
          createdAt: now,
          updatedAt: now,
          deletedAt: null,
        );
      }

      final weekly = makeReminder(
        nextDue: DateTime(2026, 12, 7, 9, 0),
        repeatEvery: 1,
        repeatUnit: 'week',
      );
      expect(reminderOccursOnDay(weekly, DateTime(2026, 12, 6)), isFalse);
      expect(reminderOccursOnDay(weekly, DateTime(2026, 12, 7)), isTrue);
      expect(reminderOccursOnDay(weekly, DateTime(2026, 12, 8)), isFalse);
      expect(reminderOccursOnDay(weekly, DateTime(2026, 12, 14)), isTrue);
      expect(reminderOccursOnDay(weekly, DateTime(2026, 12, 21)), isTrue);

      final monthly31 = makeReminder(
        anchor: DateTime(2027, 1, 31, 9, 0),
        nextDue: DateTime(2027, 1, 31, 9, 0),
        repeatEvery: 1,
        repeatUnit: 'month',
      );
      expect(reminderOccursOnDay(monthly31, DateTime(2027, 2, 28)), isTrue);
      expect(reminderOccursOnDay(monthly31, DateTime(2027, 3, 31)), isTrue);
      expect(reminderOccursOnDay(monthly31, DateTime(2027, 4, 30)), isTrue);

      final oneOff = makeReminder(nextDue: DateTime(2026, 12, 7, 9, 0));
      expect(reminderOccursOnDay(oneOff, DateTime(2026, 12, 7)), isTrue);
      expect(reminderOccursOnDay(oneOff, DateTime(2026, 12, 14)), isFalse);
    },
  );

  group('weight_insights', () {
    Event makeWeightEvent({
      required String id,
      required double kg,
      required DateTime occurredAt,
    }) {
      final now = DateTime(2026, 1, 1);
      return Event(
        id: id,
        householdId: 'hh-1',
        petId: 'pet-1',
        type: EventType.weight,
        subtype: null,
        occurredAt: occurredAt,
        title: 'Weight check',
        note: null,
        value: kg,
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

    test(
      'healthyWeightRangeFor returns species/size ranges and null for unknown',
      () {
        final smallDog = healthyWeightRangeFor(
          species: 'Dog',
          sizeClass: 'small',
        );
        expect(smallDog?.minKg, 2.0);
        expect(smallDog?.maxKg, 10.0);

        final medDog = healthyWeightRangeFor(
          species: 'dog',
          sizeClass: 'medium',
        );
        expect(medDog?.minKg, 10.0);
        expect(medDog?.maxKg, 25.0);

        final largeDog = healthyWeightRangeFor(
          species: 'DOG',
          sizeClass: 'Large',
        );
        expect(largeDog?.minKg, 25.0);
        expect(largeDog?.maxKg, 45.0);

        final cat = healthyWeightRangeFor(species: 'cat');
        expect(cat?.minKg, 3.5);
        expect(cat?.maxKg, 5.5);

        final rabbit = healthyWeightRangeFor(
          species: 'rabbit',
          sizeClass: 'small',
        );
        expect(rabbit?.minKg, 1.0);
        expect(rabbit?.maxKg, 2.0);

        final bird = healthyWeightRangeFor(species: 'bird', sizeClass: 'large');
        expect(bird?.minKg, 0.4);
        expect(bird?.maxKg, 1.2);

        expect(healthyWeightRangeFor(species: 'iguana'), isNull);
      },
    );

    test('filterWeightEvents filters by range and sorts ascending', () {
      final refNow = DateTime(2026, 12, 11);
      final events = [
        makeWeightEvent(
          id: 'w-latest',
          kg: 12.4,
          occurredAt: DateTime(2026, 12, 1),
        ),
        makeWeightEvent(
          id: 'w-old-2y',
          kg: 10.5,
          occurredAt: DateTime(2024, 10, 1),
        ),
        makeWeightEvent(id: 'w-6m', kg: 11.8, occurredAt: DateTime(2026, 6, 1)),
      ];

      final m3 = filterWeightEvents(
        events,
        WeightRangeFilter.threeMonths,
        now: refNow,
      );
      expect(m3.map((e) => e.id).toList(), ['w-latest']);

      final y1 = filterWeightEvents(
        events,
        WeightRangeFilter.oneYear,
        now: refNow,
      );
      expect(y1.map((e) => e.id).toList(), ['w-6m', 'w-latest']);

      final all = filterWeightEvents(
        events,
        WeightRangeFilter.allTime,
        now: refNow,
      );
      expect(all.map((e) => e.id).toList(), ['w-old-2y', 'w-6m', 'w-latest']);
    });

    test('analyzeWeightHistory detects >=10% change in <=30 days only', () {
      // Normal change (<10% within 30 days)
      final normal = analyzeWeightHistory([
        makeWeightEvent(id: '1', kg: 10.0, occurredAt: DateTime(2026, 11, 20)),
        makeWeightEvent(id: '2', kg: 10.5, occurredAt: DateTime(2026, 12, 10)),
      ]);
      expect(normal?.hasRapidChangeAlert, isFalse);
      expect(normal?.deltaFromPreviousKg, closeTo(0.5, 0.001));

      // Rapid gain (>=10% in 20 days)
      final rapidGain = analyzeWeightHistory([
        makeWeightEvent(id: '1', kg: 10.0, occurredAt: DateTime(2026, 11, 20)),
        makeWeightEvent(id: '2', kg: 11.2, occurredAt: DateTime(2026, 12, 10)),
      ]);
      expect(rapidGain?.hasRapidChangeAlert, isTrue);
      expect(rapidGain?.percentChange30Day, closeTo(12.0, 0.01));
      expect(rapidGain?.daysBetween30Day, 20);

      // Rapid loss (>=10% in 15 days)
      final rapidLoss = analyzeWeightHistory([
        makeWeightEvent(id: '1', kg: 10.0, occurredAt: DateTime(2026, 11, 25)),
        makeWeightEvent(id: '2', kg: 8.8, occurredAt: DateTime(2026, 12, 10)),
      ]);
      expect(rapidLoss?.hasRapidChangeAlert, isTrue);
      expect(rapidLoss?.percentChange30Day, closeTo(-12.0, 0.01));

      // Gradual change (>=10% over >30 days should NOT alert)
      final gradual = analyzeWeightHistory([
        makeWeightEvent(id: '1', kg: 10.0, occurredAt: DateTime(2026, 10, 1)),
        makeWeightEvent(id: '2', kg: 12.0, occurredAt: DateTime(2026, 12, 10)),
      ]);
      expect(gradual?.hasRapidChangeAlert, isFalse);
    });
  });

  test(
    'sortedBreedsForSpecies sorts A-Z and ก-ฮ with Mixed and Other last',
    () {
      final enDogs = sortedBreedsForSpecies('dog', isThai: false);
      expect(enDogs.first, 'Akita');
      expect(enDogs[enDogs.length - 2], 'Mixed / Crossbreed');
      expect(enDogs.last, 'Other / Not listed');

      final thDogs = sortedBreedsForSpecies('dog', isThai: true);
      final firstThaiDisplay = breedDisplayName(thDogs.first, isThai: true);
      final golIndex = thDogs.indexOf('Golden Retriever');
      final huskIndex = thDogs.indexOf('Siberian Husky');
      expect(firstThaiDisplay, 'เกรทเดน');
      expect(golIndex, lessThan(huskIndex));
      expect(thDogs[thDogs.length - 2], 'Mixed / Crossbreed');
      expect(thDogs.last, 'Other / Not listed');

      final enCats = sortedBreedsForSpecies('cat', isThai: false);
      expect(enCats.first, 'Abyssinian');
      expect(enCats[enCats.length - 2], 'Mixed');
      expect(enCats.last, 'Other / Not listed');
    },
  );
}

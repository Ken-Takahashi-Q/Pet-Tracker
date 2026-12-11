import 'package:flutter_test/flutter_test.dart';
import 'package:pet_tracker/core/l10n/app_strings.dart';
import 'package:pet_tracker/core/theme/theme_provider.dart';
import 'package:pet_tracker/data/local/tables.dart';
import 'package:pet_tracker/domain/meal.dart';
import 'package:pet_tracker/domain/presets.dart';

void main() {
  test('meal slot follows time of day', () {
    expect(mealSlotFor(DateTime(2027, 1, 1, 7)), MealSlot.breakfast);
    expect(mealSlotFor(DateTime(2027, 1, 1, 12)), MealSlot.lunch);
    expect(mealSlotFor(DateTime(2027, 1, 1, 18)), MealSlot.dinner);
    expect(mealSlotFor(DateTime(2027, 1, 1, 23)), MealSlot.snack);
  });

  test('search finds presets by keyword', () {
    expect(searchPresets('nails').first.subtype, 'nail_trim');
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
}

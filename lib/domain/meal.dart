enum MealSlot {
  breakfast,
  lunch,
  dinner,
  snack;

  String get label => switch (this) {
        MealSlot.breakfast => 'Breakfast',
        MealSlot.lunch => 'Lunch',
        MealSlot.dinner => 'Dinner',
        MealSlot.snack => 'Snack',
      };
}

/// The meal button on Today is named by time of day, so nobody picks a meal.
MealSlot mealSlotFor(DateTime t) {
  final h = t.hour;
  if (h >= 5 && h < 10) return MealSlot.breakfast;
  if (h >= 10 && h < 15) return MealSlot.lunch;
  if (h >= 15 && h < 21) return MealSlot.dinner;
  return MealSlot.snack;
}

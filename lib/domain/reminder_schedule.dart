import '../data/local/app_database.dart';

int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Advances [base] by [every] [unit] ('day', 'week', 'month', 'year'),
/// clamping month-end dates using [anchorDay] when provided so e.g. Jan 31
/// becomes Feb 28/29 and then Mar 31 again.
DateTime advanceReminderDate(
  DateTime base,
  int every,
  String unit, {
  int? anchorDay,
}) {
  switch (unit) {
    case 'day':
      return DateTime(
        base.year,
        base.month,
        base.day + every,
        base.hour,
        base.minute,
      );
    case 'week':
      return DateTime(
        base.year,
        base.month,
        base.day + every * 7,
        base.hour,
        base.minute,
      );
    case 'month':
      final shiftedMonth = DateTime(base.year, base.month + every, 1);
      final maxDay = _daysInMonth(shiftedMonth.year, shiftedMonth.month);
      final desired = anchorDay ?? base.day;
      final clampedDay = desired < 1
          ? 1
          : (desired > maxDay ? maxDay : desired);
      return DateTime(
        shiftedMonth.year,
        shiftedMonth.month,
        clampedDay,
        base.hour,
        base.minute,
      );
    case 'year':
      final targetYear = base.year + every;
      final maxDay = _daysInMonth(targetYear, base.month);
      final desired = anchorDay ?? base.day;
      final clampedDay = desired < 1
          ? 1
          : (desired > maxDay ? maxDay : desired);
      return DateTime(
        targetYear,
        base.month,
        clampedDay,
        base.hour,
        base.minute,
      );
    default:
      return DateTime(
        base.year,
        base.month,
        base.day + every,
        base.hour,
        base.minute,
      );
  }
}

/// Returns whether [reminder] occurs on calendar date [day] (either as its
/// current [Reminder.nextDue] or as a projected future repeat occurrence).
bool reminderOccursOnDay(Reminder reminder, DateTime day) {
  final target = DateTime.utc(day.year, day.month, day.day);
  final start = DateTime.utc(
    reminder.nextDue.year,
    reminder.nextDue.month,
    reminder.nextDue.day,
  );
  if (target == start) return true;
  if (target.isBefore(start)) return false;

  final every = reminder.repeatEvery;
  final unit = reminder.repeatUnit;
  if (every == null || every <= 0 || unit == null) return false;

  switch (unit) {
    case 'day':
      return target.difference(start).inDays % every == 0;
    case 'week':
      return target.difference(start).inDays % (every * 7) == 0;
    case 'month':
      final monthsDiff =
          (target.year - start.year) * 12 + (target.month - start.month);
      if (monthsDiff <= 0 || monthsDiff % every != 0) return false;
      final maxDay = _daysInMonth(target.year, target.month);
      final expectedDay = reminder.anchor.day > maxDay
          ? maxDay
          : reminder.anchor.day;
      return target.day == expectedDay;
    case 'year':
      final yearsDiff = target.year - start.year;
      if (yearsDiff <= 0 ||
          yearsDiff % every != 0 ||
          target.month != start.month) {
        return false;
      }
      final maxDay = _daysInMonth(target.year, target.month);
      final expectedDay = reminder.anchor.day > maxDay
          ? maxDay
          : reminder.anchor.day;
      return target.day == expectedDay;
    default:
      return false;
  }
}

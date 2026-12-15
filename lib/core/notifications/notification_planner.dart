import '../../data/local/app_database.dart';
import '../../data/local/tables.dart';

/// A single concrete local notification occurrence to schedule with the OS.
class ScheduledNotificationItem {
  const ScheduledNotificationItem({
    required this.id,
    required this.reminderId,
    required this.title,
    required this.body,
    required this.scheduledAt,
  });

  final int id;
  final String reminderId;
  final String title;
  final String body;
  final DateTime scheduledAt;
}

/// Builds up to [maxCount] upcoming notification occurrences (default 50, safely
/// under iOS's 64-pending-notification ceiling) sorted chronologically.
List<ScheduledNotificationItem> buildUpcomingNotifications({
  required List<Reminder> reminders,
  required Map<String, String> petNames,
  required DateTime now,
  int maxCount = 50,
}) {
  if (maxCount <= 0) return const [];

  final horizon = now.add(const Duration(days: 365));
  final items = <ScheduledNotificationItem>[];

  for (final reminder in reminders) {
    if (reminder.status != ReminderStatus.active ||
        reminder.deletedAt != null ||
        (reminder.leadMinutes != null && reminder.leadMinutes! < 0)) {
      continue;
    }

    final petName = petNames[reminder.petId] ?? 'Pet';
    final every = reminder.repeatEvery;
    final unit = reminder.repeatUnit;
    final isRepeating = every != null && every > 0 && unit != null;
    final lead = reminderLead(reminder);

    var due = reminder.nextDue;
    var index = 0;

    while (index < maxCount) {
      final leadFireAt = due.subtract(lead);
      final DateTime? fireAt;
      final Duration effectiveLead;
      if (leadFireAt.isAfter(now)) {
        fireAt = leadFireAt;
        effectiveLead = lead;
      } else if (due.isAfter(now)) {
        // Lead window already passed, but the reminder itself is still upcoming:
        // notify at the actual due time instead of dropping it silently.
        fireAt = due;
        effectiveLead = Duration.zero;
      } else {
        fireAt = null;
        effectiveLead = lead;
      }

      if (fireAt != null) {
        if (fireAt.isAfter(horizon)) break;
        items.add(
          ScheduledNotificationItem(
            id: notificationIdFor(reminder.id, index),
            reminderId: reminder.id,
            title: '$petName · ${reminder.title}',
            body: dueBody(effectiveLead),
            scheduledAt: fireAt,
          ),
        );
        index++;
      }

      if (!isRepeating) break;
      final nextDue = advanceReminderDate(due, every, unit);
      if (!nextDue.isAfter(due)) break;
      due = nextDue;
      if (due.subtract(lead).isAfter(horizon) &&
          due.isAfter(horizon)) {
        break;
      }
    }
  }

  items.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  if (items.length <= maxCount) return items;
  return items.sublist(0, maxCount);
}

/// How long before [Reminder.nextDue] to notify: [Reminder.leadMinutes] when
/// set (`>= 0`, where `0` means on time), otherwise [Reminder.leadDays].
Duration reminderLead(Reminder reminder) {
  final minutes = reminder.leadMinutes;
  if (minutes != null && minutes >= 0) return Duration(minutes: minutes);
  return Duration(days: reminder.leadDays);
}

/// Notification body for a notification fired [lead] before the due time.
String dueBody(Duration lead) {
  final minutes = lead.inMinutes;
  if (minutes <= 0) return 'Due today';
  if (minutes < 60) return 'In $minutes minutes';
  if (minutes < 1440) {
    final hours = minutes ~/ 60;
    return 'In $hours ${hours == 1 ? 'hour' : 'hours'}';
  }
  final days = minutes ~/ 1440;
  return 'In $days ${days == 1 ? 'day' : 'days'}';
}

/// Advances [base] by [every] [unit]s (`day`, `week`, `month`, `year`).
DateTime advanceReminderDate(DateTime base, int every, String unit) {
  switch (unit) {
    case 'day':
      return base.add(Duration(days: every));
    case 'week':
      return base.add(Duration(days: every * 7));
    case 'month':
      return DateTime(
        base.year,
        base.month + every,
        base.day,
        base.hour,
        base.minute,
      );
    case 'year':
      return DateTime(
        base.year + every,
        base.month,
        base.day,
        base.hour,
        base.minute,
      );
    default:
      return base.add(Duration(days: every));
  }
}

/// Deterministic positive 31-bit integer notification ID derived from
/// [reminderId] and [occurrenceIndex].
int notificationIdFor(String reminderId, int occurrenceIndex) {
  var hash = 0x811C9DC5;
  for (var i = 0; i < reminderId.length; i++) {
    hash ^= reminderId.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  return ((hash ^ (occurrenceIndex * 31)) & 0x7FFFFFFF);
}

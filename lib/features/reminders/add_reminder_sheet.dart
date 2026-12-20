import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/tables.dart';
import '../../domain/event_display.dart';
import '../events/add_event_form_sheet.dart';

/// Opens the unified Add/Edit form sheet to create or edit a care reminder.
/// Returns the saved reminder UUID.
Future<String?> showAddReminderSheet(
  BuildContext context, {
  String? initialPetId,
  DateTime? initialDate,
  Reminder? existingReminder,
  bool editThisOccurrenceOnly = false,
  DateTime? occurrenceDate,
}) {
  return showAddEventFormSheet(
    context,
    type: existingReminder?.eventType ?? EventType.medication,
    initialPetId: initialPetId,
    initialDate: initialDate,
    existingReminder: existingReminder,
    editThisOccurrenceOnly: editThisOccurrenceOnly,
    occurrenceDate: occurrenceDate,
  );
}

/// Formats the time-of-day portion of [dt] using the active 12/24-hour clock
/// setting (with a 24-hour fallback when no [MaterialLocalizations] exist).
String formatReminderTime(BuildContext context, DateTime dt) {
  final loc = Localizations.of<MaterialLocalizations>(
    context,
    MaterialLocalizations,
  );
  if (loc != null) {
    return loc.formatTimeOfDay(
      TimeOfDay.fromDateTime(dt),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
  }
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// Opens a Liquid Glass detail modal for an upcoming [reminder], with options
/// to Edit, Delete, or Complete it.
Future<void> showReminderDetailSheet(
  BuildContext context, {
  required Reminder reminder,
  required Pet? pet,
  required VoidCallback onEdit,
  required VoidCallback onDelete,
  VoidCallback? onComplete,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (sheetCtx) => Consumer(
      builder: (sheetCtx, ref, _) {
        final theme = Theme.of(sheetCtx);
        final s = ref.watch(stringsProvider);
        final isDark = theme.brightness == Brightness.dark;
        final onSurface = theme.colorScheme.onSurface;
        final subtextColor = theme.colorScheme.onSurfaceVariant;
        final repeatText = s.repeatUnitLabel(reminder.repeatUnit);
        final timeText = formatReminderTime(sheetCtx, reminder.nextDue);
        final dueText =
            '${reminder.nextDue.day} ${s.shortMonthName(reminder.nextDue.month)} ${reminder.nextDue.year} • $timeText';

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: 16,
              sigmaY: 16,
              tileMode: TileMode.clamp,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF221F1C).withValues(alpha: 0.78)
                    : Colors.white.withValues(alpha: 0.72),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(32),
                ),
                border: Border(
                  top: BorderSide(
                    color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.78),
                    width: 1.0,
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: onSurface.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        PetAvatarArt(
                          species: pet?.species ?? 'dog',
                          photoRef: pet?.photoRef,
                          size: 52,
                          borderRadius: 18,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                localizedReminderTitle(reminder, s),
                                style: AppTheme.headingStyle(
                                  fontSize: 22,
                                  color: onSurface,
                                ),
                              ),
                              Text(
                                '${s.eventTypeLabel(reminder.eventType)}${pet != null ? ' • ${pet.name}' : ''}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: subtextColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (onComplete != null)
                          IconButton(
                            onPressed: () {
                              Navigator.of(sheetCtx).pop();
                              onComplete();
                            },
                            icon: const Icon(
                              Icons.check_circle_outline,
                              color: AppColors.secondary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    GlassSurface(
                      borderRadius: 20,
                      enableBlur: false,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _ReminderDetailRow(
                            label: s.dueDateLabel,
                            value: dueText,
                          ),
                          _ReminderDetailRow(
                            label: s.repeatLabel,
                            value: repeatText,
                          ),
                          _ReminderDetailRow(
                            label: s.categoryLabelTitle,
                            value: s.eventTypeLabel(reminder.eventType),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            onPressed: () {
                              Navigator.of(sheetCtx).pop();
                              onDelete();
                            },
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 16,
                              color: AppColors.overdue,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                s.delete,
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  color: AppColors.overdue,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            onPressed: () {
                              Navigator.of(sheetCtx).pop();
                              onEdit();
                            },
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 16,
                              color: onSurface,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                s.edit,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(color: onSurface),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            onPressed: () => Navigator.of(sheetCtx).pop(),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                s.close,
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ReminderDetailRow extends StatelessWidget {
  const _ReminderDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

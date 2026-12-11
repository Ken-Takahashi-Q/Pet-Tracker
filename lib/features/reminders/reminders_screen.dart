import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../domain/event_display.dart';
import '../../domain/reminder_schedule.dart';
import 'add_reminder_sheet.dart';

/// Screen 7: Reminders Calendar view with per-pet colored dots, day list,
/// long-press quick add, and complete/delete actions.
class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  late DateTime _focusedMonth;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + delta, 1);
    });
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _openReminderDetail(Reminder reminder, Pet? pet) {
    showReminderDetailSheet(
      context,
      reminder: reminder,
      pet: pet,
      onComplete: () {
        ref.read(appDatabaseProvider).completeReminder(reminder);
        HapticFeedback.mediumImpact();
      },
      onEdit: () => showAddReminderSheet(
        context,
        existingReminder: reminder,
      ),
      onDelete: () {
        ref.read(appDatabaseProvider).softDeleteReminder(reminder.id);
        HapticFeedback.lightImpact();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final startOnSunday =
        ref.watch(weekStartProvider) == CalendarWeekStart.sunday;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final reminders =
        ref.watch(upcomingRemindersStreamProvider).valueOrNull ??
            const <Reminder>[];

    final petIndexById = <String, int>{
      for (var i = 0; i < pets.length; i++) pets[i].id: i,
    };
    final petNameById = <String, String>{
      for (final p in pets) p.id: p.name,
    };

    final dayReminders = reminders
        .where((r) => reminderOccursOnDay(r, _selectedDay))
        .toList();

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  PressableScale(
                    onTap: () {
                      if (context.canPop()) context.pop();
                    },
                    child: GlassSurface(
                      borderRadius: 22,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Icon(Icons.chevron_left, color: onSurface),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    s.remindersTitle,
                    style: AppTheme.headingStyle(
                      fontSize: 22,
                      color: onSurface,
                    ),
                  ),
                  PressableScale(
                    onTap: () => showAddReminderSheet(
                      context,
                      initialDate: _selectedDay,
                    ),
                    child: GlassSurface(
                      borderRadius: 22,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Icon(Icons.add, color: onSurface),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              GlassSurface(
                borderRadius: 26,
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          onPressed: () => _shiftMonth(-1),
                          icon: Icon(Icons.chevron_left, color: onSurface),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              _monthYearLabel(_focusedMonth),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.headingStyle(
                                fontSize: 18,
                                color: onSurface,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => _shiftMonth(1),
                          icon: Icon(Icons.chevron_right, color: onSurface),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        for (final wd in s.weekdayLabels(startOnSunday))
                          Expanded(
                            child: Center(
                              child: Text(
                                wd,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: subtextColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _MonthGrid(
                      month: _focusedMonth,
                      selectedDay: _selectedDay,
                      startOnSunday: startOnSunday,
                      reminders: reminders,
                      petIndexById: petIndexById,
                      onSelectDay: (d) => setState(() => _selectedDay = d),
                      onLongPressDay: (d) {
                        setState(() => _selectedDay = d);
                        showAddReminderSheet(context, initialDate: d);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _dayHeader(_selectedDay),
                    style: AppTheme.headingStyle(fontSize: 18, color: onSurface),
                  ),
                  TextButton(
                    onPressed: () => showAddReminderSheet(
                      context,
                      initialDate: _selectedDay,
                    ),
                    child: Text(s.addForDay),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (dayReminders.isEmpty)
                GlassSurface(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'No reminders on this day. Long-press any date to schedule one.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: subtextColor,
                    ),
                  ),
                )
              else
                for (final r in dayReminders)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _CalendarReminderRow(
                      reminder: r,
                      pet: pets.where((p) => p.id == r.petId).firstOrNull,
                      petName: petNameById[r.petId] ?? 'Pet',
                      onTap: () => _openReminderDetail(
                        r,
                        pets.where((p) => p.id == r.petId).firstOrNull,
                      ),
                      onComplete: () {
                        ref.read(appDatabaseProvider).completeReminder(r);
                        HapticFeedback.mediumImpact();
                      },
                      onDelete: () {
                        ref.read(appDatabaseProvider).softDeleteReminder(r.id);
                        HapticFeedback.lightImpact();
                      },
                    ),
                  ),
              const SizedBox(height: 16),
              Text(
                s.allUpcoming,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: subtextColor,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              if (reminders.isEmpty)
                GlassSurface(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'No active reminders yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: subtextColor,
                    ),
                  ),
                )
              else
                for (final r in reminders)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _CalendarReminderRow(
                      reminder: r,
                      pet: pets.where((p) => p.id == r.petId).firstOrNull,
                      petName: petNameById[r.petId] ?? 'Pet',
                      showDate: true,
                      onTap: () => _openReminderDetail(
                        r,
                        pets.where((p) => p.id == r.petId).firstOrNull,
                      ),
                      onComplete: () {
                        ref.read(appDatabaseProvider).completeReminder(r);
                        HapticFeedback.mediumImpact();
                      },
                      onDelete: () {
                        ref.read(appDatabaseProvider).softDeleteReminder(r.id);
                        HapticFeedback.lightImpact();
                      },
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  String _monthYearLabel(DateTime month) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[month.month - 1]} ${month.year}';
  }

  String _dayHeader(DateTime day) {
    final now = DateTime.now();
    if (_sameDay(day, now)) return 'Today';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${day.day} ${months[day.month - 1]}';
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selectedDay,
    required this.startOnSunday,
    required this.reminders,
    required this.petIndexById,
    required this.onSelectDay,
    required this.onLongPressDay,
  });

  final DateTime month;
  final DateTime selectedDay;
  final bool startOnSunday;
  final List<Reminder> reminders;
  final Map<String, int> petIndexById;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<DateTime> onLongPressDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks =
        startOnSunday ? (month.weekday % 7) : (month.weekday - 1);
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;
    final today = DateTime.now();

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: totalCells,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: 0.95,
      ),
      itemBuilder: (context, index) {
        final dayNumber = index - leadingBlanks + 1;
        if (dayNumber < 1 || dayNumber > daysInMonth) {
          return const SizedBox.shrink();
        }
        final date = DateTime(month.year, month.month, dayNumber);
        final isSelected = date.year == selectedDay.year &&
            date.month == selectedDay.month &&
            date.day == selectedDay.day;
        final isToday = date.year == today.year &&
            date.month == today.month &&
            date.day == today.day;

        final dayDots = reminders
            .where((r) => reminderOccursOnDay(r, date))
            .map((r) => AppColors.petColorAt(petIndexById[r.petId] ?? 0))
            .toSet()
            .take(3)
            .toList();

        return GestureDetector(
          onTap: () => onSelectDay(date),
          onLongPress: () => onLongPressDay(date),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.peach
                  : (isToday
                      ? Colors.white.withValues(alpha: 0.25)
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(12),
              border: isToday && !isSelected
                  ? Border.all(color: AppColors.peach, width: 1.2)
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$dayNumber',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: isSelected || isToday
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: isSelected
                        ? AppColors.ink
                        : theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                if (dayDots.isNotEmpty)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final c in dayDots)
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c,
                          ),
                        ),
                    ],
                  )
                else
                  const SizedBox(height: 5),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CalendarReminderRow extends ConsumerWidget {
  const _CalendarReminderRow({
    required this.reminder,
    required this.petName,
    required this.onComplete,
    required this.onDelete,
    this.pet,
    this.onTap,
    this.showDate = false,
  });

  final Reminder reminder;
  final String petName;
  final Pet? pet;
  final VoidCallback onComplete;
  final VoidCallback onDelete;
  final VoidCallback? onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final repeatLabel = reminder.repeatEvery != null && reminder.repeatUnit != null
        ? 'Every ${reminder.repeatEvery} ${reminder.repeatUnit}'
        : 'Once';
    final dateText = showDate ? '${_shortDate(reminder.nextDue)} • ' : '';

    return GlassSurface(
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          PressableScale(
            onTap: onComplete,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: AppColors.peach, width: 2.5),
              ),
              child: const Icon(
                Icons.check,
                size: 16,
                color: AppColors.peach,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    localizedReminderTitle(reminder, s),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      PetAvatarArt(
                        species: pet?.species ?? 'dog',
                        photoRef: pet?.photoRef,
                        size: 18,
                        borderRadius: 9,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '$dateText$petName • $repeatLabel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: subtextColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline, size: 18, color: subtextColor),
          ),
        ],
      ),
    );
  }

  String _shortDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }
}

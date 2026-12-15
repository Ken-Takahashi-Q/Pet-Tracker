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
import '../../data/local/tables.dart';
import '../../domain/event_display.dart';
import '../../domain/reminder_schedule.dart';
import '../events/add_event_form_sheet.dart';
import 'add_reminder_sheet.dart';

/// Screen 7: Reminders Calendar view with per-pet colored dots, day list,
/// long-press quick add, and complete/delete actions.
class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  static const int _initialPage = 1200;

  late final DateTime _baseMonth;
  late final PageController _pageController;
  late DateTime _focusedMonth;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _baseMonth = DateTime(now.year, now.month, 1);
    _focusedMonth = _baseMonth;
    _selectedDay = DateTime(now.year, now.month, now.day);
    _pageController = PageController(initialPage: _initialPage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  DateTime _monthForPage(int page) =>
      DateTime(_baseMonth.year, _baseMonth.month + (page - _initialPage), 1);

  void _shiftMonth(int delta) {
    if (_pageController.hasClients) {
      final current = _pageController.page?.round() ?? _initialPage;
      _pageController.animateToPage(
        current + delta,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    } else {
      setState(() {
        _focusedMonth = DateTime(
          _focusedMonth.year,
          _focusedMonth.month + delta,
          1,
        );
      });
    }
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isRepeating(Reminder reminder) =>
      reminder.repeatEvery != null &&
      reminder.repeatEvery! > 0 &&
      reminder.repeatUnit != null;

  Future<_RecurringScope?> _confirmRecurringScope({
    required bool isDelete,
  }) {
    final s = ref.read(stringsProvider);
    return showDialog<_RecurringScope>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(isDelete ? s.recurringDeleteTitle : s.recurringEditTitle),
        content: Text(isDelete ? s.recurringDeleteBody : s.recurringEditBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogCtx).pop(_RecurringScope.thisOnly),
            child: Text(s.thisOccurrenceOnly),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogCtx).pop(_RecurringScope.thisAndFollowing),
            child: Text(s.thisAndFollowing),
          ),
        ],
      ),
    );
  }

  Future<void> _handleEditReminder(
    Reminder reminder, {
    DateTime? occurrenceDate,
  }) async {
    if (_isRepeating(reminder)) {
      final scope = await _confirmRecurringScope(isDelete: false);
      if (scope == null || !mounted) return;
      await showAddEventFormSheet(
        context,
        type: reminder.eventType,
        existingReminder: reminder,
        editThisOccurrenceOnly: scope == _RecurringScope.thisOnly,
        occurrenceDate: occurrenceDate,
      );
      return;
    }
    await showAddEventFormSheet(
      context,
      type: reminder.eventType,
      existingReminder: reminder,
    );
  }

  Future<void> _openAddForDay(DateTime day) async {
    final now = DateTime.now();
    final isToday = _sameDay(day, now);
    final initialDate = isToday
        ? now.add(const Duration(hours: 1))
        : DateTime(day.year, day.month, day.day, 9, 0);
    await showAddEventFormSheet(
      context,
      type: EventType.vetVisit,
      initialDate: initialDate,
    );
  }

  Future<void> _handleDeleteReminder(
    Reminder reminder, {
    DateTime? occurrenceDate,
  }) async {
    if (_isRepeating(reminder)) {
      final scope = await _confirmRecurringScope(isDelete: true);
      if (scope == null || !mounted) return;
      if (scope == _RecurringScope.thisOnly) {
        await ref.read(appDatabaseProvider).skipOccurrenceWithoutEvent(
              reminder,
              occurrenceDate: occurrenceDate,
            );
      } else {
        await ref.read(appDatabaseProvider).softDeleteReminder(reminder.id);
      }
      HapticFeedback.lightImpact();
      return;
    }
    final s = ref.read(stringsProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(s.deleteReminderConfirmTitle),
        content: Text(s.deleteReminderConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.overdue),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(appDatabaseProvider).softDeleteReminder(reminder.id);
    HapticFeedback.lightImpact();
  }

  void _openReminderDetail(
    Reminder reminder,
    Pet? pet, {
    DateTime? occurrenceDate,
  }) {
    showReminderDetailSheet(
      context,
      reminder: reminder,
      pet: pet,
      onComplete: () {
        ref.read(appDatabaseProvider).completeReminder(reminder);
        HapticFeedback.mediumImpact();
      },
      onEdit: () => _handleEditReminder(
        reminder,
        occurrenceDate: occurrenceDate,
      ),
      onDelete: () => _handleDeleteReminder(
        reminder,
        occurrenceDate: occurrenceDate,
      ),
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
                    onTap: () => _openAddForDay(_selectedDay),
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
                              s.monthYearLabel(_focusedMonth),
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
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cellWidth = (constraints.maxWidth - 24) / 7;
                        final cellHeight = cellWidth / 0.95;
                        final calendarHeight = cellHeight * 6 + 20;
                        return SizedBox(
                          height: calendarHeight,
                          child: PageView.builder(
                            controller: _pageController,
                            onPageChanged: (page) {
                              setState(
                                () => _focusedMonth = _monthForPage(page),
                              );
                            },
                            itemBuilder: (context, page) {
                              return _MonthGrid(
                                month: _monthForPage(page),
                                selectedDay: _selectedDay,
                                startOnSunday: startOnSunday,
                                reminders: reminders,
                                petIndexById: petIndexById,
                                onSelectDay: (d) =>
                                    setState(() => _selectedDay = d),
                                onLongPressDay: (d) {
                                  setState(() => _selectedDay = d);
                                  _openAddForDay(d);
                                },
                              );
                            },
                          ),
                        );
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
                    _sameDay(_selectedDay, DateTime.now())
                        ? s.navToday
                        : s.shortDate(_selectedDay),
                    style: AppTheme.headingStyle(fontSize: 18, color: onSurface),
                  ),
                  TextButton(
                    onPressed: () => _openAddForDay(_selectedDay),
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
                    s.noRemindersOnDay,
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
                        occurrenceDate: _selectedDay,
                      ),
                      onComplete: () {
                        ref.read(appDatabaseProvider).completeReminder(r);
                        HapticFeedback.mediumImpact();
                      },
                      onDelete: () => _handleDeleteReminder(
                        r,
                        occurrenceDate: _selectedDay,
                      ),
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
                    s.noActiveRemindersYet,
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
                        occurrenceDate: r.nextDue,
                      ),
                      onComplete: () {
                        ref.read(appDatabaseProvider).completeReminder(r);
                        HapticFeedback.mediumImpact();
                      },
                      onDelete: () => _handleDeleteReminder(
                        r,
                        occurrenceDate: r.nextDue,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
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
    final repeatLabel = s.repeatUnitLabel(reminder.repeatUnit);
    final timeText = formatReminderTime(context, reminder.nextDue);
    final dateText = showDate
        ? '${s.shortDate(reminder.nextDue)} $timeText • '
        : '$timeText • ';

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

}

enum _RecurringScope { thisOnly, thisAndFollowing }

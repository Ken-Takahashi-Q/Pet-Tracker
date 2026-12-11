import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../../domain/meal.dart';
import '../reminders/add_reminder_sheet.dart';
import 'log_weight_sheet.dart';

/// Screen 3: Today (`Main.dc.html`) — pet carousel, one-tap daily care
/// (toggleable Water + increment/decrement Walk/Treats), and reminders.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({
    super.key,
    required this.selectedPetId,
    required this.onAddTask,
  });

  final String? selectedPetId;
  final VoidCallback onAddTask;

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  String? _activePetId;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _selectedDate = _dateOnly(DateTime.now());
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime? _minDateFor(Pet pet, DateTime today) {
    final anchor = pet.adoptionDate ?? pet.birthDate;
    if (anchor == null) return null;
    final day = _dateOnly(anchor);
    return day.isAfter(today) ? today : day;
  }

  DateTime _clampDateForPet(DateTime date, Pet? pet, DateTime today) {
    var clamped = date.isAfter(today) ? today : date;
    if (pet != null) {
      final minDate = _minDateFor(pet, today);
      if (minDate != null && clamped.isBefore(minDate)) {
        clamped = minDate;
      }
    }
    return clamped;
  }

  DateTime _timestampForSelectedDate(DateTime selectedDate) {
    final now = DateTime.now();
    if (selectedDate == _dateOnly(now)) return now;
    return DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      now.hour,
      now.minute,
    );
  }

  void _selectDate(DateTime date, Pet pet) {
    final today = _dateOnly(DateTime.now());
    final clamped = _clampDateForPet(_dateOnly(date), pet, today);
    if (clamped == _selectedDate) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedDate = clamped);
  }

  Future<void> _pickCareDate(Pet pet) async {
    final today = _dateOnly(DateTime.now());
    final minDate = _minDateFor(pet, today);
    final initial = _clampDateForPet(_selectedDate, pet, today);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: minDate ?? DateTime(today.year - 25),
      lastDate: today,
    );
    if (picked != null && mounted) {
      _selectDate(picked, pet);
    }
  }

  Pet? _resolveActivePet(List<Pet> pets) {
    if (pets.isEmpty) return null;
    if (_activePetId != null) {
      final match = pets.where((p) => p.id == _activePetId);
      if (match.isNotEmpty) return match.first;
    }
    if (widget.selectedPetId != null) {
      final match = pets.where((p) => p.id == widget.selectedPetId);
      if (match.isNotEmpty) return match.first;
    }
    return pets.first;
  }

  Future<void> _openCreatePet() async {
    final createdPetId = await context.push<String>(AppRoutes.addPet);
    if (createdPetId != null && mounted) {
      setState(() => _activePetId = createdPetId);
    }
  }

  Future<void> _logQuickEvent({
    required Pet pet,
    required EventType type,
    required String title,
    required DateTime occurredAt,
    String? subtype,
  }) async {
    final db = ref.read(appDatabaseProvider);
    await db.addEvent(
      householdId: pet.householdId,
      petId: pet.id,
      type: type,
      title: title,
      subtype: subtype,
      occurredAt: occurredAt,
    );
    HapticFeedback.mediumImpact();
  }

  Future<void> _decrementLatest(List<Event> matchingEvents) async {
    if (matchingEvents.isEmpty) return;
    await ref
        .read(appDatabaseProvider)
        .softDeleteEvent(matchingEvents.first.id);
    HapticFeedback.lightImpact();
  }

  Future<void> _toggleMealSlot(
    Pet pet,
    MealSlot slot,
    List<Event> slotEvents,
    DateTime occurredAt,
  ) async {
    final db = ref.read(appDatabaseProvider);
    if (slotEvents.isEmpty) {
      await db.addEvent(
        householdId: pet.householdId,
        petId: pet.id,
        type: EventType.meal,
        title: slot.label,
        subtype: slot.name,
        occurredAt: occurredAt,
      );
      HapticFeedback.mediumImpact();
    } else {
      for (final e in slotEvents) {
        await db.softDeleteEvent(e.id);
      }
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _completeReminder(Reminder reminder) async {
    await ref.read(appDatabaseProvider).completeReminder(reminder);
    HapticFeedback.mediumImpact();
  }

  Future<void> _snoozeReminder(Reminder reminder) async {
    final s = ref.read(stringsProvider);
    final now = DateTime.now();
    final tonight = DateTime(now.year, now.month, now.day, 20, 0);
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 9, 0);
    final nextWeek = DateTime(now.year, now.month, now.day + 7, 9, 0);

    final chosen = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final onSurface = theme.colorScheme.onSurface;
        final subtextColor = theme.colorScheme.onSurfaceVariant;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: GlassSurface(
            borderRadius: 28,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.snoozeTitle(reminder.title),
                  style: AppTheme.headingStyle(fontSize: 20, color: onSurface),
                ),
                const SizedBox(height: 8),
                for (final (label, target) in [
                  (s.snooze1Hour, now.add(const Duration(hours: 1))),
                  (
                    s.snoozeTonight,
                    tonight.isAfter(now)
                        ? tonight
                        : now.add(const Duration(hours: 2)),
                  ),
                  (s.snoozeTomorrow, tomorrow),
                  (s.snoozeNextWeek, nextWeek),
                ])
                  ListTile(
                    leading: Icon(Icons.snooze_outlined, color: subtextColor),
                    title: Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    onTap: () => Navigator.of(sheetContext).pop(target),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (chosen == null || !mounted) return;
    await ref.read(appDatabaseProvider).snoozeReminder(reminder.id, chosen);
    HapticFeedback.lightImpact();
  }

  Future<void> _skipReminder(Reminder reminder) async {
    await ref.read(appDatabaseProvider).skipReminder(reminder);
    HapticFeedback.lightImpact();
  }

  void _openReminderDetail(Reminder reminder, Pet? pet) {
    showReminderDetailSheet(
      context,
      reminder: reminder,
      pet: pet,
      onComplete: () => _completeReminder(reminder),
      onEdit: () => showAddReminderSheet(
        context,
        existingReminder: reminder,
      ),
      onDelete: () async {
        await ref.read(appDatabaseProvider).softDeleteReminder(reminder.id);
        HapticFeedback.lightImpact();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final weightUnit = ref.watch(weightUnitProvider);
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final todayEvents =
        ref.watch(todayEventsStreamProvider).valueOrNull ?? const <Event>[];
    final allEvents =
        ref.watch(timelineStreamProvider(null)).valueOrNull ?? todayEvents;
    final reminders =
        ref.watch(upcomingRemindersStreamProvider).valueOrNull ??
        const <Reminder>[];

    final activePet = _resolveActivePet(pets);
    final now = DateTime.now();
    final today = _dateOnly(now);
    final effectiveSelectedDate = _clampDateForPet(_selectedDate, activePet, today);
    final minDateForActive =
        activePet != null ? _minDateFor(activePet, today) : null;

    final filteredReminders = activePet == null
        ? reminders
        : reminders.where((r) => r.petId == activePet.id).toList();

    final subtitle = pets.isEmpty
        ? s.addFirstPetSubtitle
        : filteredReminders.isEmpty
        ? s.everythingLooksGood
        : s.comingUpCountSubtitle(filteredReminders.length);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 112),
      children: [
        FadeSlideIn(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.greeting(now.hour),
                  style: AppTheme.headingStyle(
                    fontSize: 30,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (pets.isEmpty)
          FadeSlideIn(
            delay: const Duration(milliseconds: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: GlassSurface(
                borderRadius: 28,
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const PetAvatarArt(species: 'dog', size: 96),
                    const SizedBox(height: 14),
                    Text(
                      s.meetYourFirstPet,
                      style: AppTheme.headingStyle(
                        fontSize: 22,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.onboardingBlurb,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 18),
                    PressableScale(
                      onTap: _openCreatePet,
                      child: Container(
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(26),
                          gradient: const LinearGradient(
                            colors: [AppColors.ctaStart, AppColors.ctaEnd],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFC86E50)
                                  .withValues(alpha: 0.3),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.add, color: AppColors.ink),
                            const SizedBox(width: 8),
                            Text(
                              s.addYourFirstPet,
                              style: AppTheme.headingStyle(
                                fontSize: 18,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else ...[
          FadeSlideIn(
            delay: const Duration(milliseconds: 50),
            child: SizedBox(
              height: 166,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                itemCount: pets.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  if (index == pets.length) {
                    return PressableScale(
                      onTap: _openCreatePet,
                      child: Container(
                        width: 80,
                        height: 150,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: AppColors.peach,
                            width: 2.5,
                          ),
                          color: Colors.white.withValues(alpha: 0.3),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '+',
                          style: AppTheme.headingStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFFC0583A),
                          ),
                        ),
                      ),
                    );
                  }

                  final pet = pets[index];
                  final isSelected = activePet?.id == pet.id;
                  final tilt = index.isEven ? -0.035 : 0.035;
                  return _PetCarouselCard(
                    pet: pet,
                    isSelected: isSelected,
                    tiltRadians: tilt,
                    statusLabel: _petStatusLabel(s, pet, todayEvents),
                    onTap: () => setState(() => _activePetId = pet.id),
                  );
                },
              ),
            ),
          ),
          if (activePet != null)
            FadeSlideIn(
              delay: const Duration(milliseconds: 100),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                child: _TodayCareCard(
                  s: s,
                  weightUnit: weightUnit,
                  pets: pets,
                  activePet: activePet,
                  today: today,
                  minDate: minDateForActive,
                  selectedDate: effectiveSelectedDate,
                  allEvents: allEvents,
                  onSelectPet: (id) => setState(() => _activePetId = id),
                  onSelectDate: (d) => _selectDate(d, activePet),
                  onTapDate: () => _pickCareDate(activePet),
                  onToggleMealSlot: (slot, slotEvents) => _toggleMealSlot(
                    activePet,
                    slot,
                    slotEvents,
                    _timestampForSelectedDate(effectiveSelectedDate),
                  ),
                  onAddSnack: () => _logQuickEvent(
                    pet: activePet,
                    type: EventType.meal,
                    title: MealSlot.snack.label,
                    subtype: MealSlot.snack.name,
                    occurredAt: _timestampForSelectedDate(effectiveSelectedDate),
                  ),
                  onAddWater: () => _logQuickEvent(
                    pet: activePet,
                    type: EventType.water,
                    title: 'Drink water',
                    occurredAt: _timestampForSelectedDate(effectiveSelectedDate),
                  ),
                  onDecrementEvent: _decrementLatest,
                  onOpenWeightSheet: (lastWeightKg) async {
                    await showLogWeightSheet(
                      context,
                      pet: activePet,
                      lastWeightKg: lastWeightKg,
                      occurredAt:
                          _timestampForSelectedDate(effectiveSelectedDate),
                    );
                  },
                ),
              ),
            ),
          FadeSlideIn(
            delay: const Duration(milliseconds: 150),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.comingUp,
                        style: AppTheme.headingStyle(
                          fontSize: 18,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PressableScale(
                            onTap: () => context.push(AppRoutes.reminders),
                            child: GlassSurface(
                              borderRadius: 14,
                              padding: const EdgeInsets.all(8),
                              child: Icon(
                                Icons.calendar_month_outlined,
                                size: 18,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          PressableScale(
                            onTap: () => showAddReminderSheet(
                              context,
                              initialPetId: activePet?.id,
                            ),
                            child: GlassSurface(
                              borderRadius: 14,
                              padding: const EdgeInsets.all(8),
                              child: Icon(
                                Icons.add,
                                size: 18,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (filteredReminders.isEmpty)
                    GlassSurface(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_outline,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              s.allCaughtUp,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => showAddReminderSheet(
                              context,
                              initialPetId: activePet?.id,
                            ),
                            child: Text(s.add),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final reminder in filteredReminders.take(5))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Dismissible(
                          key: ValueKey(reminder.id),
                          background: Container(
                            decoration: BoxDecoration(
                              color: AppColors.secondary.withValues(
                                alpha: 0.25,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.skip_next_rounded,
                                  color: AppColors.secondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  s.skip,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          secondaryBackground: Container(
                            decoration: BoxDecoration(
                              color: AppColors.peach.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  s.snooze,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.snooze_outlined,
                                  color: AppColors.ink,
                                ),
                              ],
                            ),
                          ),
                          confirmDismiss: (direction) async {
                            if (direction == DismissDirection.endToStart) {
                              await _snoozeReminder(reminder);
                            } else if (direction ==
                                DismissDirection.startToEnd) {
                              await _skipReminder(reminder);
                            }
                            return false;
                          },
                          child: _ReminderRow(
                            reminder: reminder,
                            petName:
                                pets
                                    .where((p) => p.id == reminder.petId)
                                    .map((p) => p.name)
                                    .firstOrNull ??
                                'Pet',
                            dueLabel: s.relativeDueLabel(reminder.nextDue),
                            isOverdue: reminder.nextDue.isBefore(
                              DateTime(now.year, now.month, now.day),
                            ),
                            onComplete: () => _completeReminder(reminder),
                            onTap: () => _openReminderDetail(
                              reminder,
                              pets
                                  .where((p) => p.id == reminder.petId)
                                  .firstOrNull,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  String _petStatusLabel(AppStrings s, Pet pet, List<Event> todayEvents) {
    final count = todayEvents.where((e) => e.petId == pet.id).length;
    if (count == 0) return s.readyForToday;
    return s.loggedToday(count);
  }
}

class _PetCarouselCard extends StatelessWidget {
  const _PetCarouselCard({
    required this.pet,
    required this.isSelected,
    required this.tiltRadians,
    required this.statusLabel,
    required this.onTap,
  });

  final Pet pet;
  final bool isSelected;
  final double tiltRadians;
  final String statusLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Transform.rotate(
        angle: tiltRadians,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 150,
          height: 150,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: isSelected ? AppColors.peach : Colors.white,
              width: isSelected ? 3 : 2,
            ),
            boxShadow: [
              BoxShadow(
                color: isSelected
                    ? AppColors.peach.withValues(alpha: 0.45)
                    : const Color(0xFF463C32).withValues(alpha: 0.16),
                blurRadius: isSelected ? 22 : 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(25),
            child: Stack(
              children: [
                Positioned.fill(
                  child: PetAvatarArt(
                    species: pet.species,
                    photoRef: pet.photoRef,
                    size: 150,
                    borderRadius: 0,
                  ),
                ),
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: GlassSurface(
                    borderRadius: 18,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          pet.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.headingStyle(
                            fontSize: 16,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          statusLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TodayCareCard extends ConsumerStatefulWidget {
  const _TodayCareCard({
    required this.s,
    required this.weightUnit,
    required this.pets,
    required this.activePet,
    required this.today,
    required this.minDate,
    required this.selectedDate,
    required this.allEvents,
    required this.onSelectPet,
    required this.onSelectDate,
    required this.onTapDate,
    required this.onToggleMealSlot,
    required this.onAddSnack,
    required this.onAddWater,
    required this.onDecrementEvent,
    required this.onOpenWeightSheet,
  });

  final AppStrings s;
  final String weightUnit;
  final List<Pet> pets;
  final Pet activePet;
  final DateTime today;
  final DateTime? minDate;
  final DateTime selectedDate;
  final List<Event> allEvents;
  final ValueChanged<String> onSelectPet;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onTapDate;
  final void Function(MealSlot slot, List<Event> slotEvents) onToggleMealSlot;
  final VoidCallback onAddSnack;
  final VoidCallback onAddWater;
  final ValueChanged<List<Event>> onDecrementEvent;
  final ValueChanged<double?> onOpenWeightSheet;

  @override
  ConsumerState<_TodayCareCard> createState() => _TodayCareCardState();
}

class _TodayCareCardState extends ConsumerState<_TodayCareCard> {
  late final PageController _pageController;
  bool _syncingPage = false;

  int get _maxDaysAgo {
    final min = widget.minDate;
    if (min == null) return 3650;
    final todayUtc =
        DateTime.utc(widget.today.year, widget.today.month, widget.today.day);
    final minUtc = DateTime.utc(min.year, min.month, min.day);
    return todayUtc.difference(minUtc).inDays.clamp(0, 36500);
  }

  int _daysAgoFor(DateTime date) {
    final todayUtc =
        DateTime.utc(widget.today.year, widget.today.month, widget.today.day);
    final targetUtc = DateTime.utc(date.year, date.month, date.day);
    return todayUtc.difference(targetUtc).inDays.clamp(0, _maxDaysAgo);
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _daysAgoFor(widget.selectedDate));
  }

  @override
  void didUpdateWidget(covariant _TodayCareCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final targetPage = _daysAgoFor(widget.selectedDate);
    if (_pageController.hasClients) {
      final currentPage = _pageController.page?.round() ?? _pageController.initialPage;
      if (currentPage != targetPage) {
        _syncingPage = true;
        if ((currentPage - targetPage).abs() == 1) {
          _pageController
              .animateToPage(
                targetPage,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
              )
              .whenComplete(() => _syncingPage = false);
        } else {
          _pageController.jumpToPage(targetPage);
          _syncingPage = false;
        }
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  List<Event> _mealSlotEvents(List<Event> meals, MealSlot slot) {
    return meals
        .where(
          (e) => e.subtype == slot.name || e.title.toLowerCase() == slot.name,
        )
        .toList();
  }

  String _dateLabel(AppStrings s, DateTime date) {
    final today = DateTime(widget.today.year, widget.today.month, widget.today.day);
    final yesterday = DateTime(widget.today.year, widget.today.month, widget.today.day - 1);
    if (date == today) return s.navToday;
    if (date == yesterday) return s.yesterday;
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

  Widget _buildDayPage(BuildContext context, DateTime pageDate) {
    final theme = Theme.of(context);
    final s = widget.s;
    final activePet = widget.activePet;
    final petEvents = widget.allEvents
        .where(
          (e) =>
              e.petId == activePet.id &&
              e.occurredAt.year == pageDate.year &&
              e.occurredAt.month == pageDate.month &&
              e.occurredAt.day == pageDate.day,
        )
        .toList();
    final mealsToday = petEvents
        .where((e) => e.type == EventType.meal)
        .toList();
    final breakfastEvents = _mealSlotEvents(mealsToday, MealSlot.breakfast);
    final lunchEvents = _mealSlotEvents(mealsToday, MealSlot.lunch);
    final dinnerEvents = _mealSlotEvents(mealsToday, MealSlot.dinner);
    final snackEvents = petEvents
        .where(
          (e) =>
              e.type == EventType.treat ||
              (e.type == EventType.meal &&
                  (e.subtype == MealSlot.snack.name ||
                      e.title.toLowerCase() == MealSlot.snack.name)),
        )
        .toList();
    final waterEvents = petEvents
        .where((e) => e.type == EventType.water)
        .toList();

    final pageEnd = DateTime(
      pageDate.year,
      pageDate.month,
      pageDate.day,
      23,
      59,
      59,
    );
    final latestWeightFromTimeline = widget.allEvents
        .where(
          (e) =>
              e.petId == activePet.id &&
              e.type == EventType.weight &&
              e.value != null &&
              !e.occurredAt.isAfter(pageEnd),
        )
        .firstOrNull;
    final latestWeight =
        latestWeightFromTimeline ??
        ref.watch(latestWeightProvider(activePet.id)).valueOrNull;
    final weightLabel = latestWeight?.value != null
        ? (widget.weightUnit == 'lb'
              ? '${(latestWeight!.value! * 2.20462).toStringAsFixed(1)} lb'
              : '${latestWeight!.value!.toStringAsFixed(1)} kg')
        : '—';

    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.mealsLabel,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _QuickStatTile(
                  label: s.mealSlotLabel(MealSlot.breakfast),
                  value: breakfastEvents.isNotEmpty ? '✓' : '—',
                  isChecked: breakfastEvents.isNotEmpty,
                  onTap: () => widget.onToggleMealSlot(
                    MealSlot.breakfast,
                    breakfastEvents,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickStatTile(
                  label: s.mealSlotLabel(MealSlot.lunch),
                  value: lunchEvents.isNotEmpty ? '✓' : '—',
                  isChecked: lunchEvents.isNotEmpty,
                  onTap: () =>
                      widget.onToggleMealSlot(MealSlot.lunch, lunchEvents),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickStatTile(
                  label: s.mealSlotLabel(MealSlot.dinner),
                  value: dinnerEvents.isNotEmpty ? '✓' : '—',
                  isChecked: dinnerEvents.isNotEmpty,
                  onTap: () =>
                      widget.onToggleMealSlot(MealSlot.dinner, dinnerEvents),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _QuickStatTile(
                  label: s.mealSlotLabel(MealSlot.snack),
                  value: '${snackEvents.length}',
                  count: snackEvents.length,
                  onTap: widget.onAddSnack,
                  onDecrement: snackEvents.isNotEmpty
                      ? () => widget.onDecrementEvent(snackEvents)
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickStatTile(
                  label: s.water,
                  value: '${waterEvents.length}',
                  count: waterEvents.length,
                  onTap: widget.onAddWater,
                  onDecrement: waterEvents.isNotEmpty
                      ? () => widget.onDecrementEvent(waterEvents)
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickStatTile(
                  label: s.weight,
                  value: weightLabel,
                  onTap: () => widget.onOpenWeightSheet(latestWeight?.value),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.s;
    final activePet = widget.activePet;
    final maxDaysAgo = _maxDaysAgo;
    final canGoPrevious = widget.minDate == null ||
        widget.selectedDate.isAfter(widget.minDate!);
    final canGoNext = widget.selectedDate.isBefore(widget.today);

    return GlassSurface(
      borderRadius: 28,
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: canGoPrevious
                      ? () => widget.onSelectDate(
                            DateTime(
                              widget.selectedDate.year,
                              widget.selectedDate.month,
                              widget.selectedDate.day - 1,
                            ),
                          )
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 20,
                      color: canGoPrevious
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.3),
                    ),
                  ),
                ),
                PressableScale(
                  onTap: widget.onTapDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _dateLabel(s, widget.selectedDate),
                          style: AppTheme.headingStyle(
                            fontSize: 18,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: canGoNext
                      ? () => widget.onSelectDate(
                            DateTime(
                              widget.selectedDate.year,
                              widget.selectedDate.month,
                              widget.selectedDate.day + 1,
                            ),
                          )
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: canGoNext
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.3),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Row(
                      children: [
                        for (final pet in widget.pets)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: GestureDetector(
                              onTap: () => widget.onSelectPet(pet.id),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                height: 32,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: pet.id == activePet.id
                                      ? AppColors.peach
                                      : theme.colorScheme.surface.withValues(
                                          alpha: 0.45,
                                        ),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  pet.name,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: pet.id == activePet.id
                                        ? AppColors.ink
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 174,
            child: PageView.builder(
              controller: _pageController,
              physics: const ClampingScrollPhysics(),
              itemCount: maxDaysAgo + 1,
              onPageChanged: (index) {
                if (_syncingPage) return;
                final newDate = DateTime(
                  widget.today.year,
                  widget.today.month,
                  widget.today.day - index,
                );
                widget.onSelectDate(newDate);
              },
              itemBuilder: (context, index) {
                final pageDate = DateTime(
                  widget.today.year,
                  widget.today.month,
                  widget.today.day - index,
                );
                return _buildDayPage(context, pageDate);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickStatTile extends StatelessWidget {
  const _QuickStatTile({
    required this.label,
    required this.value,
    required this.onTap,
    this.count = 0,
    this.isChecked = false,
    this.onDecrement,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final int count;
  final bool isChecked;
  final VoidCallback? onDecrement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showMinus = count > 0 && onDecrement != null;

    return GestureDetector(
      onLongPress: onDecrement,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PressableScale(
            onTap: onTap,
            child: GlassSurface(
              borderRadius: 18,
              color: isChecked
                  ? AppColors.secondary.withValues(alpha: 0.22)
                  : null,
              child: SizedBox(
                height: 62,
                width: double.infinity,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: anim,
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: Text(
                        value,
                        key: ValueKey(value),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.headingStyle(
                          fontSize: 16,
                          color: isChecked
                              ? AppColors.secondary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (showMinus)
            Positioned(
              top: -5,
              right: -4,
              child: PressableScale(
                onTap: onDecrement,
                pressedScale: 0.85,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.peach,
                    border: Border.all(color: Colors.white, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF463C32).withValues(alpha: 0.18),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.remove,
                    size: 13,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReminderRow extends StatelessWidget {
  const _ReminderRow({
    required this.reminder,
    required this.petName,
    required this.dueLabel,
    required this.isOverdue,
    required this.onComplete,
    this.onTap,
  });

  final Reminder reminder;
  final String petName;
  final String dueLabel;
  final bool isOverdue;
  final VoidCallback onComplete;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassSurface(
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          PressableScale(
            onTap: onComplete,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: AppColors.peach, width: 3),
              ),
              child: const Icon(Icons.check, size: 18, color: AppColors.peach),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          reminder.title,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          petName,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    dueLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isOverdue
                          ? AppColors.overdue
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

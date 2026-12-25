import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:math' as math;

import '../../app/routes.dart';
import '../../core/billing/revenuecat_service.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/app_date_picker.dart';
import '../../core/widgets/app_skeleton.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../../domain/event_display.dart';
import '../../domain/meal.dart';
import '../events/add_event_form_sheet.dart';
import '../events/event_detail_sheet.dart';
import '../reminders/add_reminder_sheet.dart';
import 'log_weight_sheet.dart';

/// Candidate quick-log event types that Pro users can pin onto the Today card.
const List<EventType> kAvailableTodayExtraTiles = <EventType>[
  EventType.walk,
  EventType.potty,
  EventType.medication,
  EventType.grooming,
];

final todayExtraTilesProvider =
    StateNotifierProvider<TodayExtraTilesNotifier, List<EventType>>((ref) {
      return TodayExtraTilesNotifier();
    });

class TodayExtraTilesNotifier extends StateNotifier<List<EventType>> {
  TodayExtraTilesNotifier() : super(const <EventType>[]) {
    _load();
  }

  static const String _prefsKey = 'today_extra_tiles_v1';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey);
    if (raw == null || !mounted) return;
    final parsed = <EventType>[];
    for (final name in raw) {
      for (final candidate in kAvailableTodayExtraTiles) {
        if (candidate.name == name && !parsed.contains(candidate)) {
          parsed.add(candidate);
        }
      }
    }
    state = List<EventType>.unmodifiable(parsed);
  }

  Future<void> toggle(EventType type) async {
    final next = List<EventType>.from(state);
    if (next.contains(type)) {
      next.remove(type);
    } else {
      next.add(type);
    }
    state = List<EventType>.unmodifiable(next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsKey, [for (final t in next) t.name]);
  }
}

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

/// Returns whether [event] is an unchecked scheduled event for Coming up:
/// still in the future, or originally scheduled ahead of its last save time
/// (`occurredAt > updatedAt + 5s`) so it remains visible as overdue after
/// its time passes until checked off.
bool isPendingScheduledEvent(Event event, DateTime now) {
  if (event.reminderId != null) return false;
  if (event.occurredAt.isAfter(now)) return true;
  return event.occurredAt.isAfter(
    event.updatedAt.add(const Duration(seconds: 5)),
  );
}

class _TodayScreenState extends ConsumerState<TodayScreen>
    with WidgetsBindingObserver {
  String? _activePetId;
  late DateTime _selectedDate;
  final Set<String> _dismissedAnniversaries = <String>{};
  final Set<String> _dismissedMemorials = <String>{};
  final Map<String, DateTime> _completedUpcomingEventPrevDates =
      <String, DateTime>{};
  final Set<String> _reopenedUpcomingEventIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedDate = _dateOnly(DateTime.now());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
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
    final picked = await showAppDatePicker(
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

  void _openPetProfile(String petId) {
    context.push('/pets/$petId');
  }

  Future<void> _logQuickEvent({
    required Pet pet,
    required EventType type,
    required String title,
    required DateTime occurredAt,
    String? subcategoryId,
  }) async {
    final db = ref.read(appDatabaseProvider);
    await db.addEvent(
      householdId: pet.householdId,
      petId: pet.id,
      type: type,
      title: title,
      subcategoryId: subcategoryId,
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
        subcategoryId: slot.name,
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

  Future<void> _completeUpcomingEvent(Event event) async {
    _reopenedUpcomingEventIds.remove(event.id);
    _completedUpcomingEventPrevDates[event.id] = event.occurredAt;
    await ref
        .read(appDatabaseProvider)
        .setEventGroupOccurredAt(event, DateTime.now());
    HapticFeedback.mediumImpact();
  }

  Future<void> _uncompleteUpcomingEvent(Event event) async {
    final prevDate = _completedUpcomingEventPrevDates.remove(event.id);
    if (prevDate == null) return;
    if (!prevDate.isAfter(DateTime.now())) {
      _reopenedUpcomingEventIds.add(event.id);
    }
    await ref
        .read(appDatabaseProvider)
        .setEventGroupOccurredAt(event, prevDate);
    HapticFeedback.lightImpact();
  }

  void _openReminderDetail(Reminder reminder, Pet? pet) {
    showReminderDetailSheet(
      context,
      reminder: reminder,
      pet: pet,
      onComplete: () => _completeReminder(reminder),
      onEdit: () => showAddEventFormSheet(
        context,
        type: reminder.eventType,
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
    final petsAsync = ref.watch(petsStreamProvider);
    if (petsAsync.isLoading && !petsAsync.hasValue) {
      return const TodayLoadingSkeleton();
    }
    final pets = petsAsync.valueOrNull ?? const <Pet>[];
    final todayEvents =
        ref.watch(todayEventsStreamProvider).valueOrNull ?? const <Event>[];
    final allEvents =
        ref.watch(timelineStreamProvider(null)).valueOrNull ?? todayEvents;
    final reminders =
        ref.watch(upcomingRemindersStreamProvider).valueOrNull ??
        const <Reminder>[];

    final activePets = pets.where((p) => p.passedAwayAt == null).toList();
    final now = DateTime.now();
    final today = _dateOnly(now);
    final recentMemorialPets = pets.where((p) {
      final passed = p.passedAwayAt;
      if (passed == null) return false;
      final diff = today.difference(_dateOnly(passed)).inDays;
      return diff >= 0 && diff <= 7 && !_dismissedMemorials.contains(p.id);
    }).toList();
    final anniversaries = _computeAnniversaries(
      activePets,
      today,
      _dismissedAnniversaries,
    );
    final activePet = _resolveActivePet(activePets);
    final effectiveSelectedDate = _clampDateForPet(
      _selectedDate,
      activePet,
      today,
    );
    final minDateForActive = activePet != null
        ? _minDateFor(activePet, today)
        : null;

    final petById = <String, Pet>{for (final p in pets) p.id: p};
    final futureEventsByGroup = <String, List<Event>>{};
    final upcomingEventEntries = <_ComingUpItem>[];
    for (final event in allEvents) {
      final isPending =
          isPendingScheduledEvent(event, now) ||
          _reopenedUpcomingEventIds.contains(event.id);
      if (!isPending || event.reminderId != null) continue;
      final groupId = event.groupId;
      if (groupId != null) {
        futureEventsByGroup.putIfAbsent(groupId, () => <Event>[]).add(event);
      } else {
        final pet = petById[event.petId];
        upcomingEventEntries.add(
          _ComingUpItem.event(
            event: event,
            pets: [?pet],
            dueAt: event.occurredAt,
          ),
        );
      }
    }
    for (final group in futureEventsByGroup.values) {
      final first = group.first;
      final seenPetIds = <String>{};
      final groupPets = <Pet>[];
      for (final e in group) {
        if (seenPetIds.add(e.petId)) {
          final pet = petById[e.petId];
          if (pet != null) groupPets.add(pet);
        }
      }
      upcomingEventEntries.add(
        _ComingUpItem.event(
          event: first,
          pets: groupPets,
          dueAt: first.occurredAt,
        ),
      );
    }

    final comingUpItems = <_ComingUpItem>[
      for (final reminder in reminders)
        _ComingUpItem.reminder(
          reminder: reminder,
          pets: [?petById[reminder.petId]],
          dueAt: reminder.nextDue,
        ),
      ...upcomingEventEntries,
    ]..sort((a, b) => a.dueAt.compareTo(b.dueAt));

    final horizon30 = now.add(const Duration(days: 30));
    final upcoming30Count = comingUpItems
        .where((item) => !item.dueAt.isAfter(horizon30))
        .length;
    final completedToday = todayEvents
        .where(
          (e) =>
              (e.reminderId != null && e.note != 'Skipped') ||
              _completedUpcomingEventPrevDates.containsKey(e.id),
        )
        .toList();

    final todaySpecial = anniversaries
        .where((a) => a.daysUntil == 0)
        .firstOrNull;
    final subtitle = activePets.isEmpty
        ? s.addFirstPetSubtitle
        : todaySpecial != null
        ? s.specialDayFor(todaySpecial.pet.name)
        : upcoming30Count == 0
        ? s.everythingLooksGood
        : s.comingUpCountSubtitle(upcoming30Count);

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
        if (anniversaries.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: _AnniversarySection(
              items: anniversaries,
              s: s,
              onDismiss: (key) =>
                  setState(() => _dismissedAnniversaries.add(key)),
              onLogMilestone: (pet) => showAddEventFormSheet(
                context,
                type: EventType.milestone,
                initialPetId: pet.id,
              ),
              onAddPhoto: (pet) => showAddEventFormSheet(
                context,
                type: EventType.photo,
                initialPetId: pet.id,
              ),
            ),
          ),
        for (final memPet in recentMemorialPets)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: _RememberingBanner(
              pet: memPet,
              s: s,
              onDismiss: () =>
                  setState(() => _dismissedMemorials.add(memPet.id)),
            ),
          ),
        if (activePets.isEmpty)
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
            child: _PetCoverFlow(
              pets: activePets,
              activePetId: activePet?.id,
              onSelect: (id) => setState(() => _activePetId = id),
              onOpenPetProfile: _openPetProfile,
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
                  pets: activePets,
                  activePet: activePet,
                  today: today,
                  minDate: minDateForActive,
                  selectedDate: effectiveSelectedDate,
                  allEvents: allEvents,
                  onSelectPet: (id) => setState(() => _activePetId = id),
                  onOpenPetProfile: _openPetProfile,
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
                    subcategoryId: MealSlot.snack.name,
                    occurredAt: _timestampForSelectedDate(
                      effectiveSelectedDate,
                    ),
                  ),
                  onAddWater: () => _logQuickEvent(
                    pet: activePet,
                    type: EventType.water,
                    title: EventType.water.label,
                    occurredAt: _timestampForSelectedDate(
                      effectiveSelectedDate,
                    ),
                  ),
                  onAddQuickType: (quickType) => _logQuickEvent(
                    pet: activePet,
                    type: quickType,
                    title: quickType.label,
                    occurredAt: _timestampForSelectedDate(
                      effectiveSelectedDate,
                    ),
                  ),
                  onDecrementEvent: _decrementLatest,
                  onOpenWeightSheet: (lastWeightKg) async {
                    await showLogWeightSheet(
                      context,
                      pet: activePet,
                      lastWeightKg: lastWeightKg,
                      occurredAt: _timestampForSelectedDate(
                        effectiveSelectedDate,
                      ),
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
                            onTap: widget.onAddTask,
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
                  if (comingUpItems.isEmpty)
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
                        ],
                      ),
                    )
                  else
                    for (final item in comingUpItems)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: item.reminder != null
                            ? _ComingUpRow(
                                pet: item.pets.firstOrNull,
                                displayTitle: localizedReminderTitle(
                                  item.reminder!,
                                  s,
                                ),
                                petName:
                                    item.pets.map((p) => p.name).firstOrNull ??
                                    'Pet',
                                dueLabel:
                                    '${s.relativeDueLabel(item.reminder!.nextDue, now: now)} • ${formatReminderTime(context, item.reminder!.nextDue)}',
                                isOverdue: item.reminder!.nextDue.isBefore(now),
                                onComplete: () =>
                                    _completeReminder(item.reminder!),
                                onTap: () => _openReminderDetail(
                                  item.reminder!,
                                  item.pets.firstOrNull,
                                ),
                              )
                            : _ComingUpRow(
                                pet: item.pets.firstOrNull,
                                displayTitle: localizedEventTitle(
                                  item.event!,
                                  s,
                                ),
                                petName: item.pets.isEmpty
                                    ? 'Pet'
                                    : item.pets.map((p) => p.name).join(', '),
                                dueLabel:
                                    '${s.relativeDueLabel(item.event!.occurredAt, now: now)} • ${formatReminderTime(context, item.event!.occurredAt)}',
                                isOverdue: item.event!.occurredAt.isBefore(now),
                                onComplete: () =>
                                    _completeUpcomingEvent(item.event!),
                                onTap: () => showEventDetailFlow(
                                  context: context,
                                  ref: ref,
                                  event: item.event!,
                                  petById: petById,
                                  weightUnit: weightUnit,
                                  fallbackPet: item.pets.firstOrNull,
                                ),
                              ),
                      ),
                  if (completedToday.isNotEmpty) ...[
                    for (final done in completedToday)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _CompletedReminderRow(
                          displayTitle: localizedEventTitle(done, s),
                          petName: petById[done.petId]?.name ?? 'Pet',
                          doneLabel: s.completedLabel,
                          onUncomplete: () async {
                            if (_completedUpcomingEventPrevDates.containsKey(
                              done.id,
                            )) {
                              await _uncompleteUpcomingEvent(done);
                            } else {
                              await ref
                                  .read(appDatabaseProvider)
                                  .uncompleteReminderEvent(done);
                              HapticFeedback.lightImpact();
                            }
                          },
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

enum _AnniversaryKind { birthday, gotcha, hundredDays }

class _AnniversaryItem {
  const _AnniversaryItem({
    required this.key,
    required this.pet,
    required this.kind,
    required this.daysUntil,
    required this.targetDate,
    required this.countValue,
    required this.originDate,
  });

  final String key;
  final Pet pet;
  final _AnniversaryKind kind;
  final int daysUntil;
  final DateTime targetDate;
  final int countValue; // years for birthday/gotcha, days for hundredDays
  final DateTime originDate;
}

List<_AnniversaryItem> _computeAnniversaries(
  List<Pet> pets,
  DateTime today,
  Set<String> dismissedKeys,
) {
  final results = <_AnniversaryItem>[];

  DateTime nextAnnual(DateTime origin) {
    var candidate = DateTime(today.year, origin.month, origin.day);
    if (candidate.isBefore(today)) {
      candidate = DateTime(today.year + 1, origin.month, origin.day);
    }
    return candidate;
  }

  for (final pet in pets) {
    if (pet.birthDate != null) {
      final origin = DateTime(
        pet.birthDate!.year,
        pet.birthDate!.month,
        pet.birthDate!.day,
      );
      final target = nextAnnual(origin);
      final diff = target.difference(today).inDays;
      final years = target.year - origin.year;
      if (diff >= 0 && diff <= 7 && years >= 1) {
        final key = 'bday:${pet.id}:${target.year}';
        if (!dismissedKeys.contains(key)) {
          results.add(
            _AnniversaryItem(
              key: key,
              pet: pet,
              kind: _AnniversaryKind.birthday,
              daysUntil: diff,
              targetDate: target,
              countValue: years,
              originDate: origin,
            ),
          );
        }
      }
    }

    if (pet.adoptionDate != null) {
      final origin = DateTime(
        pet.adoptionDate!.year,
        pet.adoptionDate!.month,
        pet.adoptionDate!.day,
      );
      final target = nextAnnual(origin);
      final diff = target.difference(today).inDays;
      final years = target.year - origin.year;
      if (diff >= 0 && diff <= 7 && years >= 1) {
        final key = 'gotcha:${pet.id}:${target.year}';
        if (!dismissedKeys.contains(key)) {
          results.add(
            _AnniversaryItem(
              key: key,
              pet: pet,
              kind: _AnniversaryKind.gotcha,
              daysUntil: diff,
              targetDate: target,
              countValue: years,
              originDate: origin,
            ),
          );
        }
      }
    }

    final anchor = pet.adoptionDate ?? pet.birthDate;
    if (anchor != null) {
      final origin = DateTime(anchor.year, anchor.month, anchor.day);
      final elapsed = today.difference(origin).inDays;
      if (elapsed >= 93) {
        final nextHundred = ((elapsed + 99) ~/ 100) * 100;
        final milestone = nextHundred == 0 ? 100 : nextHundred;
        final diff = milestone - elapsed;
        if (diff >= 0 && diff <= 7) {
          final target = today.add(Duration(days: diff));
          final key = '100d:${pet.id}:$milestone';
          if (!dismissedKeys.contains(key)) {
            results.add(
              _AnniversaryItem(
                key: key,
                pet: pet,
                kind: _AnniversaryKind.hundredDays,
                daysUntil: diff,
                targetDate: target,
                countValue: milestone,
                originDate: origin,
              ),
            );
          }
        }
      }
    }
  }

  results.sort((a, b) => a.daysUntil.compareTo(b.daysUntil));
  return results;
}

class _AnniversarySection extends StatelessWidget {
  const _AnniversarySection({
    required this.items,
    required this.s,
    required this.onDismiss,
    required this.onLogMilestone,
    required this.onAddPhoto,
  });

  final List<_AnniversaryItem> items;
  final AppStrings s;
  final ValueChanged<String> onDismiss;
  final ValueChanged<Pet> onLogMilestone;
  final ValueChanged<Pet> onAddPhoto;

  String _fullDate(DateTime d) =>
      '${d.day} ${s.shortMonthName(d.month)} ${d.year}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    final todayItems = items.where((i) => i.daysUntil == 0).toList();
    final upcomingItems = items.where((i) => i.daysUntil > 0).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in todayItems) ...[
          if (item.kind == _AnniversaryKind.birthday)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.peach.withValues(alpha: isDark ? 0.22 : 0.18),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: AppColors.peach.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.peach,
                            width: 2.2,
                          ),
                        ),
                        child: PetAvatarArt(
                          species: item.pet.species,
                          photoRef: item.pet.photoRef,
                          size: 58,
                          borderRadius: 29,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.anniversaryBirthdayBadge,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.ctaEnd,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.turnsYearsToday(item.pet.name, item.countValue),
                              style: AppTheme.headingStyle(
                                fontSize: 20,
                                color: onSurface,
                              ),
                            ),
                            Text(
                              s.bornOn(_fullDate(item.originDate)),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: subtextColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () => onDismiss(item.key),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: theme.colorScheme.surface.withValues(
                              alpha: 0.75,
                            ),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: PressableScale(
                          onTap: () => onLogMilestone(item.pet),
                          child: Container(
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.ctaEnd,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              s.logMilestoneAction,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: AppColors.ink,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.secondary.withValues(
                  alpha: isDark ? 0.22 : 0.12,
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: AppColors.secondary.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.secondary, width: 2),
                    ),
                    child: PetAvatarArt(
                      species: item.pet.species,
                      photoRef: item.pet.photoRef,
                      size: 48,
                      borderRadius: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.kind == _AnniversaryKind.gotcha
                              ? s.anniversaryGotchaBadge
                              : s.anniversary100DaysBadge,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.secondary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        Text(
                          item.kind == _AnniversaryKind.gotcha
                              ? s.yearsTogetherTitle(
                                  item.pet.name,
                                  item.countValue,
                                )
                              : s.daysTogetherTitle(
                                  item.pet.name,
                                  item.countValue,
                                ),
                          style: AppTheme.headingStyle(
                            fontSize: 17,
                            color: onSurface,
                          ),
                        ),
                        Text(
                          item.kind == _AnniversaryKind.gotcha
                              ? s.adoptedOn(_fullDate(item.originDate))
                              : _fullDate(item.targetDate),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: subtextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => onLogMilestone(item.pet),
                    child: Text(
                      s.addMemoryAction,
                      style: const TextStyle(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
        ],
        if (upcomingItems.isNotEmpty) ...[
          Text(
            s.anniversaryComingUpHeader,
            style: theme.textTheme.labelSmall?.copyWith(
              color: subtextColor,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 6),
          for (final item in upcomingItems)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassSurface(
                borderRadius: 20,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.peach.withValues(
                          alpha: isDark ? 0.28 : 0.25,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '${item.daysUntil}',
                            style: AppTheme.headingStyle(
                              fontSize: 16,
                              color: onSurface,
                            ),
                          ),
                          Text(
                            s.daysUnit,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9,
                              color: subtextColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            switch (item.kind) {
                              _AnniversaryKind.birthday => s.turnsYears(
                                item.pet.name,
                                item.countValue,
                              ),
                              _AnniversaryKind.gotcha => s.yearsTogetherTitle(
                                item.pet.name,
                                item.countValue,
                              ),
                              _AnniversaryKind.hundredDays =>
                                s.daysTogetherTitle(
                                  item.pet.name,
                                  item.countValue,
                                ),
                            },
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                          Text(
                            s.shortDate(item.targetDate),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: subtextColor,
                            ),
                          ),
                        ],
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
}

class _RememberingBanner extends StatelessWidget {
  const _RememberingBanner({
    required this.pet,
    required this.s,
    required this.onDismiss,
  });

  final Pet pet;
  final AppStrings s;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    const accent = Color(0xFF6B6580);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.18 : 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.24)),
      ),
      child: Row(
        children: [
          const Icon(Icons.favorite_border_rounded, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.rememberingPetTitle(pet.name),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
                Text(
                  s.rememberingPetSubtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: subtextColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PetFrame extends StatelessWidget {
  const _PetFrame({
    required this.pet,
    required this.isSelected,
    this.showName = true,
    this.onTapName,
  });

  static const double size = 150;
  static const double captionHeight = 34;

  final Pet pet;
  final bool isSelected;
  final bool showName;
  final VoidCallback? onTapName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: surface,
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
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: showName ? captionHeight : 0,
              child: PetAvatarArt(
                species: pet.species,
                photoRef: pet.photoRef,
                size: size,
                borderRadius: 0,
              ),
            ),
            if (showName)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: captionHeight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTapName,
                  child: Container(
                    color: surface,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      pet.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.headingStyle(
                        fontSize: 16,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PetCoverFlow extends StatefulWidget {
  const _PetCoverFlow({
    required this.pets,
    required this.activePetId,
    required this.onSelect,
    required this.onOpenPetProfile,
  });

  final List<Pet> pets;
  final String? activePetId;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onOpenPetProfile;

  @override
  State<_PetCoverFlow> createState() => _PetCoverFlowState();
}

class _PetCoverFlowState extends State<_PetCoverFlow>
    with SingleTickerProviderStateMixin {
  static const double _step = 112; // distance from center to first neighbor
  static const double _tail = 30; // distance between cards further out
  static const double _cardSize = _PetFrame.size;

  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  late double _pos;
  double _from = 0;
  double _to = 0;
  bool _dragging = false;

  int get _maxIndex => (widget.pets.length - 1).clamp(0, 9999);

  int _indexOf(String? id) {
    final i = widget.pets.indexWhere((p) => p.id == id);
    return i < 0 ? 0 : i;
  }

  @override
  void initState() {
    super.initState();
    _pos = _indexOf(widget.activePetId).toDouble();
    _to = _pos;
    _ctrl.addListener(() {
      setState(() {
        _pos =
            _from + (_to - _from) * Curves.easeOutCubic.transform(_ctrl.value);
      });
    });
  }

  @override
  void didUpdateWidget(covariant _PetCoverFlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pos > _maxIndex) _pos = _maxIndex.toDouble();
    if (_dragging) return;
    final idx = _indexOf(widget.activePetId);
    if (idx.toDouble() != _to) {
      _animateTo(idx, notify: false); // selection changed from outside (chips)
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _animateTo(int index, {bool notify = true}) {
    final target = index.clamp(0, _maxIndex);
    _from = _pos;
    _to = target.toDouble();
    _ctrl.forward(from: 0);
    if (notify && widget.pets.isNotEmpty) {
      final id = widget.pets[target].id;
      if (id != widget.activePetId) widget.onSelect(id);
    }
  }

  double _offsetX(double d) {
    final a = d.abs();
    final dist = a <= 1 ? a * _step : _step + (a - 1) * _tail;
    return d.isNegative ? -dist : dist;
  }

  @override
  Widget build(BuildContext context) {
    final pets = widget.pets;
    final n = pets.length;

    return SizedBox(
      height: 166,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          _dragging = true;
          _ctrl.stop();
        },
        onHorizontalDragUpdate: (details) {
          setState(() {
            _pos = (_pos - details.delta.dx / _step).clamp(
              0.0,
              _maxIndex.toDouble(),
            );
          });
        },
        onHorizontalDragEnd: (details) {
          _dragging = false;
          final v = details.primaryVelocity ?? 0;
          final projected = _pos - (v / _step) * 0.2;
          _animateTo(projected.round());
        },
        onHorizontalDragCancel: () {
          _dragging = false;
          _animateTo(_pos.round());
        },
        child: ClipRect(
          clipper: const _HorizontalClipper(),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final centerX = constraints.maxWidth / 2;

              // Farthest cards first so the centered card paints on top.
              final order = List<int>.generate(n, (i) => i)
                ..sort((a, b) => (b - _pos).abs().compareTo((a - _pos).abs()));

              return Stack(
                clipBehavior: Clip.none,
                children: [for (final i in order) _buildCard(i, centerX)],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCard(int i, double centerX) {
    final pet = widget.pets[i];
    final d = i - _pos;
    final a = d.abs();
    final scale = (1 - 0.1 * a).clamp(0.7, 1.0);
    final tilt = (d * 0.05).clamp(-0.1, 0.1);
    final dy = (a < 2 ? a : 2.0) * 6;
    final isSelected = i == _pos.round();
    return Positioned(
      key: ValueKey(pet.id),
      left: centerX - _cardSize / 2 + _offsetX(d),
      top: 8 + dy,
      child: GestureDetector(
        onTap: () => _animateTo(i),
        child: RepaintBoundary(
          child: Transform.rotate(
            angle: tilt,
            alignment: Alignment.bottomCenter,
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.bottomCenter,
              child: _PetFrame(
                pet: pet,
                isSelected: isSelected,
                onTapName: isSelected
                    ? () => widget.onOpenPetProfile(pet.id)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 3+ pets: selected pet in front with its name on the frame; every other pet
/// peeks out behind as a sliver. Tap a sliver to bring that pet forward.
class _PetStack extends StatefulWidget {
  const _PetStack({
    required this.pets,
    required this.activePetId,
    required this.onSelect,
  });

  final List<Pet> pets;
  final String? activePetId;
  final ValueChanged<String> onSelect;

  @override
  State<_PetStack> createState() => _PetStackState();
}

class _PetStackState extends State<_PetStack> {
  static const double _maxStep = 100;
  static const double _spreadStep = _PetFrame.size + 12; // same gap as old list
  static const double _swipeVelocity = 200;
  static const Duration _anim = Duration(milliseconds: 260);

  final ScrollController _scroll = ScrollController();
  bool _spread = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _setSpread(bool value) {
    if (_spread == value) return;
    setState(() => _spread = value);
    if (!value && _scroll.hasClients) {
      _scroll.animateTo(0, duration: _anim, curve: Curves.easeOutCubic);
    }
  }

  void _onFrameTap(String id) {
    widget.onSelect(id);
    if (_spread) _setSpread(false);
  }

  @override
  Widget build(BuildContext context) {
    final pets = widget.pets;
    final n = pets.length;
    final activeIndex = pets.indexWhere((p) => p.id == widget.activePetId);
    final start = activeIndex < 0 ? 0 : activeIndex;
    // Stacked: active pet first. Spread: original order, like the old list.
    final ordered = _spread
        ? pets
        : <Pet>[...pets.skip(start), ...pets.take(start)];

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackWidth = constraints.maxWidth - 40;
        final stackStep = n > 1
            ? ((stackWidth - _PetFrame.size) / (n - 1)).clamp(0.0, _maxStep)
            : 0.0;
        final step = _spread ? _spreadStep : stackStep;
        final contentWidth = _PetFrame.size + (n - 1) * step;

        return SizedBox(
          height: 166,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: _spread
                ? null
                : (details) {
                    if ((details.primaryVelocity ?? 0).abs() > _swipeVelocity) {
                      _setSpread(true);
                    }
                  },
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              physics: _spread
                  ? const BouncingScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: AnimatedContainer(
                duration: _anim,
                curve: Curves.easeOutCubic,
                width: contentWidth,
                height: _PetFrame.size,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Back-to-front so index 0 ends up on top when stacked.
                    for (var i = n - 1; i >= 0; i--)
                      AnimatedPositioned(
                        key: ValueKey(ordered[i].id),
                        duration: _anim,
                        curve: Curves.easeOutCubic,
                        left: i * step,
                        top: 0,
                        child: PressableScale(
                          onTap: () => _onFrameTap(ordered[i].id),
                          child: AnimatedRotation(
                            duration: _anim,
                            alignment: Alignment.bottomLeft,
                            turns:
                                _tilt(i, pets.indexOf(ordered[i])) /
                                (2 * math.pi),
                            child: AnimatedScale(
                              duration: _anim,
                              alignment: Alignment.bottomLeft,
                              scale: _spread
                                  ? 1.0
                                  : (1 - i * 0.04).clamp(0.8, 1.0),
                              child: _PetFrame(
                                pet: ordered[i],
                                isSelected: ordered[i].id == widget.activePetId,
                                showName: _spread || i == 0,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  double _tilt(int stackIndex, int originalIndex) {
    if (_spread) return originalIndex.isEven ? -0.035 : 0.035;
    if (stackIndex == 0) return -0.035;
    return stackIndex.isOdd ? 0.04 : -0.02;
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
    required this.onOpenPetProfile,
    required this.onSelectDate,
    required this.onTapDate,
    required this.onToggleMealSlot,
    required this.onAddSnack,
    required this.onAddWater,
    required this.onAddQuickType,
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
  final ValueChanged<String> onOpenPetProfile;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onTapDate;
  final void Function(MealSlot slot, List<Event> slotEvents) onToggleMealSlot;
  final VoidCallback onAddSnack;
  final VoidCallback onAddWater;
  final ValueChanged<EventType> onAddQuickType;
  final ValueChanged<List<Event>> onDecrementEvent;
  final ValueChanged<double?> onOpenWeightSheet;

  @override
  ConsumerState<_TodayCareCard> createState() => _TodayCareCardState();
}

class _HorizontalClipper extends CustomClipper<Rect> {
  const _HorizontalClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -40, size.width, size.height + 60);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}

class _TodayCareCardState extends ConsumerState<_TodayCareCard> {
  late final PageController _pageController;
  bool _syncingPage = false;

  int get _maxDaysAgo {
    final min = widget.minDate;
    if (min == null) return 3650;
    final todayUtc = DateTime.utc(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
    final minUtc = DateTime.utc(min.year, min.month, min.day);
    return todayUtc.difference(minUtc).inDays.clamp(0, 36500);
  }

  int _daysAgoFor(DateTime date) {
    final todayUtc = DateTime.utc(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
    final targetUtc = DateTime.utc(date.year, date.month, date.day);
    return todayUtc.difference(targetUtc).inDays.clamp(0, _maxDaysAgo);
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: _daysAgoFor(widget.selectedDate),
    );
  }

  @override
  void didUpdateWidget(covariant _TodayCareCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final targetPage = _daysAgoFor(widget.selectedDate);
    if (_pageController.hasClients) {
      final currentPage =
          _pageController.page?.round() ?? _pageController.initialPage;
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
          (e) =>
              e.subcategoryId == slot.name ||
              e.title.toLowerCase() == slot.name,
        )
        .toList();
  }

  String _dateLabel(AppStrings s, DateTime date) {
    final today = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
    final yesterday = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day - 1,
    );
    if (date == today) return s.navToday;
    if (date == yesterday) return s.yesterday;
    return s.shortDate(date);
  }

  Widget _buildDayPage(
    BuildContext context,
    DateTime pageDate,
    List<EventType> extraTiles,
  ) {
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
                  (e.subcategoryId == MealSlot.snack.name ||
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
          for (var start = 0; start < extraTiles.length; start += 3) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                for (var col = 0; col < 3; col++) ...[
                  if (col > 0) const SizedBox(width: 8),
                  if (start + col < extraTiles.length)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final tileType = extraTiles[start + col];
                          final matching = petEvents
                              .where((e) => e.type == tileType)
                              .toList();
                          return _QuickStatTile(
                            label: s.eventTypeLabel(tileType),
                            value: '${matching.length}',
                            count: matching.length,
                            onTap: () => widget.onAddQuickType(tileType),
                            onDecrement: matching.isNotEmpty
                                ? () => widget.onDecrementEvent(matching)
                                : null,
                          );
                        },
                      ),
                    )
                  else
                    const Expanded(child: SizedBox.shrink()),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.s;
    final activePet = widget.activePet;
    final isPro = ref.watch(isProProvider);
    final extraTiles = isPro
        ? ref.watch(todayExtraTilesProvider)
        : const <EventType>[];
    final extraRowCount = (extraTiles.length + 2) ~/ 3;
    final gridHeight = 138.0 + extraRowCount * 72.0;
    final maxDaysAgo = _maxDaysAgo;
    final canGoPrevious =
        widget.minDate == null || widget.selectedDate.isAfter(widget.minDate!);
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
                          : theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.3,
                            ),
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
                          : theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.3,
                            ),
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
                              onTap: () => pet.id == activePet.id
                                  ? widget.onOpenPetProfile(pet.id)
                                  : widget.onSelectPet(pet.id),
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
            height: gridHeight,
            child: PageView.builder(
              controller: _pageController,
              reverse: true, // today on the right, older days to the left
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
                return _buildDayPage(context, pageDate, extraTiles);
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

class _ComingUpItem {
  const _ComingUpItem._({
    this.reminder,
    this.event,
    required this.pets,
    required this.dueAt,
  });

  const _ComingUpItem.reminder({
    required Reminder reminder,
    required List<Pet> pets,
    required DateTime dueAt,
  }) : this._(reminder: reminder, pets: pets, dueAt: dueAt);

  const _ComingUpItem.event({
    required Event event,
    required List<Pet> pets,
    required DateTime dueAt,
  }) : this._(event: event, pets: pets, dueAt: dueAt);

  final Reminder? reminder;
  final Event? event;
  final List<Pet> pets;
  final DateTime dueAt;
}

class _ComingUpRow extends StatelessWidget {
  const _ComingUpRow({
    required this.displayTitle,
    required this.petName,
    required this.dueLabel,
    required this.isOverdue,
    required this.onComplete,
    this.pet,
    this.onTap,
  });

  final Pet? pet;
  final String displayTitle;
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
                          displayTitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            if (pet != null) ...[
                              PetAvatarArt(
                                species: pet!.species,
                                photoRef: pet!.photoRef,
                                size: 18,
                                borderRadius: 9,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                petName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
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

class _CompletedReminderRow extends StatelessWidget {
  const _CompletedReminderRow({
    required this.displayTitle,
    required this.petName,
    required this.doneLabel,
    required this.onUncomplete,
  });

  final String displayTitle;
  final String petName;
  final String doneLabel;
  final VoidCallback onUncomplete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.65);
    return Opacity(
      opacity: 0.65,
      child: GlassSurface(
        borderRadius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            PressableScale(
              onTap: onUncomplete,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: muted.withValues(alpha: 0.18),
                  border: Border.all(
                    color: muted.withValues(alpha: 0.45),
                    width: 2,
                  ),
                ),
                child: Icon(Icons.check_rounded, size: 18, color: muted),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayTitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: muted,
                      decoration: TextDecoration.lineThrough,
                      decorationColor: muted,
                    ),
                  ),
                  Text(
                    petName,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ),
            ),
            Text(
              doneLabel,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

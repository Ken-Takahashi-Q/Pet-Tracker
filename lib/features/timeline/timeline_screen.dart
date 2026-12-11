import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../core/widgets/pet_photo_image.dart';
import '../../core/widgets/weight_insights_card.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../../domain/currency.dart';
import '../../domain/event_display.dart';
import '../../domain/presets.dart';
import '../../domain/weight_insights.dart';
import '../events/add_event_form_sheet.dart';

enum _EventDetailAction { edit, delete, close }

enum _TimelineMode {
  important,
  daily,
  weight,
  health,
  money,
  memories,
  records,
}

enum _DailyHeatmapFilter { all, meals, water, snacks }

/// Timeline screen:
/// - Default view shows important events (health, milestones, expenses, records).
/// - Dedicated Daily tab shows meals, water, and snacks as a calendar heatmap.
/// - Dedicated Weight tab plots weight history on a line chart.
class TimelineScreen extends ConsumerStatefulWidget {
  const TimelineScreen({
    super.key,
    required this.selectedPetId,
    required this.onAddEvent,
    this.onSelectPet,
  });

  final String? selectedPetId;
  final VoidCallback onAddEvent;
  final ValueChanged<String?>? onSelectPet;

  @override
  ConsumerState<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends ConsumerState<TimelineScreen> {
  _TimelineMode _mode = _TimelineMode.important;

  Future<void> _openEventDetail(
    Event event,
    Pet? pet,
    String weightUnit,
  ) async {
    final action = await showModalBottomSheet<_EventDetailAction>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (context) => _EventDetailSheet(
        event: event,
        pet: pet,
        weightUnit: weightUnit,
      ),
    );

    if (!mounted || action == null || action == _EventDetailAction.close) {
      return;
    }

    if (action == _EventDetailAction.edit) {
      await showAddEventFormSheet(
        context,
        type: event.type,
        existingEvent: event,
      );
      return;
    }

    await ref.read(appDatabaseProvider).softDeleteEvent(event.id);
    HapticFeedback.mediumImpact();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final weightUnit = ref.watch(weightUnitProvider);
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final events =
        ref.watch(timelineStreamProvider(widget.selectedPetId)).valueOrNull ??
            const <Event>[];

    final petById = {for (final pet in pets) pet.id: pet};
    final selectedPet = widget.selectedPetId != null
        ? petById[widget.selectedPetId]
        : (pets.length == 1 ? pets.first : null);
    final effectiveWeightPet = selectedPet ?? pets.firstOrNull;
    final weightEvents = effectiveWeightPet != null
        ? events.where((e) => e.petId == effectiveWeightPet.id).toList()
        : events;

    final headerTitle = s.storyTitle(selectedPet?.name);
    final headerSubtitle = _buildSubtitle(s, selectedPet, events.length);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 112),
      children: [
        FadeSlideIn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                headerTitle,
                style: AppTheme.headingStyle(
                  fontSize: 30,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                headerSubtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 15,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _CategoryChip(
                label: s.timelineImportant,
                selected: _mode == _TimelineMode.important,
                onTap: () => setState(() => _mode = _TimelineMode.important),
              ),
              const SizedBox(width: 8),
              _CategoryChip(
                label: s.timelineDaily,
                selected: _mode == _TimelineMode.daily,
                onTap: () => setState(() => _mode = _TimelineMode.daily),
              ),
              const SizedBox(width: 8),
              _CategoryChip(
                label: s.timelineWeight,
                selected: _mode == _TimelineMode.weight,
                onTap: () {
                  setState(() => _mode = _TimelineMode.weight);
                  if (widget.selectedPetId == null && pets.isNotEmpty) {
                    widget.onSelectPet?.call(pets.first.id);
                  }
                },
              ),
              for (final (mode, category) in const [
                (_TimelineMode.health, EventCategory.health),
                (_TimelineMode.money, EventCategory.money),
                (_TimelineMode.memories, EventCategory.memories),
                (_TimelineMode.records, EventCategory.records),
              ]) ...[
                const SizedBox(width: 8),
                _CategoryChip(
                  label: s.categoryLabel(category),
                  selected: _mode == mode,
                  onTap: () => setState(() => _mode = mode),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_mode == _TimelineMode.daily)
          _DailyHeatmapSection(
            events: events,
            petById: petById,
            weightUnit: weightUnit,
            onOpenEvent: (event, pet) =>
                _openEventDetail(event, pet, weightUnit),
          )
        else if (_mode == _TimelineMode.weight)
          _WeightTrendSection(
            events: weightEvents,
            selectedPet: effectiveWeightPet,
            petById: petById,
            weightUnit: weightUnit,
            onAddWeight: widget.onAddEvent,
            onOpenEvent: (event, pet) =>
                _openEventDetail(event, pet, weightUnit),
          )
        else
          ..._buildEventFeed(
            context: context,
            s: s,
            allEvents: events,
            petById: petById,
            weightUnit: weightUnit,
          ),
      ],
    );
  }

  List<Widget> _buildEventFeed({
    required BuildContext context,
    required AppStrings s,
    required List<Event> allEvents,
    required Map<String, Pet> petById,
    required String weightUnit,
  }) {
    final theme = Theme.of(context);
    final filtered = allEvents.where((e) {
      return switch (_mode) {
        _TimelineMode.important =>
          e.type.category != EventCategory.dailyCare &&
              e.type != EventType.weight,
        _TimelineMode.health => e.type.category == EventCategory.health,
        _TimelineMode.money => e.type.category == EventCategory.money,
        _TimelineMode.memories => e.type.category == EventCategory.memories,
        _TimelineMode.records => e.type.category == EventCategory.records,
        _TimelineMode.daily || _TimelineMode.weight => false,
      };
    }).toList();

    if (filtered.isEmpty) {
      final isImportant = _mode == _TimelineMode.important;
      return [
        EmptyState(
          icon: Icons.auto_stories_outlined,
          message: allEvents.isEmpty
              ? s.timelineStartsHere
              : (isImportant ? s.noImportantEvents : s.noMatchingMoments),
          actionLabel:
              allEvents.isEmpty || isImportant ? s.addFirstEvent : s.clearFilters,
          onAction: allEvents.isEmpty || isImportant
              ? widget.onAddEvent
              : () => setState(() => _mode = _TimelineMode.important),
        ),
      ];
    }

    final featuredMilestone = _mode == _TimelineMode.important
        ? filtered.where((e) => e.type == EventType.milestone).firstOrNull
        : null;
    final feedEvents = featuredMilestone == null
        ? filtered
        : filtered.where((e) => e.id != featuredMilestone.id).toList();
    final grouped = _groupByMonth(feedEvents);

    return [
      if (featuredMilestone != null) ...[
        FadeSlideIn(
          delay: const Duration(milliseconds: 50),
          child: _MilestoneHeroCard(
            event: featuredMilestone,
            pet: petById[featuredMilestone.petId],
            onTap: () => _openEventDetail(
              featuredMilestone,
              petById[featuredMilestone.petId],
              weightUnit,
            ),
          ),
        ),
        const SizedBox(height: 14),
      ],
      for (final entry in grouped.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text(
            entry.key,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final event in entry.value)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TimelineEventRow(
              event: event,
              pet: petById[event.petId],
              weightUnit: weightUnit,
              onTap: () =>
                  _openEventDetail(event, petById[event.petId], weightUnit),
            ),
          ),
      ],
    ];
  }

  String _buildSubtitle(AppStrings s, Pet? pet, int eventCount) {
    final anchor = pet?.adoptionDate ?? pet?.birthDate;
    if (anchor != null) {
      final days = DateTime.now().difference(anchor).inDays;
      if (days >= 0) {
        return s.daysTogether(days, eventCount);
      }
    }
    if (eventCount == 0) return s.everyMomentInOnePlace;
    return s.momentsCount(eventCount);
  }

  Map<String, List<Event>> _groupByMonth(List<Event> events) {
    const months = [
      'JANUARY',
      'FEBRUARY',
      'MARCH',
      'APRIL',
      'MAY',
      'JUNE',
      'JULY',
      'AUGUST',
      'SEPTEMBER',
      'OCTOBER',
      'NOVEMBER',
      'DECEMBER',
    ];
    final nowYear = DateTime.now().year;
    final map = <String, List<Event>>{};
    for (final e in events) {
      final m = months[e.occurredAt.month - 1];
      final key = e.occurredAt.year == nowYear ? m : '$m ${e.occurredAt.year}';
      map.putIfAbsent(key, () => <Event>[]).add(e);
    }
    return map;
  }
}

class _DailyHeatmapSection extends ConsumerStatefulWidget {
  const _DailyHeatmapSection({
    required this.events,
    required this.petById,
    required this.weightUnit,
    required this.onOpenEvent,
  });

  final List<Event> events;
  final Map<String, Pet> petById;
  final String weightUnit;
  final void Function(Event event, Pet? pet) onOpenEvent;

  @override
  ConsumerState<_DailyHeatmapSection> createState() =>
      _DailyHeatmapSectionState();
}

class _DailyHeatmapSectionState extends ConsumerState<_DailyHeatmapSection> {
  _DailyHeatmapFilter _filter = _DailyHeatmapFilter.all;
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

  bool _matchesDailyFilter(Event e) {
    return switch (_filter) {
      _DailyHeatmapFilter.all =>
        e.type == EventType.meal ||
            e.type == EventType.water ||
            e.type == EventType.treat,
      _DailyHeatmapFilter.meals => e.type == EventType.meal,
      _DailyHeatmapFilter.water => e.type == EventType.water,
      _DailyHeatmapFilter.snacks => e.type == EventType.treat,
    };
  }

  Color _accentForFilter() {
    return switch (_filter) {
      _DailyHeatmapFilter.all => AppColors.secondary,
      _DailyHeatmapFilter.meals => AppColors.peach,
      _DailyHeatmapFilter.water => AppColors.petPalette[2],
      _DailyHeatmapFilter.snacks => AppColors.butter,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final startOnSunday =
        ref.watch(weekStartProvider) == CalendarWeekStart.sunday;
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final accent = _accentForFilter();

    final matching = widget.events.where(_matchesDailyFilter).toList();
    final countsByDay = <DateTime, int>{};
    for (final e in matching) {
      final key = DateTime(e.occurredAt.year, e.occurredAt.month, e.occurredAt.day);
      countsByDay[key] = (countsByDay[key] ?? 0) + 1;
    }

    final daysInMonth =
        DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final leadingBlanks =
        startOnSunday ? (_focusedMonth.weekday % 7) : (_focusedMonth.weekday - 1);
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

    final selectedDayEvents = matching
        .where(
          (e) =>
              e.occurredAt.year == _selectedDay.year &&
              e.occurredAt.month == _selectedDay.month &&
              e.occurredAt.day == _selectedDay.day,
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (f, label) in [
              (_DailyHeatmapFilter.all, s.heatmapAll),
              (_DailyHeatmapFilter.meals, s.heatmapMeals),
              (_DailyHeatmapFilter.water, s.heatmapWater),
              (_DailyHeatmapFilter.snacks, s.heatmapSnacks),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _filter == f,
                selectedColor: accent,
                onSelected: (_) => setState(() => _filter = f),
              ),
          ],
        ),
        const SizedBox(height: 12),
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
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: totalCells,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 5,
                  crossAxisSpacing: 5,
                  childAspectRatio: 0.95,
                ),
                itemBuilder: (context, index) {
                  final dayNumber = index - leadingBlanks + 1;
                  if (dayNumber < 1 || dayNumber > daysInMonth) {
                    return const SizedBox.shrink();
                  }
                  final date = DateTime(
                    _focusedMonth.year,
                    _focusedMonth.month,
                    dayNumber,
                  );
                  final count = countsByDay[date] ?? 0;
                  final isSelected = date == _selectedDay;
                  final fillAlpha = switch (count) {
                    0 => isDark ? 0.06 : 0.22,
                    1 => 0.30,
                    2 => 0.52,
                    3 => 0.74,
                    _ => 0.94,
                  };
                  final cellColor = count == 0
                      ? (isDark ? Colors.white : Colors.white)
                          .withValues(alpha: fillAlpha)
                      : accent.withValues(alpha: fillAlpha);

                  return GestureDetector(
                    onTap: () => setState(() => _selectedDay = date),
                    child: Container(
                      decoration: BoxDecoration(
                        color: cellColor,
                        borderRadius: BorderRadius.circular(10),
                        border: isSelected
                            ? Border.all(
                                color: onSurface,
                                width: 1.6,
                              )
                            : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$dayNumber',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: count > 0 || isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: count >= 3 ? AppColors.ink : onSurface,
                            ),
                          ),
                          if (count > 0)
                            Text(
                              '$count',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: count >= 3
                                    ? AppColors.ink.withValues(alpha: 0.85)
                                    : subtextColor,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    s.heatmapLess,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: subtextColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  for (final alpha in const [0.18, 0.36, 0.62, 0.92])
                    Container(
                      width: 12,
                      height: 12,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: alpha),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  const SizedBox(width: 6),
                  Text(
                    s.heatmapMore,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: subtextColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _shortDate(_selectedDay),
              style: AppTheme.headingStyle(fontSize: 18, color: onSurface),
            ),
            Text(
              s.dayLogsCount(selectedDayEvents.length),
              style: theme.textTheme.labelMedium?.copyWith(
                color: subtextColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (selectedDayEvents.isEmpty)
          GlassSurface(
            borderRadius: 20,
            padding: const EdgeInsets.all(14),
            child: Text(
              s.noDailyLogsYet,
              style: theme.textTheme.bodySmall?.copyWith(color: subtextColor),
            ),
          )
        else
          for (final event in selectedDayEvents)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TimelineEventRow(
                event: event,
                pet: widget.petById[event.petId],
                weightUnit: widget.weightUnit,
                onTap: () =>
                    widget.onOpenEvent(event, widget.petById[event.petId]),
              ),
            ),
      ],
    );
  }
}

class _WeightTrendSection extends StatelessWidget {
  const _WeightTrendSection({
    required this.events,
    required this.selectedPet,
    required this.petById,
    required this.weightUnit,
    required this.onAddWeight,
    required this.onOpenEvent,
  });

  final List<Event> events;
  final Pet? selectedPet;
  final Map<String, Pet> petById;
  final String weightUnit;
  final VoidCallback onAddWeight;
  final void Function(Event event, Pet? pet) onOpenEvent;

  @override
  Widget build(BuildContext context) {
    final weightEventsDesc = events
        .where((e) => e.type == EventType.weight && e.value != null)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeightInsightsCard(
          allEvents: events,
          pet: selectedPet,
          weightUnit: weightUnit,
          onLogWeight: onAddWeight,
          onTapPoint: (event) => onOpenEvent(event, petById[event.petId]),
        ),
        if (weightEventsDesc.isNotEmpty) ...[
          const SizedBox(height: 14),
          for (final event in weightEventsDesc)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TimelineEventRow(
                event: event,
                pet: petById[event.petId],
                weightUnit: weightUnit,
                onTap: () => onOpenEvent(event, petById[event.petId]),
              ),
            ),
        ],
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.peach
              : (isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.white.withValues(alpha: 0.55)),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? AppColors.peach
                : Colors.white.withValues(alpha: isDark ? 0.20 : 0.85),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.ink : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _MilestoneHeroCard extends ConsumerWidget {
  const _MilestoneHeroCard({
    required this.event,
    required this.pet,
    required this.onTap,
  });

  final Event event;
  final Pet? pet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final weightUnit = ref.watch(weightUnitProvider);
    final fallback = FittedBox(
      fit: BoxFit.cover,
      child: PetAvatarArt(
        species: pet?.species ?? 'dog',
        photoRef: pet?.photoRef,
        size: 240,
        borderRadius: 0,
      ),
    );

    return PressableScale(
      onTap: onTap,
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF463C32).withValues(alpha: 0.18),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: Stack(
            children: [
              Positioned.fill(
                child: event.mediaRef != null && event.mediaRef!.isNotEmpty
                    ? buildPetPhotoImage(
                        event.mediaRef!,
                        width: double.infinity,
                        height: 200,
                        fallback: fallback,
                      )
                    : fallback,
              ),
              Positioned(
                left: 14,
                top: 14,
                child: Transform.rotate(
                  angle: -0.05,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.butter,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      s.eventTypeLabel(EventType.milestone),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: GlassSurface(
                  borderRadius: 20,
                  enableBlur: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        localizedEventTitle(
                          event,
                          s,
                          weightUnit: weightUnit,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.headingStyle(
                          fontSize: 20,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        _shortDate(event.occurredAt),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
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
    );
  }
}

class _TimelineEventRow extends ConsumerWidget {
  const _TimelineEventRow({
    required this.event,
    required this.pet,
    required this.weightUnit,
    required this.onTap,
  });

  final Event event;
  final Pet? pet;
  final String weightUnit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final displayTitle = localizedEventTitle(
      event,
      s,
      weightUnit: weightUnit,
    );
    final localizedNote = localizedEventNote(event.note, s);
    final trailingText = _trailingValue(event, weightUnit);
    final subtype = event.subtype?.trim();
    final hasPresetSubtype =
        subtype != null &&
        subtype.isNotEmpty &&
        presets.any((p) => p.subtype == subtype);
    final subtypeLabel = hasPresetSubtype
        ? presetLabelForSubtype(subtype, isThai: s.isThai)
        : null;
    final subtitleParts = <String>[
      _shortDate(event.occurredAt),
      if (subtypeLabel != null &&
          subtypeLabel.toLowerCase() != displayTitle.toLowerCase())
        subtypeLabel,
      if (pet != null) pet!.name,
      if (localizedNote != null && localizedNote.isNotEmpty) localizedNote,
    ];

    final avatarFallback = PetAvatarArt(
      species: pet?.species ?? 'dog',
      photoRef: pet?.photoRef,
      size: 48,
      borderRadius: 16,
    );

    return PressableScale(
      onTap: onTap,
      child: GlassSurface(
        borderRadius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            if (event.mediaRef != null && event.mediaRef!.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: buildPetPhotoImage(
                  event.mediaRef!,
                  width: 48,
                  height: 48,
                  fallback: avatarFallback,
                ),
              )
            else
              avatarFallback,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (trailingText != null) ...[
              const SizedBox(width: 8),
              Text(
                trailingText,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String? _trailingValue(Event e, String unit) {
    if (e.amountMinor != null && e.amountMinor! > 0) {
      return formatThb(e.amountMinor!);
    }
    if (e.value != null && e.type == EventType.weight) {
      return formatWeightValue(e.value!, unit);
    }
    return null;
  }
}

class _EventDetailSheet extends ConsumerWidget {
  const _EventDetailSheet({
    required this.event,
    required this.pet,
    required this.weightUnit,
  });

  final Event event;
  final Pet? pet;
  final String weightUnit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final subtype = event.subtype?.trim();

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: 16,
          sigmaY: 16,
          tileMode: ui.TileMode.clamp,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF221F1C).withValues(alpha: 0.72)
                : Colors.white.withValues(alpha: 0.68),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(32)),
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
                            localizedEventTitle(
                              event,
                              s,
                              weightUnit: weightUnit,
                            ),
                            style: AppTheme.headingStyle(
                              fontSize: 22,
                              color: onSurface,
                            ),
                          ),
                          Text(
                            '${s.eventTypeLabel(event.type)}${pet != null ? ' • ${pet!.name}' : ''}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: subtextColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (event.mediaRef != null && event.mediaRef!.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: buildPetPhotoImage(
                      event.mediaRef!,
                      width: double.infinity,
                      height: 180,
                      fallback: Container(
                        height: 120,
                        color: onSurface.withValues(alpha: 0.08),
                        child: Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: subtextColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                GlassSurface(
                  borderRadius: 20,
                  enableBlur: false,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _DetailLine(
                        s.eventDetailDate,
                        _shortDate(event.occurredAt),
                      ),
                      if (event.value != null)
                        _DetailLine(
                          s.eventDetailWeight,
                          formatWeightValue(event.value!, weightUnit),
                        ),
                      if (event.amountMinor != null)
                        _DetailLine(
                          s.eventDetailAmount,
                          formatThb(event.amountMinor!, showCode: true),
                        ),
                      if (subtype != null && subtype.isNotEmpty)
                        _DetailLine(
                          s.eventDetailSubcategory,
                          presetLabelForSubtype(subtype, isThai: s.isThai),
                        ),
                      if (localizedEventNote(event.note, s) case final note?
                          when note.isNotEmpty)
                        _DetailLine(s.eventDetailNote, note),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context)
                            .pop(_EventDetailAction.delete),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.overdue,
                        ),
                        label: Text(
                          s.delete,
                          style: const TextStyle(color: AppColors.overdue),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context)
                            .pop(_EventDetailAction.edit),
                        icon: Icon(Icons.edit_outlined, color: onSurface),
                        label: Text(
                          s.edit,
                          style: TextStyle(color: onSurface),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context)
                            .pop(_EventDetailAction.close),
                        child: Text(s.close),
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
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine(this.label, this.value);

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
            width: 76,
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
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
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

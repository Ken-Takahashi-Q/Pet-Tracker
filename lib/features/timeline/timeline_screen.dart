import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/app_skeleton.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../core/widgets/pet_photo_image.dart';
import '../../core/widgets/weight_insights_card.dart';
import '../../core/widgets/photo_viewer.dart';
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
  DateTime? _selectedMonth;

  Future<void> _openEventDetail(
    Event event,
    Pet? pet,
    Map<String, Pet> petById,
    String weightUnit,
  ) async {
    var groupPets = <Pet>[?pet];
    if (event.groupId != null) {
      final siblings = await ref
          .read(appDatabaseProvider)
          .eventsInGroup(event.groupId!);
      final resolved = <Pet>[];
      final seen = <String>{};
      for (final e in siblings) {
        if (seen.add(e.petId)) {
          final p = petById[e.petId];
          if (p != null) resolved.add(p);
        }
      }
      if (resolved.isNotEmpty) {
        groupPets = resolved;
      }
    }
    if (!mounted) return;

    final action = await showModalBottomSheet<_EventDetailAction>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (context) => _EventDetailSheet(
        event: event,
        pets: groupPets,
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

    final s = ref.read(stringsProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.deleteEventConfirmTitle),
        content: Text(s.deleteEventConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              s.delete,
              style: const TextStyle(color: AppColors.overdue),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await ref.read(appDatabaseProvider).softDeleteEventGroup(event);
    HapticFeedback.mediumImpact();
  }

  Future<void> _pickFilterMonth(
    AppStrings s,
    List<DateTime> availableMonths,
  ) async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) =>
          _TimelineMonthPickerDialog(s: s, selectedMonth: _selectedMonth),
    );

    if (picked != null && mounted) {
      setState(() => _selectedMonth = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final weightUnit = ref.watch(weightUnitProvider);
    final petsAsync = ref.watch(petsStreamProvider);
    final eventsAsync = ref.watch(timelineStreamProvider(widget.selectedPetId));
    if ((petsAsync.isLoading && !petsAsync.hasValue) ||
        (eventsAsync.isLoading && !eventsAsync.hasValue)) {
      return const ListLoadingSkeleton();
    }
    final pets = petsAsync.valueOrNull ?? const <Pet>[];
    final events = eventsAsync.valueOrNull ?? const <Event>[];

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
                _openEventDetail(event, pet, petById, weightUnit),
          )
        else if (_mode == _TimelineMode.weight)
          _WeightTrendSection(
            events: weightEvents,
            selectedPet: effectiveWeightPet,
            petById: petById,
            weightUnit: weightUnit,
            onAddWeight: widget.onAddEvent,
            onOpenEvent: (event, pet) =>
                _openEventDetail(event, pet, petById, weightUnit),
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
    final modeFiltered = allEvents.where((e) {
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

    final availableMonths = <DateTime>[];
    final seenMonths = <String>{};
    for (final e in modeFiltered) {
      final m = DateTime(e.occurredAt.year, e.occurredAt.month, 1);
      final key = '${m.year}-${m.month}';
      if (seenMonths.add(key)) {
        availableMonths.add(m);
      }
    }

    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month, 1);
    final activeMonth = _selectedMonth;
    final isThisMonthSelected =
        activeMonth != null &&
        activeMonth.year == currentMonth.year &&
        activeMonth.month == currentMonth.month;
    final isCustomMonthSelected = activeMonth != null && !isThisMonthSelected;

    final filtered = activeMonth == null
        ? modeFiltered
        : modeFiltered
              .where(
                (e) =>
                    e.occurredAt.year == activeMonth.year &&
                    e.occurredAt.month == activeMonth.month,
              )
              .toList();

    final monthFilterBar = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        height: 32,
        child: Row(
          children: [
            Expanded(
              child: _CategoryChip(
                label: s.allMonths,
                selected: activeMonth == null,
                selectedColor: AppColors.peach,
                horizontalPadding: 8,
                onTap: () => setState(() => _selectedMonth = null),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CategoryChip(
                label: s.thisMonth,
                selected: isThisMonthSelected,
                selectedColor: AppColors.peach,
                horizontalPadding: 8,
                onTap: () => setState(() => _selectedMonth = currentMonth),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CategoryChip(
                label: isCustomMonthSelected
                    ? '${s.shortMonthName(activeMonth.month)} ${activeMonth.year} ▾'
                    : '${s.selectMonth} ▾',
                selected: isCustomMonthSelected,
                selectedColor: AppColors.peach,
                horizontalPadding: 8,
                onTap: () => _pickFilterMonth(s, availableMonths),
              ),
            ),
          ],
        ),
      ),
    );

    if (filtered.isEmpty) {
      final isImportant = _mode == _TimelineMode.important;
      final hasMonthFilter = activeMonth != null;
      return [
        monthFilterBar,
        EmptyState(
          icon: Icons.auto_stories_outlined,
          message: allEvents.isEmpty
              ? s.timelineStartsHere
              : (isImportant && !hasMonthFilter
                    ? s.noImportantEvents
                    : s.noMatchingMoments),
          actionLabel: allEvents.isEmpty || (isImportant && !hasMonthFilter)
              ? s.addFirstEvent
              : s.clearFilters,
          onAction: allEvents.isEmpty || (isImportant && !hasMonthFilter)
              ? widget.onAddEvent
              : () => setState(() {
                  _mode = _TimelineMode.important;
                  _selectedMonth = null;
                }),
        ),
      ];
    }

    // Collapse events that share the same groupId (multi-pet activities) into
    // a single card showing all participating pets.
    final deduped = <Event>[];
    final repByGroup = <String, Event>{};
    final petsByEventId = <String, List<Pet>>{};
    final seenPetsByEventId = <String, Set<String>>{};
    final totalAmountByEventId = <String, int?>{};

    for (final e in filtered) {
      final gid = e.groupId;
      if (gid == null || gid.isEmpty) {
        deduped.add(e);
        final p = petById[e.petId];
        petsByEventId[e.id] = [?p];
        totalAmountByEventId[e.id] = e.amountMinor;
        continue;
      }

      final rep = repByGroup[gid];
      if (rep == null) {
        repByGroup[gid] = e;
        deduped.add(e);
        final p = petById[e.petId];
        petsByEventId[e.id] = [?p];
        seenPetsByEventId[e.id] = {e.petId};
        totalAmountByEventId[e.id] = e.amountMinor;
      } else {
        final seen = seenPetsByEventId[rep.id]!;
        if (seen.add(e.petId)) {
          final p = petById[e.petId];
          if (p != null) petsByEventId[rep.id]!.add(p);
        }
        if (e.amountMinor != null) {
          totalAmountByEventId[rep.id] =
              (totalAmountByEventId[rep.id] ?? 0) + e.amountMinor!;
        }
      }
    }

    final featuredMilestone = _mode == _TimelineMode.important
        ? deduped.where((e) => e.type == EventType.milestone).firstOrNull
        : null;
    final feedEvents = featuredMilestone == null
        ? deduped
        : deduped.where((e) => e.id != featuredMilestone.id).toList();
    final grouped = _groupByMonth(feedEvents, s);

    return [
      monthFilterBar,
      if (featuredMilestone != null) ...[
        FadeSlideIn(
          delay: const Duration(milliseconds: 50),
          child: _MilestoneHeroCard(
            event: featuredMilestone,
            pets: petsByEventId[featuredMilestone.id] ?? const <Pet>[],
            onTap: () => _openEventDetail(
              featuredMilestone,
              petById[featuredMilestone.petId],
              petById,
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
              pets: petsByEventId[event.id],
              overrideAmountMinor: totalAmountByEventId[event.id],
              weightUnit: weightUnit,
              onTap: () => _openEventDetail(
                event,
                petById[event.petId],
                petById,
                weightUnit,
              ),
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

  Map<String, List<Event>> _groupByMonth(List<Event> events, AppStrings s) {
    final nowYear = DateTime.now().year;
    final map = <String, List<Event>>{};
    for (final e in events) {
      final m = s.isThai
          ? s.monthName(e.occurredAt.month)
          : s.monthName(e.occurredAt.month).toUpperCase();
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
  static const int _initialPage = 1200;

  _DailyHeatmapFilter _filter = _DailyHeatmapFilter.all;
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

  bool _isSnackEvent(Event e) {
    if (e.type == EventType.treat) return true;
    if (e.type == EventType.meal) {
      final sub = e.subcategoryId?.trim().toLowerCase();
      if (sub == 'snack' || sub == 'treat') return true;
      final title = e.title.trim().toLowerCase();
      if (title == 'snack' || title == 'ของว่าง' || title == 'ขนม') return true;
    }
    return false;
  }

  bool _matchesDailyFilter(Event e) {
    return switch (_filter) {
      _DailyHeatmapFilter.all =>
        e.type == EventType.meal ||
            e.type == EventType.water ||
            e.type == EventType.treat,
      _DailyHeatmapFilter.meals =>
        e.type == EventType.meal && !_isSnackEvent(e),
      _DailyHeatmapFilter.water => e.type == EventType.water,
      _DailyHeatmapFilter.snacks => _isSnackEvent(e),
    };
  }

  Color _accentForFilter([_DailyHeatmapFilter? filter]) {
    return switch (filter ?? _filter) {
      _DailyHeatmapFilter.all => AppColors.secondary,
      _DailyHeatmapFilter.meals => AppColors.peach,
      _DailyHeatmapFilter.water => AppColors.petPalette[2],
      _DailyHeatmapFilter.snacks => const Color(0xFFD9A62E),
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
      final key = DateTime(
        e.occurredAt.year,
        e.occurredAt.month,
        e.occurredAt.day,
      );
      countsByDay[key] = (countsByDay[key] ?? 0) + 1;
    }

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
        SizedBox(
          height: 32,
          child: Row(
            children: [
              for (final (index, item) in [
                (_DailyHeatmapFilter.all, s.heatmapAll),
                (_DailyHeatmapFilter.meals, s.heatmapMeals),
                (_DailyHeatmapFilter.water, s.heatmapWater),
                (_DailyHeatmapFilter.snacks, s.heatmapSnacks),
              ].indexed) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(
                  child: _CategoryChip(
                    label: item.$2,
                    selected: _filter == item.$1,
                    selectedColor: item.$1 == _DailyHeatmapFilter.snacks && !isDark
                        ? const Color(0xFFD8B85C)
                        : _accentForFilter(item.$1),
                    horizontalPadding: 8,
                    onTap: () => setState(() => _filter = item.$1),
                  ),
                ),
              ],
            ],
          ),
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
                  final cellWidth = (constraints.maxWidth - 30) / 7;
                  final cellHeight = cellWidth / 0.95;
                  final calendarHeight = cellHeight * 6 + 25;
                  return SizedBox(
                    height: calendarHeight,
                    child: PageView.builder(
                      controller: _pageController,
                      onPageChanged: (page) {
                        setState(() => _focusedMonth = _monthForPage(page));
                      },
                      itemBuilder: (context, page) {
                        final month = _monthForPage(page);
                        final daysInMonth = DateTime(
                          month.year,
                          month.month + 1,
                          0,
                        ).day;
                        final leadingBlanks = startOnSunday
                            ? (month.weekday % 7)
                            : (month.weekday - 1);
                        final totalCells =
                            ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

                        return GridView.builder(
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: totalCells,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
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
                              month.year,
                              month.month,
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
                                ? Colors.white.withValues(alpha: fillAlpha)
                                : accent.withValues(alpha: fillAlpha);

                            return GestureDetector(
                              onTap: () => setState(() => _selectedDay = date),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: cellColor,
                                  borderRadius: BorderRadius.circular(10),
                                  border: isSelected
                                      ? Border.all(color: onSurface, width: 1.6)
                                      : null,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '$dayNumber',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            fontWeight: count > 0 || isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: count >= 3
                                                ? AppColors.ink
                                                : onSurface,
                                          ),
                                    ),
                                    if (count > 0)
                                      Text(
                                        '$count',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                              color: count >= 3
                                                  ? AppColors.ink.withValues(
                                                      alpha: 0.85,
                                                    )
                                                  : subtextColor,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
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
              s.shortDate(_selectedDay),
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
    this.selectedColor,
    this.horizontalPadding = 14,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? selectedColor;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeColor = selectedColor == null
        ? AppColors.peach
        : Color.lerp(selectedColor!, Colors.white, isDark ? 0.42 : 0.22)!;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        decoration: BoxDecoration(
          color: selected
              ? activeColor
              : (isDark
                    ? Colors.white.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.55)),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? (isDark ? activeColor.withValues(alpha: 0.88) : activeColor)
                : Colors.white.withValues(alpha: isDark ? 0.24 : 0.85),
          ),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.ink : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _MilestoneHeroCard extends ConsumerWidget {
  const _MilestoneHeroCard({
    required this.event,
    required this.pets,
    required this.onTap,
  });

  final Event event;
  final List<Pet> pets;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final weightUnit = ref.watch(weightUnitProvider);
    final primaryPet = pets.firstOrNull;
    final petNames = pets.map((p) => p.name).join(', ');
    final fallback = FittedBox(
      fit: BoxFit.cover,
      child: PetAvatarArt(
        species: primaryPet?.species ?? 'dog',
        photoRef: primaryPet?.photoRef,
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
                child: Builder(
                  builder: (context) {
                    final mediaRefs = decodeEventMediaRefs(event.mediaRef);
                    if (mediaRefs.isEmpty) return fallback;
                    return buildPetPhotoImage(
                      mediaRefs.first,
                      width: double.infinity,
                      height: 200,
                      fallback: fallback,
                    );
                  },
                ),
              ),
              if (decodeEventMediaRefs(event.mediaRef).length > 1)
                Positioned(
                  right: 14,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.photo_library_outlined,
                          size: 13,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${decodeEventMediaRefs(event.mediaRef).length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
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
                        localizedEventTitle(event, s, weightUnit: weightUnit),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.headingStyle(
                          fontSize: 20,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Builder(
                        builder: (context) {
                          final note = localizedEventNote(event.note, s);
                          final parts = <String>[
                            s.shortDate(event.occurredAt),
                            if (petNames.isNotEmpty) petNames,
                            if (note != null && note.isNotEmpty) note,
                          ];
                          return Text(
                            parts.join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          );
                        },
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
    this.pets,
    this.overrideAmountMinor,
    required this.weightUnit,
    required this.onTap,
  });

  final Event event;
  final Pet? pet;
  final List<Pet>? pets;
  final int? overrideAmountMinor;
  final String weightUnit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final effectivePets = (pets != null && pets!.isNotEmpty)
        ? pets!
        : <Pet>[?pet];
    final petNames = effectivePets.map((p) => p.name).join(', ');
    final baseTitle = localizedEventTitle(event, s, weightUnit: weightUnit);
    final localizedNote = localizedEventNote(event.note, s);
    final hasNote = localizedNote != null && localizedNote.isNotEmpty;
    final noteInTitle = event.type == EventType.milestone && hasNote;
    final displayTitle = noteInTitle
        ? '$baseTitle · $localizedNote'
        : baseTitle;
    final trailingText = _trailingValue(
      event,
      weightUnit,
      overrideAmountMinor: overrideAmountMinor,
    );
    final subcategoryId = event.subcategoryId?.trim();
    final hasPresetSubtype =
        subcategoryId != null &&
        subcategoryId.isNotEmpty &&
        presets.any((p) => p.subcategoryId == subcategoryId);
    final subtypeLabel = hasPresetSubtype
        ? subcategoryNameForId(subcategoryId, isThai: s.isThai)
        : null;
    final subtitleParts = <String>[
      s.shortDate(event.occurredAt),
      if (subtypeLabel != null &&
          subtypeLabel.toLowerCase() != baseTitle.toLowerCase())
        subtypeLabel,
      if (petNames.isNotEmpty) petNames,
      if (hasNote && !noteInTitle) localizedNote,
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
            Builder(
              builder: (context) {
                final mediaRefs = decodeEventMediaRefs(event.mediaRef);
                if (mediaRefs.isEmpty) return avatarFallback;
                return Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: buildPetPhotoImage(
                        mediaRefs.first,
                        width: 48,
                        height: 48,
                        fallback: avatarFallback,
                      ),
                    ),
                    if (mediaRefs.length > 1)
                      Positioned(
                        right: 2,
                        bottom: 2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '+${mediaRefs.length - 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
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

  String? _trailingValue(Event e, String unit, {int? overrideAmountMinor}) {
    final amount = overrideAmountMinor ?? e.amountMinor;
    if (amount != null && amount > 0) {
      return formatThb(amount);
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
    required this.pets,
    required this.weightUnit,
  });

  final Event event;
  final List<Pet> pets;
  final String weightUnit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final subcategoryId = event.subcategoryId?.trim();
    final primaryPet = pets.firstOrNull;
    final petNames = pets.map((p) => p.name).join(', ');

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
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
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
                    if (pets.length <= 1)
                      PetAvatarArt(
                        species: primaryPet?.species ?? 'dog',
                        photoRef: primaryPet?.photoRef,
                        size: 52,
                        borderRadius: 18,
                      )
                    else
                      SizedBox(
                        width: 52 + (pets.take(4).length - 1) * 18.0,
                        height: 52,
                        child: Stack(
                          children: [
                            for (var i = 0; i < pets.take(4).length; i++)
                              Positioned(
                                left: i * 18.0,
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(19),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF221F1C)
                                          : Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: PetAvatarArt(
                                    species: pets[i].species,
                                    photoRef: pets[i].photoRef,
                                    size: 48,
                                    borderRadius: 16,
                                  ),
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
                            '${s.eventTypeLabel(event.type)}${petNames.isNotEmpty ? ' • $petNames' : ''}',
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
                if (decodeEventMediaRefs(event.mediaRef) case final mediaRefs
                    when mediaRefs.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  if (mediaRefs.length == 1)
                    GestureDetector(
                      onTap: () => showPhotoGalleryViewer(
                        context,
                        mediaRefs,
                        initialIndex: 0,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: buildPetPhotoImage(
                          mediaRefs.first,
                          width: double.infinity,
                          height: 240,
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
                    )
                  else
                    SizedBox(
                      height: 190,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: mediaRefs.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, index) => GestureDetector(
                          onTap: () => showPhotoGalleryViewer(
                            context,
                            mediaRefs,
                            initialIndex: index,
                          ),
                          child: Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: buildPetPhotoImage(
                                  mediaRefs[index],
                                  width: 220,
                                  height: 190,
                                  fallback: Container(
                                    width: 220,
                                    height: 190,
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
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${index + 1}/${mediaRefs.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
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
                        '${s.shortDate(event.occurredAt)} ${event.occurredAt.year}',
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
                      if (subcategoryId != null && subcategoryId.isNotEmpty)
                        _DetailLine(
                          s.eventDetailSubcategory,
                          subcategoryNameForId(subcategoryId, isThai: s.isThai),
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
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            Navigator.of(context)
                                .pop(_EventDetailAction.delete),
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
                            style: const TextStyle(color: AppColors.overdue),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(_EventDetailAction.edit),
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
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(_EventDetailAction.close),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(s.close, maxLines: 1, softWrap: false),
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
  }
}

class _TimelineMonthPickerDialog extends StatefulWidget {
  const _TimelineMonthPickerDialog({
    required this.s,
    required this.selectedMonth,
  });

  final AppStrings s;
  final DateTime? selectedMonth;

  @override
  State<_TimelineMonthPickerDialog> createState() =>
      _TimelineMonthPickerDialogState();
}

class _TimelineMonthPickerDialogState
    extends State<_TimelineMonthPickerDialog> {
  static const int _initialPage = 1000;
  late final int _baseYear;
  late final PageController _pageController;
  late int _displayYear;

  @override
  void initState() {
    super.initState();
    _baseYear = widget.selectedMonth?.year ?? DateTime.now().year;
    _displayYear = _baseYear;
    _pageController = PageController(initialPage: _initialPage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _shiftYear(int delta) {
    final current = _pageController.page?.round() ?? _initialPage;
    _pageController.animateToPage(
      current + delta,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final now = DateTime.now();

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: () => _shiftYear(-1),
            icon: Icon(Icons.chevron_left, color: onSurface),
          ),
          Text(
            '$_displayYear',
            style: AppTheme.headingStyle(fontSize: 20, color: onSurface),
          ),
          IconButton(
            onPressed: () => _shiftYear(1),
            icon: Icon(Icons.chevron_right, color: onSurface),
          ),
        ],
      ),
      content: SizedBox(
        width: 280,
        height: 156,
        child: PageView.builder(
          controller: _pageController,
          onPageChanged: (page) {
            setState(() => _displayYear = _baseYear + (page - _initialPage));
          },
          itemBuilder: (context, page) {
            final year = _baseYear + (page - _initialPage);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 12,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.45,
              ),
              itemBuilder: (context, index) {
                final month = index + 1;
                final isSelected =
                    widget.selectedMonth != null &&
                    widget.selectedMonth!.year == year &&
                    widget.selectedMonth!.month == month;
                final isCurrent = now.year == year && now.month == month;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () =>
                      Navigator.of(context).pop(DateTime(year, month, 1)),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.peach : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: isCurrent && !isSelected
                          ? Border.all(color: AppColors.peach, width: 1.4)
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      widget.s.shortMonthName(month),
                      maxLines: 1,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: isSelected || isCurrent
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSelected ? AppColors.ink : onSurface,
                      ),
                    ),
                  ),
                );
              },
            );
          },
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
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

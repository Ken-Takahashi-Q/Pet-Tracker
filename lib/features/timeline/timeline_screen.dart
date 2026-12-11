import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../events/add_event_form_sheet.dart';

enum _EventDetailAction { edit, delete, close }

/// Screen 4 (`Timeline.dc.html`) & Screen 6 (Event detail + soft delete).
class TimelineScreen extends ConsumerStatefulWidget {
  const TimelineScreen({
    super.key,
    required this.selectedPetId,
    required this.onAddEvent,
  });

  final String? selectedPetId;
  final VoidCallback onAddEvent;

  @override
  ConsumerState<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends ConsumerState<TimelineScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  EventCategory? _categoryFilter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openEventDetail(Event event, Pet? pet) async {
    final action = await showModalBottomSheet<_EventDetailAction>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (context) => _EventDetailSheet(event: event, pet: pet),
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
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final events =
        ref.watch(timelineStreamProvider(widget.selectedPetId)).valueOrNull ??
            const <Event>[];

    final petById = {for (final pet in pets) pet.id: pet};
    final selectedPet = widget.selectedPetId != null
        ? petById[widget.selectedPetId]
        : (pets.length == 1 ? pets.first : null);

    final headerTitle = s.storyTitle(selectedPet?.name);
    final headerSubtitle = _buildSubtitle(s, selectedPet, events.length);

    final q = _query.trim().toLowerCase();
    final filtered = events.where((e) {
      if (_categoryFilter != null && e.type.category != _categoryFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return e.title.toLowerCase().contains(q) ||
          (e.note?.toLowerCase().contains(q) ?? false) ||
          (e.subtype?.toLowerCase().contains(q) ?? false) ||
          e.type.label.toLowerCase().contains(q);
    }).toList();

    final featuredMilestone = q.isEmpty && _categoryFilter == null
        ? filtered
            .where((e) => e.type == EventType.milestone)
            .firstOrNull
        : null;

    final feedEvents = featuredMilestone == null
        ? filtered
        : filtered.where((e) => e.id != featuredMilestone.id).toList();

    final grouped = _groupByMonth(feedEvents);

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
        if (events.isNotEmpty) ...[
          FadeSlideIn(
            delay: const Duration(milliseconds: 40),
            child: GlassSurface(
              borderRadius: 22,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: s.searchTimelineHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _CategoryChip(
                  label: s.categoryAll,
                  selected: _categoryFilter == null,
                  onTap: () => setState(() => _categoryFilter = null),
                ),
                for (final cat in EventCategory.values) ...[
                  const SizedBox(width: 8),
                  _CategoryChip(
                    label: s.categoryLabel(cat),
                    selected: _categoryFilter == cat,
                    onTap: () => setState(() => _categoryFilter = cat),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (filtered.isEmpty)
          EmptyState(
            icon: Icons.auto_stories_outlined,
            message: events.isEmpty
                ? s.timelineStartsHere
                : s.noMatchingMoments,
            actionLabel: events.isEmpty ? s.addFirstEvent : s.clearFilters,
            onAction: events.isEmpty
                ? widget.onAddEvent
                : () {
                    _searchController.clear();
                    setState(() {
                      _query = '';
                      _categoryFilter = null;
                    });
                  },
          )
        else ...[
          if (featuredMilestone != null) ...[
            FadeSlideIn(
              delay: const Duration(milliseconds: 70),
              child: _MilestoneHeroCard(
                event: featuredMilestone,
                pet: petById[featuredMilestone.petId],
                onTap: () => _openEventDetail(
                  featuredMilestone,
                  petById[featuredMilestone.petId],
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
            for (var i = 0; i < entry.value.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _TimelineEventRow(
                  event: entry.value[i],
                  pet: petById[entry.value[i].petId],
                  onTap: () => _openEventDetail(
                    entry.value[i],
                    petById[entry.value[i].petId],
                  ),
                ),
              ),
          ],
        ],
      ],
    );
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

class _MilestoneHeroCard extends StatelessWidget {
  const _MilestoneHeroCard({
    required this.event,
    required this.pet,
    required this.onTap,
  });

  final Event event;
  final Pet? pet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: PetAvatarArt(
                    species: pet?.species ?? 'dog',
                    size: 240,
                    borderRadius: 0,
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
                      'Milestone',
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        event.title,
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

class _TimelineEventRow extends StatelessWidget {
  const _TimelineEventRow({
    required this.event,
    required this.pet,
    required this.onTap,
  });

  final Event event;
  final Pet? pet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trailingText = _trailingValue(event);
    final subtitleParts = <String>[
      _shortDate(event.occurredAt),
      if (pet != null) pet!.name,
      if (event.note != null && event.note!.isNotEmpty) event.note!,
    ];

    return PressableScale(
      onTap: onTap,
      child: GlassSurface(
        borderRadius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            PetAvatarArt(
              species: pet?.species ?? 'dog',
              size: 48,
              borderRadius: 16,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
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

  String? _trailingValue(Event e) {
    if (e.amountMinor != null && e.amountMinor! > 0) {
      final dollars = e.amountMinor! / 100.0;
      return dollars == dollars.roundToDouble()
          ? '\$${dollars.round()}'
          : '\$${dollars.toStringAsFixed(2)}';
    }
    if (e.value != null && e.type == EventType.weight) {
      return '${e.value!.toStringAsFixed(1)} kg';
    }
    return null;
  }
}

class _EventDetailSheet extends StatelessWidget {
  const _EventDetailSheet({
    required this.event,
    required this.pet,
  });

  final Event event;
  final Pet? pet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      const Color(0xFF2B2724).withValues(alpha: 0.92),
                      AppColors.darkBackground.withValues(alpha: 0.95),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.90),
                      AppColors.bgMid.withValues(alpha: 0.94),
                    ],
            ),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: isDark ? 0.22 : 0.90),
                width: 1.2,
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
                      size: 52,
                      borderRadius: 18,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.title,
                            style: AppTheme.headingStyle(
                              fontSize: 22,
                              color: onSurface,
                            ),
                          ),
                          Text(
                            '${event.type.label}${pet != null ? ' • ${pet!.name}' : ''}',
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
                const SizedBox(height: 16),
                GlassSurface(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _DetailLine('Date', _shortDate(event.occurredAt)),
                      if (event.value != null)
                        _DetailLine(
                          'Weight',
                          '${event.value!.toStringAsFixed(1)} kg',
                        ),
                      if (event.amountMinor != null)
                        _DetailLine(
                          'Amount',
                          '\$${(event.amountMinor! / 100.0).toStringAsFixed(2)} ${event.currency ?? 'USD'}',
                        ),
                      if (event.subtype != null && event.subtype!.isNotEmpty)
                        _DetailLine('Detail', event.subtype!),
                      if (event.note != null && event.note!.isNotEmpty)
                        _DetailLine('Note', event.note!),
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
                        label: const Text(
                          'Delete',
                          style: TextStyle(color: AppColors.overdue),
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
                          'Edit',
                          style: TextStyle(color: onSurface),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context)
                            .pop(_EventDetailAction.close),
                        child: const Text('Close'),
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

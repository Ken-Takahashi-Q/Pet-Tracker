import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../events/add_event_form_sheet.dart';
import 'edit_pet_sheet.dart';

enum _ProfileTab { overview, health, records, costs }

/// Screen 9: Pet Profile with Overview, Health, Records, and Costs tabs.
class PetProfileScreen extends ConsumerStatefulWidget {
  const PetProfileScreen({
    super.key,
    required this.petId,
  });

  final String petId;

  @override
  ConsumerState<PetProfileScreen> createState() => _PetProfileScreenState();
}

class _PetProfileScreenState extends ConsumerState<PetProfileScreen> {
  _ProfileTab _tab = _ProfileTab.overview;

  Future<void> _openEdit(Pet pet) async {
    final result = await showEditPetSheet(context, pet: pet);
    if (!mounted) return;
    if (result == 'deleted' && context.canPop()) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final weightUnit = ref.watch(weightUnitProvider);

    final petAsync = ref.watch(petByIdStreamProvider(widget.petId));
    final events =
        ref.watch(timelineStreamProvider(widget.petId)).valueOrNull ??
            const <Event>[];
    final allReminders =
        ref.watch(upcomingRemindersStreamProvider).valueOrNull ??
            const <Reminder>[];
    final petReminders =
        allReminders.where((r) => r.petId == widget.petId).toList();

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: petAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (pet) {
              if (pet == null) {
                return EmptyState(
                  icon: Icons.pets_outlined,
                  message: 'Pet not found',
                  actionLabel: 'Go back',
                  onAction: () {
                    if (context.canPop()) context.pop();
                  },
                );
              }

              return ListView(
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
                        pet.name,
                        style: AppTheme.headingStyle(
                          fontSize: 22,
                          color: onSurface,
                        ),
                      ),
                      PressableScale(
                        onTap: () => _openEdit(pet),
                        child: GlassSurface(
                          borderRadius: 20,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Text(
                            s.edit,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FadeSlideIn(
                    child: Column(
                      children: [
                        Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 4),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF463C32)
                                    .withValues(alpha: 0.18),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: PetAvatarArt(species: pet.species, size: 104),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _heroSubtitle(pet),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: subtextColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  GlassSegmentedControl<_ProfileTab>(
                    options: _ProfileTab.values,
                    selected: _tab,
                    labelBuilder: (t) => switch (t) {
                      _ProfileTab.overview =>
                        s.isThai ? 'ภาพรวม' : 'Overview',
                      _ProfileTab.health => s.isThai ? 'สุขภาพ' : 'Health',
                      _ProfileTab.records => s.isThai ? 'เอกสาร' : 'Records',
                      _ProfileTab.costs => s.navCosts,
                    },
                    onChanged: (t) => setState(() => _tab = t),
                  ),
                  const SizedBox(height: 16),
                  switch (_tab) {
                    _ProfileTab.overview => _OverviewTab(
                        pet: pet,
                        events: events,
                        reminders: petReminders,
                        weightUnit: weightUnit,
                      ),
                    _ProfileTab.health => _HealthTab(
                        pet: pet,
                        events: events,
                        weightUnit: weightUnit,
                      ),
                    _ProfileTab.records => _RecordsTab(
                        pet: pet,
                        events: events,
                      ),
                    _ProfileTab.costs => _CostsTab(
                        pet: pet,
                        events: events,
                      ),
                  },
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _heroSubtitle(Pet pet) {
    final sp = pet.species.isEmpty
        ? 'Pet'
        : '${pet.species[0].toUpperCase()}${pet.species.substring(1)}';
    final parts = <String>[sp];
    if (pet.breed != null && pet.breed!.isNotEmpty) {
      parts.add(pet.breed!);
    }
    if (pet.birthDate != null) {
      parts.add(_ageLabel(pet.birthDate!));
    }
    return parts.join(' • ');
  }

  String _ageLabel(DateTime birthDate) {
    final days = DateTime.now().difference(birthDate).inDays;
    if (days < 30) return '${days.clamp(0, 30)} days old';
    final months = days ~/ 30;
    if (months < 12) return '$months mos old';
    final years = months ~/ 12;
    return '$years ${years == 1 ? 'yr' : 'yrs'} old';
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({
    required this.pet,
    required this.events,
    required this.reminders,
    required this.weightUnit,
  });

  final Pet pet;
  final List<Event> events;
  final List<Reminder> reminders;
  final String weightUnit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final latestWeight =
        events.where((e) => e.type == EventType.weight && e.value != null).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassSurface(
          borderRadius: 24,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Latest weight',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: subtextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      latestWeight != null
                          ? _formatWeight(latestWeight.value!, weightUnit)
                          : '—',
                      style: AppTheme.headingStyle(
                        fontSize: 22,
                        color: onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Upcoming tasks',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: subtextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${reminders.length}',
                      style: AppTheme.headingStyle(
                        fontSize: 22,
                        color: onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassSurface(
          borderRadius: 24,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Key facts',
                style: AppTheme.headingStyle(fontSize: 18, color: onSurface),
              ),
              const SizedBox(height: 10),
              _FactRow('Breed', pet.breed ?? 'Not set'),
              _FactRow('Birthday', _formatDate(pet.birthDate)),
              _FactRow('Adoption', _formatDate(pet.adoptionDate)),
              _FactRow('Size', pet.sizeClass ?? 'medium'),
              _FactRow('Microchip', pet.microchip ?? 'Not set'),
              if (pet.notes != null && pet.notes!.isNotEmpty)
                _FactRow('Notes', pet.notes!),
            ],
          ),
        ),
        if (reminders.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'NEXT REMINDERS',
            style: theme.textTheme.labelMedium?.copyWith(
              color: subtextColor,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          for (final r in reminders.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassSurface(
                borderRadius: 20,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    PressableScale(
                      onTap: () {
                        ref.read(appDatabaseProvider).completeReminder(r);
                        HapticFeedback.mediumImpact();
                      },
                      child: Container(
                        width: 34,
                        height: 34,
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
                      child: Text(
                        r.title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                    ),
                    Text(
                      _shortDate(r.nextDue),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: subtextColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
        if (events.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'RECENT TIMELINE',
            style: theme.textTheme.labelMedium?.copyWith(
              color: subtextColor,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          for (final e in events.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MiniEventCard(event: e),
            ),
        ],
      ],
    );
  }
}

class _HealthTab extends StatelessWidget {
  const _HealthTab({
    required this.pet,
    required this.events,
    required this.weightUnit,
  });

  final Pet pet;
  final List<Event> events;
  final String weightUnit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    final weights = events
        .where((e) => e.type == EventType.weight && e.value != null)
        .toList();
    final healthEvents = events
        .where((e) =>
            e.type == EventType.vaccine ||
            e.type == EventType.vetVisit ||
            e.type == EventType.medication ||
            e.type == EventType.symptom ||
            e.type == EventType.grooming)
        .toList();

    String weightTrend = 'No weights logged yet';
    if (weights.length >= 2) {
      final diffKg = weights.first.value! - weights[1].value!;
      final displayDiff = weightUnit == 'lb' ? diffKg * 2.20462 : diffKg;
      final sign = displayDiff >= 0 ? '+' : '';
      weightTrend =
          '$sign${displayDiff.toStringAsFixed(1)} $weightUnit since last check';
    } else if (weights.length == 1) {
      weightTrend =
          'Latest: ${_formatWeight(weights.first.value!, weightUnit)}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassSurface(
          borderRadius: 24,
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Weight history',
                      style: AppTheme.headingStyle(
                        fontSize: 18,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      weightTrend,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subtextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: () => showAddEventFormSheet(
                  context,
                  type: EventType.weight,
                  initialPetId: pet.id,
                ),
                child: const Text('Log'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (healthEvents.isEmpty && weights.isEmpty)
          EmptyState(
            icon: Icons.favorite_outline,
            message: 'No health records for ${pet.name} yet',
            actionLabel: 'Log vet visit',
            onAction: () => showAddEventFormSheet(
              context,
              type: EventType.vetVisit,
              initialPetId: pet.id,
            ),
          )
        else ...[
          Text(
            'VACCINES, VISITS & CARE',
            style: theme.textTheme.labelMedium?.copyWith(
              color: subtextColor,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          for (final e in [...healthEvents, ...weights])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MiniEventCard(event: e),
            ),
        ],
      ],
    );
  }
}

class _RecordsTab extends StatelessWidget {
  const _RecordsTab({
    required this.pet,
    required this.events,
  });

  final Pet pet;
  final List<Event> events;

  @override
  Widget build(BuildContext context) {
    final records = events
        .where(
          (e) =>
              e.type == EventType.document || e.type == EventType.renewal,
        )
        .toList();

    if (records.isEmpty) {
      return EmptyState(
        icon: Icons.folder_open_outlined,
        message: 'Store licenses, microchip renewals, and clinic notes here',
        actionLabel: 'Add record',
        onAction: () => showAddEventFormSheet(
          context,
          type: EventType.document,
          initialPetId: pet.id,
        ),
      );
    }

    return Column(
      children: [
        for (final e in records)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _MiniEventCard(event: e),
          ),
      ],
    );
  }
}

class _CostsTab extends StatelessWidget {
  const _CostsTab({
    required this.pet,
    required this.events,
  });

  final Pet pet;
  final List<Event> events;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final expenses = events
        .where((e) => e.amountMinor != null && e.amountMinor! > 0)
        .toList();
    final now = DateTime.now();
    final monthMinor = expenses
        .where(
          (e) =>
              e.occurredAt.year == now.year && e.occurredAt.month == now.month,
        )
        .fold<int>(0, (sum, e) => sum + e.amountMinor!);
    final totalMinor =
        expenses.fold<int>(0, (sum, e) => sum + e.amountMinor!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassSurface(
          borderRadius: 24,
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'This month',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: subtextColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '\$${(monthMinor / 100.0).toStringAsFixed(2)}',
                    style: AppTheme.headingStyle(fontSize: 26, color: onSurface),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Lifetime',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: subtextColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '\$${(totalMinor / 100.0).toStringAsFixed(2)}',
                    style: AppTheme.headingStyle(
                      fontSize: 20,
                      color: subtextColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (expenses.isEmpty)
          EmptyState(
            icon: Icons.receipt_long_outlined,
            message: 'No expenses logged for ${pet.name} yet',
            actionLabel: 'Log expense',
            onAction: () => showAddEventFormSheet(
              context,
              type: EventType.expense,
              initialPetId: pet.id,
            ),
          )
        else
          for (final e in expenses)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MiniEventCard(event: e),
            ),
      ],
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniEventCard extends StatelessWidget {
  const _MiniEventCard({required this.event});

  final Event event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassSurface(
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  '${event.type.label} • ${_shortDate(event.occurredAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (event.amountMinor != null && event.amountMinor! > 0)
            Text(
              '\$${(event.amountMinor! / 100.0).toStringAsFixed(2)}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            )
          else if (event.value != null && event.type == EventType.weight)
            Text(
              '${event.value!.toStringAsFixed(1)} kg',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
        ],
      ),
    );
  }
}

String _formatWeight(double kg, String unit) {
  if (unit == 'lb') {
    return '${(kg * 2.20462).toStringAsFixed(1)} lb';
  }
  return '${kg.toStringAsFixed(1)} kg';
}

String _formatDate(DateTime? date) {
  if (date == null) return 'Not set';
  return '${_shortDate(date)} ${date.year}';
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

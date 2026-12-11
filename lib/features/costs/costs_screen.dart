import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../core/widgets/pet_filter_bar.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../domain/currency.dart';
import '../../domain/event_display.dart';

/// Screen 11: Costs — live monthly & lifetime totals plus multi-pet / species filters.
class CostsScreen extends ConsumerStatefulWidget {
  const CostsScreen({
    super.key,
    required this.selectedPetId,
    required this.onAddExpense,
  });

  final String? selectedPetId;
  final VoidCallback onAddExpense;

  @override
  ConsumerState<CostsScreen> createState() => _CostsScreenState();
}

class _CostsScreenState extends ConsumerState<CostsScreen> {
  final Set<String> _selectedPetIds = <String>{};

  @override
  void initState() {
    super.initState();
    final initial = widget.selectedPetId;
    if (initial != null && initial.isNotEmpty) {
      _selectedPetIds.add(initial);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final events =
        ref.watch(timelineStreamProvider(null)).valueOrNull ?? const <Event>[];

    final validPetIds = {for (final pet in pets) pet.id};
    final activeSelection = _selectedPetIds.intersection(validPetIds);
    final speciesGroups = groupPetIdsBySpecies(pets);

    final petById = {for (final pet in pets) pet.id: pet};
    final expenses = events
        .where(
          (e) =>
              e.amountMinor != null &&
              e.amountMinor! > 0 &&
              (activeSelection.isEmpty || activeSelection.contains(e.petId)),
        )
        .toList();

    final now = DateTime.now();
    final monthMinor = expenses
        .where(
          (e) =>
              e.occurredAt.year == now.year && e.occurredAt.month == now.month,
        )
        .fold<int>(0, (sum, e) => sum + e.amountMinor!);
    final lifetimeMinor =
        expenses.fold<int>(0, (sum, e) => sum + e.amountMinor!);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 112),
      children: [
        if (pets.length > 1) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _CostsGroupChip(
                label: s.allPets,
                selected: activeSelection.isEmpty,
                isDark: isDark,
                onTap: () => setState(() => _selectedPetIds.clear()),
              ),
              for (final entry in speciesGroups.entries)
                _CostsGroupChip(
                  label: s.speciesGroupLabel(entry.key, entry.value.length),
                  selected: activeSelection.length == entry.value.length &&
                      entry.value.every(activeSelection.contains),
                  isDark: isDark,
                  onTap: () {
                    final alreadySelected =
                        activeSelection.length == entry.value.length &&
                            entry.value.every(activeSelection.contains);
                    setState(() {
                      _selectedPetIds.clear();
                      if (!alreadySelected) {
                        _selectedPetIds.addAll(entry.value);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: pets.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final pet = pets[index];
                final selected = activeSelection.contains(pet.id);
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      if (selected) {
                        _selectedPetIds.remove(pet.id);
                      } else {
                        _selectedPetIds.add(pet.id);
                      }
                      if (_selectedPetIds.length == pets.length) {
                        _selectedPetIds.clear();
                      }
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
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
                            : Colors.white
                                .withValues(alpha: isDark ? 0.18 : 0.85),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PetAvatarArt(
                          species: pet.species,
                          photoRef: pet.photoRef,
                          size: 22,
                          borderRadius: 11,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          pet.name,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? AppColors.ink
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        FadeSlideIn(
          child: GlassSurface(
            borderRadius: 24,
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.thisMonth,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatThb(monthMinor),
                      style: AppTheme.headingStyle(
                        fontSize: 32,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      s.allTime,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatThb(lifetimeMinor),
                      style: AppTheme.headingStyle(
                        fontSize: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (expenses.isEmpty)
          EmptyState(
            icon: Icons.receipt_long_outlined,
            message: s.noExpensesYet,
            actionLabel: s.logExpense,
            onAction: widget.onAddExpense,
          )
        else ...[
          Text(
            s.recentExpenses,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < expenses.length; i++)
            FadeSlideIn(
              delay: Duration(milliseconds: (i * 35).clamp(0, 210)),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassSurface(
                  borderRadius: 20,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      PetAvatarArt(
                        species: petById[expenses[i].petId]?.species ?? 'dog',
                        photoRef: petById[expenses[i].petId]?.photoRef,
                        size: 44,
                        borderRadius: 14,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              localizedEventTitle(expenses[i], s),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${_shortDate(expenses[i].occurredAt)}${petById[expenses[i].petId] != null ? ' • ${petById[expenses[i].petId]!.name}' : ''}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        formatThb(expenses[i].amountMinor!),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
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

class _CostsGroupChip extends StatelessWidget {
  const _CostsGroupChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.secondary.withValues(alpha: 0.25)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.white.withValues(alpha: 0.45)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.secondary
                : Colors.white.withValues(alpha: isDark ? 0.16 : 0.72),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

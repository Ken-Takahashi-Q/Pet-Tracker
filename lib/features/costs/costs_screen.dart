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

/// Screen 11: Costs — live monthly & lifetime totals plus expense feed.
class CostsScreen extends ConsumerWidget {
  const CostsScreen({
    super.key,
    required this.selectedPetId,
    required this.onAddExpense,
  });

  final String? selectedPetId;
  final VoidCallback onAddExpense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final events =
        ref.watch(timelineStreamProvider(selectedPetId)).valueOrNull ??
            const <Event>[];

    final petById = {for (final pet in pets) pet.id: pet};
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
    final lifetimeMinor =
        expenses.fold<int>(0, (sum, e) => sum + e.amountMinor!);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 112),
      children: [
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
                      _formatCurrency(monthMinor),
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
                      _formatCurrency(lifetimeMinor),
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
            onAction: onAddExpense,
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
                        size: 44,
                        borderRadius: 14,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              expenses[i].title,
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
                        _formatCurrency(expenses[i].amountMinor!),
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

  String _formatCurrency(int minor) {
    final dollars = minor / 100.0;
    return '\$${dollars.toStringAsFixed(2)}';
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

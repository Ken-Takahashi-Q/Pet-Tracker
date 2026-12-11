import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';

/// Screen 8: Pets list — active pets tapping through to Pet Profile.
class PetsScreen extends ConsumerWidget {
  const PetsScreen({
    super.key,
    required this.onAddPet,
  });

  final VoidCallback onAddPet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];

    if (pets.isEmpty) {
      return EmptyState(
        icon: Icons.pets_outlined,
        message: s.addFirstPetEmpty,
        actionLabel: s.addPet,
        onAction: onAddPet,
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 112),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              s.yourPets,
              style: AppTheme.headingStyle(
                fontSize: 28,
                color: onSurface,
              ),
            ),
            PressableScale(
              onTap: onAddPet,
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.peach,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add, size: 18, color: AppColors.ink),
                    const SizedBox(width: 4),
                    Text(
                      s.addPet,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < pets.length; i++)
          FadeSlideIn(
            delay: Duration(milliseconds: i * 45),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PressableScale(
                onTap: () => context.push('/pets/${pets[i].id}'),
                child: GlassSurface(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      PetAvatarArt(
                        species: pets[i].species,
                        size: 64,
                        borderRadius: 20,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pets[i].name,
                              style: AppTheme.headingStyle(
                                fontSize: 20,
                                color: onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _subtitle(s, pets[i]),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: subtextColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFCFE3D6),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          s.allUpToDate,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right,
                        color: subtextColor,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _subtitle(AppStrings s, Pet pet) {
    final sp = s.speciesName(pet.species);
    final size = pet.sizeClass;
    if (size == null || size.isEmpty) return sp;
    return '$sp • ${s.sizeLabel(size)}';
  }
}

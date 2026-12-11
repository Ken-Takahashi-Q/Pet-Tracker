import 'package:flutter/services.dart';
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

/// Screen 8: Pets list — active pets with drag-to-reorder and profile links.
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              s.yourPets,
              style: AppTheme.headingStyle(
                fontSize: 28,
                color: onSurface,
              ),
            ),
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 112),
            buildDefaultDragHandles: false,
            footer: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: PressableScale(
                onTap: onAddPet,
                child: GlassSurface(
                  borderRadius: 24,
                  borderColor: AppColors.peach,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_rounded, size: 20, color: onSurface),
                      const SizedBox(width: 6),
                      Text(
                        s.addPet,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            proxyDecorator: (child, index, animation) {
              return AnimatedBuilder(
                animation: animation,
                builder: (context, child) {
                  final scale = lerpDouble(1.0, 1.02, animation.value);
                  return Transform.scale(
                    scale: scale,
                    child: Material(
                      color: Colors.transparent,
                      child: child,
                    ),
                  );
                },
                child: child,
              );
            },
            itemCount: pets.length,
            onReorderItem: (oldIndex, newIndex) {
              final ids = [for (final p in pets) p.id];
              final moved = ids.removeAt(oldIndex);
              ids.insert(newIndex, moved);
              HapticFeedback.selectionClick();
              ref.read(petOrderProvider.notifier).setOrder(ids);
            },
            itemBuilder: (context, i) {
              final pet = pets[i];
              return Padding(
                key: ValueKey(pet.id),
                padding: const EdgeInsets.only(bottom: 12),
                child: PressableScale(
                  onTap: () => context.push('/pets/${pet.id}'),
                  child: GlassSurface(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        if (pets.length > 1)
                          ReorderableDragStartListener(
                            index: i,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Icon(
                                Icons.drag_handle_rounded,
                                color: subtextColor,
                                size: 22,
                              ),
                            ),
                          ),
                        PetAvatarArt(
                          species: pet.species,
                          photoRef: pet.photoRef,
                          size: 64,
                          borderRadius: 20,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                pet.name,
                                style: AppTheme.headingStyle(
                                  fontSize: 20,
                                  color: onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _subtitle(s, pet),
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
              );
            },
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

double lerpDouble(double a, double b, double t) => a + (b - a) * t;

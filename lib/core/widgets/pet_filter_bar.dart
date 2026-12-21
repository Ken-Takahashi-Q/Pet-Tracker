import 'package:material_ui/material_ui.dart';

import '../../data/local/app_database.dart';
import '../theme/app_theme.dart';
import 'glass_surface.dart';
import 'pet_avatar_art.dart';

/// Groups active [pets] by normalized lowercase species key while preserving
/// first-seen species order.
Map<String, List<String>> groupPetIdsBySpecies(List<Pet> pets) {
  final groups = <String, List<String>>{};
  for (final pet in pets) {
    final key = pet.species.trim().toLowerCase();
    groups.putIfAbsent(key, () => <String>[]).add(pet.id);
  }
  return groups;
}

/// Horizontal pet filter chips ('All pets' + one chip per active pet).
/// Uses the unified Liquid Glass pill style in light and dark modes.
class PetFilterBar extends StatelessWidget {
  const PetFilterBar({
    super.key,
    required this.pets,
    required this.selectedPetId,
    required this.onSelected,
    this.allPetsLabel = 'All pets',
  });

  final List<Pet> pets;
  final String? selectedPetId;
  final ValueChanged<String?> onSelected;
  final String allPetsLabel;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        itemCount: pets.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            return _PetChip(
              label: allPetsLabel,
              selected: selectedPetId == null,
              horizontalPadding: 14,
              onTap: () => onSelected(null),
            );
          }

          final pet = pets[index - 1];
          return _PetChip(
            label: pet.name,
            pet: pet,
            selected: selectedPetId == pet.id,
            onTap: () => onSelected(pet.id),
          );
        },
      ),
    );
  }
}

class _PetChip extends StatelessWidget {
  const _PetChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.pet,
    this.horizontalPadding = 14,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Pet? pet;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chipContent = SizedBox(
      height: 36,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pet != null) ...[
            PetAvatarArt(
              species: pet!.species,
              photoRef: pet!.photoRef,
              size: 20,
              borderRadius: 10,
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.ink : theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );

    if (selected) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          height: 36,
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.ctaStart, AppColors.peach],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.85),
              width: 1,
            ),
          ),
          child: chipContent,
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: GlassSurface(
        borderRadius: 18,
        blurSigma: 18,
        showSpecularRim: false,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: chipContent,
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../data/local/app_database.dart';
import '../theme/app_theme.dart';
import 'glass_surface.dart';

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
              onTap: () => onSelected(null),
            );
          }

          final pet = pets[index - 1];
          final petColor = AppColors.petColorAt(index - 1);
          return _PetChip(
            label: pet.name,
            dotColor: petColor,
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
    this.dotColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chipContent = SizedBox(
      height: 36,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            CircleAvatar(
              backgroundColor: dotColor,
              radius: 5,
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
          padding: const EdgeInsets.symmetric(horizontal: 14),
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

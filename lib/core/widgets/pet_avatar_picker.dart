import 'package:material_ui/material_ui.dart';

import '../../data/local/app_database.dart';
import '../theme/app_theme.dart';
import 'animated_interactions.dart';
import 'pet_avatar_art.dart';

/// Scrolling row of round pet avatars with the name underneath. Selected pets
/// get a peach ring (no tick). Works for one pet up to many; the row scrolls
/// sideways when the pets do not fit.
class PetAvatarPicker extends StatelessWidget {
  const PetAvatarPicker({
    super.key,
    required this.pets,
    required this.selectedIds,
    required this.onToggle,
  });

  final List<Pet> pets;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggle;

  static const double _itemWidth = 68;
  static const double _avatar = 48;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;

    return SizedBox(
      height: 90,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: pets.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final pet = pets[index];
          final selected = selectedIds.contains(pet.id);
          return PressableScale(
            onTap: () => onToggle(pet.id),
            child: SizedBox(
              width: _itemWidth,
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: _avatar + 6,
                    height: _avatar + 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? AppColors.peach : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: PetAvatarArt(
                      species: pet.species,
                      photoRef: pet.photoRef,
                      size: _avatar,
                      borderRadius: _avatar / 2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pet.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      color: onSurface,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

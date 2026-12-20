import 'package:material_ui/material_ui.dart';

import '../../data/local/app_database.dart';
import '../theme/app_theme.dart';
import 'animated_interactions.dart';
import 'pet_avatar_art.dart';

/// Scrolling row of round pet avatars with the name underneath. Selected pets
/// stand out with a glowing peach ring, check badge, subtle scale, and pill
/// label while unselected pets dim back.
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

  static const double _itemWidth = 64;
  static const double _avatar = 50;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    return SizedBox(
      height: 98,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        itemCount: pets.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final pet = pets[index];
          final selected = selectedIds.contains(pet.id);
          return PressableScale(
            onTap: () => onToggle(pet.id),
            child: SizedBox(
              width: _itemWidth,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: selected ? 1.0 : 0.48,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedScale(
                      duration: const Duration(milliseconds: 180),
                      scale: selected ? 1.05 : 0.94,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: _avatar + 8,
                            height: _avatar + 8,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? AppColors.peach
                                    : onSurface.withValues(alpha: 0.14),
                                width: selected ? 3 : 1.5,
                              ),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: AppColors.peach.withValues(
                                          alpha: 0.45,
                                        ),
                                        blurRadius: 12,
                                        spreadRadius: 1,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: PetAvatarArt(
                              species: pet.species,
                              photoRef: pet.photoRef,
                              size: _avatar,
                              borderRadius: _avatar / 2,
                            ),
                          ),
                          if (selected)
                            Positioned(
                              right: -1,
                              bottom: -1,
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.peach,
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFF221F1C)
                                        : Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  size: 12,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.peach.withValues(alpha: 0.92)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        pet.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: selected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: selected ? AppColors.ink : subtextColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

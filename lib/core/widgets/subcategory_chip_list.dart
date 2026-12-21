import 'package:material_ui/material_ui.dart';

import '../../domain/activity_subcategory.dart';
import '../../domain/presets.dart';
import '../theme/app_theme.dart';
import 'animated_interactions.dart';

/// Compact rounded-rectangle chip styled to match the Category tiles.
class SubcategoryChip extends StatelessWidget {
  const SubcategoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

    return Semantics(
      button: true,
      selected: selected,
      child: PressableScale(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? selectedColor
                : (isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.white.withValues(alpha: 0.6)),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? AppColors.ink.withValues(alpha: 0.35)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.20)
                        : AppColors.ink.withValues(alpha: 0.14)),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.ink : onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared subcategory selector used by Add Event and Cost Filter sheets.
class SubcategoryChipList extends StatelessWidget {
  const SubcategoryChipList({
    super.key,
    required this.presets,
    required this.customSubcategories,
    required this.selectedIds,
    required this.selectedColor,
    required this.isThai,
    required this.onToggle,
    this.allLabel,
    this.onSelectAll,
  });

  final List<Preset> presets;
  final List<ActivitySubcategory> customSubcategories;
  final Set<String> selectedIds;
  final Color selectedColor;
  final bool isThai;
  final ValueChanged<String> onToggle;
  final String? allLabel;
  final VoidCallback? onSelectAll;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (allLabel != null)
          SubcategoryChip(
            label: allLabel!,
            selected: selectedIds.isEmpty,
            selectedColor: selectedColor,
            onTap: onSelectAll ?? () {},
          ),
        for (final preset in presets)
          SubcategoryChip(
            label: preset.displayLabel(isThai: isThai),
            selected: selectedIds.contains(preset.subcategoryId),
            selectedColor: selectedColor,
            onTap: () => onToggle(preset.subcategoryId),
          ),
        for (final item in customSubcategories)
          SubcategoryChip(
            label: item.displayName(isThai: isThai),
            selected: selectedIds.contains(item.id),
            selectedColor: selectedColor,
            onTap: () => onToggle(item.id),
          ),
      ],
    );
  }
}

#!/usr/bin/env python3
"""Anchor-based patcher for Pet-Tracker (move Create vet card to MoreTypesScreen & fix PlanetCard display)."""

import argparse
from pathlib import Path
import sys

# Each entry: (rel_path, desc, skip_marker, [old_candidates], new)
PATCHES = [
    # ==================================================================
    # 1. add_event_form_sheet.dart: remove Create vet card button & unused import
    # ==================================================================
    (
        "lib/features/events/add_event_form_sheet.dart",
        "AddEventFormSheet: remove vet_record_card_sheet.dart import",
        None,
        [
            """import '../pets/vet_record_card_sheet.dart';
import 'more_types_screen.dart';""",
        ],
        """import 'more_types_screen.dart';""",
    ),
    (
        "lib/features/events/add_event_form_sheet.dart",
        "AddEventFormSheet: remove Create vet card button below _TypeGrid",
        None,
        [
            """                          if (widget.existingEvent == null) ...[
                            const SizedBox(height: 10),
                            PressableScale(
                              onTap: () {
                                final hostContext =
                                    Navigator.of(context).context;
                                final petId = activeIds.firstOrNull;
                                Navigator.of(context).pop();
                                showVetRecordCardSheet(
                                  hostContext,
                                  initialPetId: petId,
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.secondary.withValues(
                                    alpha: isDark ? 0.22 : 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.secondary.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.badge_outlined,
                                      size: 18,
                                      color: AppColors.secondary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        s.createVetCard,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: onSurface,
                                            ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color: subtextColor,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),""",
        ],
        """                          const SizedBox(height: 10),""",
    ),

    # ==================================================================
    # 2. more_types_screen.dart: add Create vet card button in More screen
    # ==================================================================
    (
        "lib/features/events/more_types_screen.dart",
        "MoreTypesScreen: import vet_record_card_sheet.dart",
        "vet_record_card_sheet.dart",
        [
            """import '../../domain/presets.dart';""",
        ],
        """import '../../domain/presets.dart';
import '../pets/vet_record_card_sheet.dart';""",
    ),
    (
        "lib/features/events/more_types_screen.dart",
        "MoreTypesScreen: add Create vet card button above Popular section",
        "showVetRecordCardSheet(",
        [
            """              ] else ...[
                Text(
                  s.popular,""",
        ],
        """              ] else ...[
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => showVetRecordCardSheet(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondary.withValues(
                        alpha: theme.brightness == Brightness.dark ? 0.22 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.secondary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppColors.secondary.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.badge_outlined,
                            size: 18,
                            color: AppColors.secondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            s.createVetCard,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  s.popular,""",
    ),

    # ==================================================================
    # 3. edit_pet_sheet.dart: ensure PlanetCard shows reliably on rootNavigator
    # ==================================================================
    (
        "lib/features/pets/edit_pet_sheet.dart",
        "EditPetSheet: import planet_card.dart",
        "planet_card.dart",
        [
            """import '../../data/local/database_providers.dart';""",
        ],
        """import '../../data/local/database_providers.dart';
import 'planet_card.dart';""",
    ),
    (
        "lib/features/pets/edit_pet_sheet.dart",
        "EditPetSheet _openMarkPassedAway: show PlanetCard on rootNavigator after closing sheet",
        "final rootNav = Navigator.of(context, rootNavigator: true);",
        [
            # Variant A: original before apply_14
            """  Future<void> _openMarkPassedAway() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (_) => _MarkPassedAwaySheet(pet: widget.pet),
    );
    if (result == true && mounted) {
      Navigator.of(context).pop('saved');
    }
  }""",
            # Variant B: after apply_14
            """  Future<void> _openMarkPassedAway() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (_) => _MarkPassedAwaySheet(pet: widget.pet),
    );
    if (result == true && mounted) {
      final allPets =
          ref.read(petsStreamProvider).valueOrNull ?? const <Pet>[];
      final targetSpecies = widget.pet.species.trim().toLowerCase();
      final friendNames = allPets
          .where(
            (p) =>
                p.id != widget.pet.id &&
                p.passedAwayAt != null &&
                p.species.trim().toLowerCase() == targetSpecies,
          )
          .map((p) => p.name)
          .toList();
      await showPlanetCard(
        context,
        pet: widget.pet,
        friendNames: friendNames,
      );
      if (mounted) {
        Navigator.of(context).pop('saved');
      }
    }
  }""",
        ],
        """  Future<void> _openMarkPassedAway() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (_) => _MarkPassedAwaySheet(pet: widget.pet),
    );
    if (result == true && mounted) {
      final allPets =
          ref.read(petsStreamProvider).valueOrNull ?? const <Pet>[];
      final targetSpecies = widget.pet.species.trim().toLowerCase();
      final friendNames = allPets
          .where(
            (p) =>
                p.id != widget.pet.id &&
                p.passedAwayAt != null &&
                p.species.trim().toLowerCase() == targetSpecies,
          )
          .map((p) => p.name)
          .toList();
      final rootNav = Navigator.of(context, rootNavigator: true);
      Navigator.of(context).pop('saved');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (rootNav.mounted) {
        await showPlanetCard(
          rootNav.context,
          pet: widget.pet,
          friendNames: friendNames,
        );
      }
    }
  }""",
    ),
]


def main() -> int:
    parser = argparse.ArgumentParser(description="Apply patches to Pet-Tracker.")
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Verify anchors without modifying files.",
    )
    args = parser.parse_args()

    file_buffers: dict[Path, str] = {}
    errors = 0

    for rel_path, desc, skip_marker, old_candidates, new in PATCHES:
        path = Path(rel_path)
        if not path.exists():
            print(f"[MISSING FILE] {rel_path} ({desc})")
            errors += 1
            continue

        if path not in file_buffers:
            file_buffers[path] = path.read_text(encoding="utf-8")

        content = file_buffers[path]
        if skip_marker and skip_marker in content:
            print(f"[SKIP] {rel_path} -> {desc} (already applied)")
            continue

        matched_old = None
        ambiguous_count = 0
        for candidate in old_candidates:
            count = content.count(candidate)
            if count == 1:
                matched_old = candidate
                break
            elif count > 1:
                ambiguous_count = count

        if matched_old is not None:
            file_buffers[path] = content.replace(matched_old, new, 1)
            print(f"[OK] {rel_path} -> {desc}")
        elif ambiguous_count > 1:
            print(f"[AMBIGUOUS] {rel_path} ({ambiguous_count} matches) -> {desc}")
            errors += 1
        else:
            print(f"[NO MATCH] {rel_path} -> {desc}")
            errors += 1

    if errors:
        print(f"\nAborted with {errors} error(s). No files were modified.")
        return 1

    if args.dry_run:
        print("\nDry run passed cleanly. No files were modified.")
        return 0

    for path, content in file_buffers.items():
        path.write_text(content, encoding="utf-8")
        print(f"[WROTE] {path}")

    print("\nAll patches applied successfully.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
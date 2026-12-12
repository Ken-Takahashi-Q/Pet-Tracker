#!/usr/bin/env python3
"""Anchor-based patcher for Pet-Tracker (edit_pet_sheet.dart species chips, other field, date layout)."""

import argparse
from pathlib import Path
import sys

PATCHES = [
    (
        "lib/features/pets/edit_pet_sheet.dart",
        "EditPetSheet: add ('other', 'Other') to _speciesPresets",
        """  static const List<(String, String)> _speciesPresets = [
    ('dog', 'Dog'),
    ('cat', 'Cat'),
    ('rabbit', 'Rabbit'),
    ('bird', 'Bird'),
    ('hamster', 'Hamster'),
    ('fish', 'Fish'),
  ];""",
        """  static const List<(String, String)> _speciesPresets = [
    ('dog', 'Dog'),
    ('cat', 'Cat'),
    ('rabbit', 'Rabbit'),
    ('bird', 'Bird'),
    ('hamster', 'Hamster'),
    ('fish', 'Fish'),
    ('other', 'Other'),
  ];""",
    ),
    (
        "lib/features/pets/edit_pet_sheet.dart",
        "EditPetSheet: compact species chips without checkmark, show custom field only for 'other', full-width birthday & adoption date",
        """                          _EditLabel(s.speciesLabel, subtextColor),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final (value, _) in _speciesPresets)
                                ChoiceChip(
                                  label: Text(s.speciesName(value)),
                                  selected:
                                      _speciesController.text
                                          .trim()
                                          .toLowerCase() ==
                                      value,
                                  selectedColor: AppColors.peach,
                                  onSelected: (_) => setState(() {
                                    if (_speciesController.text
                                            .trim()
                                            .toLowerCase() !=
                                        value) {
                                      _breedController.clear();
                                    }
                                    _speciesController.text = value;
                                    _speciesError = null;
                                  }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          GlassSurface(
                            borderRadius: 16,
                            borderColor: _speciesError != null
                                ? AppColors.overdue
                                : null,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _speciesController,
                              onChanged: (_) =>
                                  setState(() => _speciesError = null),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                // hintText: s.speciesCustomHint,
                              ),
                            ),
                          ),
                          InlineFieldError(message: _speciesError),
                          const SizedBox(height: 12),
                          _EditLabel(s.breedLabel, subtextColor),
                          BreedPickerField(
                            controller: _breedController,
                            species: _speciesController.text,
                            isThai: s.isThai,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _EditLabel(s.birthdayLabel, subtextColor),
                                    PressableScale(
                                      onTap: _pickBirthDate,
                                      child: GlassSurface(
                                        borderRadius: 16,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 12,
                                        ),
                                        child: Text(
                                          _formatDate(_birthDate, s),
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: onSurface,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _EditLabel(
                                      s.adoptionDateLabel,
                                      subtextColor,
                                    ),
                                    PressableScale(
                                      onTap: _pickAdoptionDate,
                                      child: GlassSurface(
                                        borderRadius: 16,
                                        borderColor: _adoptionError != null
                                            ? AppColors.overdue
                                            : null,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 12,
                                        ),
                                        child: Text(
                                          _formatDate(_adoptionDate, s),
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: onSurface,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),""",
        """                          _EditLabel(s.speciesLabel, subtextColor),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final (value, _) in _speciesPresets)
                                ChoiceChip(
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  showCheckmark: false,
                                  label: Text(s.speciesName(value)),
                                  selected:
                                      _speciesController.text
                                          .trim()
                                          .toLowerCase() ==
                                      value,
                                  selectedColor: AppColors.peach,
                                  onSelected: (_) => setState(() {
                                    if (_speciesController.text
                                            .trim()
                                            .toLowerCase() !=
                                        value) {
                                      _breedController.clear();
                                    }
                                    _speciesController.text = value;
                                    _speciesError = null;
                                  }),
                                ),
                            ],
                          ),
                          if (_speciesController.text
                                  .trim()
                                  .toLowerCase() ==
                              'other') ...[
                            const SizedBox(height: 8),
                            GlassSurface(
                              borderRadius: 16,
                              borderColor: _speciesError != null
                                  ? AppColors.overdue
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: TextField(
                                controller: _speciesController,
                                onChanged: (_) =>
                                    setState(() => _speciesError = null),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                          ],
                          InlineFieldError(message: _speciesError),
                          const SizedBox(height: 12),
                          _EditLabel(s.breedLabel, subtextColor),
                          BreedPickerField(
                            controller: _breedController,
                            species: _speciesController.text,
                            isThai: s.isThai,
                          ),
                          const SizedBox(height: 12),
                          _EditLabel(s.birthdayLabel, subtextColor),
                          SizedBox(
                            width: double.infinity,
                            child: PressableScale(
                              onTap: _pickBirthDate,
                              child: GlassSurface(
                                borderRadius: 16,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Text(
                                  _formatDate(_birthDate, s),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _EditLabel(s.adoptionDateLabel, subtextColor),
                          SizedBox(
                            width: double.infinity,
                            child: PressableScale(
                              onTap: _pickAdoptionDate,
                              child: GlassSurface(
                                borderRadius: 16,
                                borderColor: _adoptionError != null
                                    ? AppColors.overdue
                                    : null,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Text(
                                  _formatDate(_adoptionDate, s),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),""",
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

    for rel_path, desc, old, new in PATCHES:
        path = Path(rel_path)
        if not path.exists():
            print(f"[MISSING FILE] {rel_path} ({desc})")
            errors += 1
            continue

        if path not in file_buffers:
            file_buffers[path] = path.read_text(encoding="utf-8")

        content = file_buffers[path]
        count = content.count(old)
        if count == 0:
            print(f"[NO MATCH] {rel_path} -> {desc}")
            errors += 1
        elif count > 1:
            print(f"[AMBIGUOUS] {rel_path} ({count} matches) -> {desc}")
            errors += 1
        else:
            file_buffers[path] = content.replace(old, new, 1)
            print(f"[OK] {rel_path} -> {desc}")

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
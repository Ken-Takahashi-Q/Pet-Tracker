#!/usr/bin/env python3
"""
Pet-Tracker: choose SEVERAL subcategories for one event / reminder.

How it is stored (no database migration): the stable subcategory IDs are put
in the existing single subcategory field, separated by commas ("rabies,dhpp").
A single ID, which is all older data, behaves exactly as before.

  - Add-event form: chips toggle on/off independently; the title becomes
    "Rabies, DHPP" (English names, localized again when displayed).
  - Timeline / cost lists show every chosen name; the cost filter matches an
    event when ANY of its subcategories is selected.
  - firestore.rules: subtype / subcategoryId limit raised from 100 to 400
    characters (several custom ids are 36 characters each). Deploy with
    `firebase deploy --only firestore:rules`; without it, events with 3+
    custom subcategories are rejected by the cloud.

Not changed: the vet record card still lists a multi-vaccine event as one row
and meal-slot (breakfast/lunch/dinner) logic still expects a single ID.

Usage (repo root):
  python apply_multisub.py --dry-run
  python apply_multisub.py
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

# (kind, file, description, start/anchor, end, new, check)
PATCHES = [
    ('exact', 'lib/domain/presets.dart', 'Add subcategory id helpers', '/// Resolves a localized display name from a stable subcategory ID.\n', None, "/// Several subcategories can be chosen for one event. Their stable IDs are\n/// stored together in the single subcategory field, separated by commas.\n/// A single ID (all older data) stays exactly as before.\nList<String> splitSubcategoryIds(String? raw) {\n  if (raw == null) return <String>[];\n  return <String>[\n    for (final part in raw.split(','))\n      if (part.trim().isNotEmpty) part.trim(),\n  ];\n}\n\n/// Inverse of [splitSubcategoryIds]; `null` when nothing is selected.\nString? joinSubcategoryIds(Iterable<String> ids) {\n  final cleaned = <String>[\n    for (final id in ids)\n      if (id.trim().isNotEmpty) id.trim(),\n  ];\n  return cleaned.isEmpty ? null : cleaned.join(',');\n}\n\n/// Resolves a localized display name from a stable subcategory ID.\n", None),
    ('exact', 'lib/domain/presets.dart', 'subcategoryNameForId handles several ids', 'String subcategoryNameForId(String subcategoryId, {required bool isThai}) {\n  final match = presetForSubcategoryId(subcategoryId);', None, "String subcategoryNameForId(String subcategoryId, {required bool isThai}) {\n  final ids = splitSubcategoryIds(subcategoryId);\n  if (ids.length > 1) {\n    return ids\n        .map((id) => subcategoryNameForId(id, isThai: isThai))\n        .join(', ');\n  }\n  final match = presetForSubcategoryId(subcategoryId);", None),
    ('exact', 'lib/domain/event_display.dart', 'Add multi-subcategory label helper', 'Preset? _presetMatchingTitle(String trimmedLower, EventType type) {', None, "/// Localized label for an event/reminder with several subcategories, or `null`\n/// when there is only one (or one is not a built-in preset, in which case the\n/// stored title is used).\nString? _multiSubcategoryLabel(String? raw, EventType type, AppStrings s) {\n  final ids = splitSubcategoryIds(raw);\n  if (ids.length < 2) return null;\n  final labels = <String>[];\n  for (final id in ids) {\n    final preset = _presetForSubcategoryId(id, preferredType: type);\n    if (preset == null) return null;\n    labels.add(preset.displayLabel(isThai: s.isThai));\n  }\n  return labels.join(', ');\n}\n\nPreset? _presetMatchingTitle(String trimmedLower, EventType type) {", None),
    ('exact', 'lib/domain/event_display.dart', 'Event title: several subcategories', '  final subtypePreset =\n      _presetForSubcategoryId(event.subcategoryId, preferredType: event.type);\n', None, '  final multiLabel =\n      _multiSubcategoryLabel(event.subcategoryId, event.type, s);\n  if (multiLabel != null) return multiLabel;\n\n  final subtypePreset =\n      _presetForSubcategoryId(event.subcategoryId, preferredType: event.type);\n', None),
    ('exact', 'lib/domain/event_display.dart', 'Reminder title: several subcategories', '  final subtypePreset =\n      _presetForSubcategoryId(reminder.subcategoryId, preferredType: reminder.eventType);\n', None, '  final multiLabel = _multiSubcategoryLabel(\n    reminder.subcategoryId,\n    reminder.eventType,\n    s,\n  );\n  if (multiLabel != null) return multiLabel;\n\n  final subtypePreset =\n      _presetForSubcategoryId(reminder.subcategoryId, preferredType: reminder.eventType);\n', None),
    ('exact', 'lib/features/costs/costs_screen.dart', 'Cost filter: match any chosen subcategory', '                _selectedSubcategories.contains(e.subcategoryId)))\n', None, '                splitSubcategoryIds(\n                  e.subcategoryId,\n                ).any(_selectedSubcategories.contains)))\n', None),
    ('exact', 'lib/features/events/add_event_form_sheet.dart', 'Form: multi-select state and toggle', '  String? _selectedSubcategoryId;\n', None, '  String? _selectedSubcategoryId;\n\n  List<String> get _selectedSubcategoryIds =>\n      splitSubcategoryIds(_selectedSubcategoryId);\n\n  /// Subcategories are multi-select: tap to add, tap again to remove.\n  void _toggleSubcategory(String id) {\n    final ids = _selectedSubcategoryIds;\n    if (!ids.remove(id)) ids.add(id);\n    _selectedSubcategoryId = joinSubcategoryIds(ids);\n  }\n', None),
    ('exact', 'lib/features/events/add_event_form_sheet.dart', 'Form: preset chip selected state', '                                    selected:\n                                        _selectedSubcategoryId == preset.subcategoryId,\n', None, '                                    selected: _selectedSubcategoryIds\n                                        .contains(preset.subcategoryId),\n', None),
    ('exact', 'lib/features/events/add_event_form_sheet.dart', 'Form: preset chip toggles', '                                    onSelected: (_) {\n                                      final isAlreadySelected =\n                                          _selectedSubcategoryId == preset.subcategoryId;\n                                      setState(() {\n                                        _selectedSubcategoryId = isAlreadySelected\n                                            ? null\n                                            : preset.subcategoryId;\n                                      });\n                                    },\n', None, '                                    onSelected: (_) => setState(\n                                      () => _toggleSubcategory(\n                                        preset.subcategoryId,\n                                      ),\n                                    ),\n', None),
    ('exact', 'lib/features/events/add_event_form_sheet.dart', 'Form: custom chip selected state', '                                    selected: _selectedSubcategoryId == item.id,\n', None, '                                    selected: _selectedSubcategoryIds\n                                        .contains(item.id),\n', None),
    ('exact', 'lib/features/events/add_event_form_sheet.dart', 'Form: custom chip toggles', '                                    onSelected: (_) {\n                                      setState(() {\n                                        _selectedSubcategoryId =\n                                            _selectedSubcategoryId == item.id\n                                                ? null\n                                                : item.id;\n                                      });\n                                    },\n', None, '                                    onSelected: (_) => setState(\n                                      () => _toggleSubcategory(item.id),\n                                    ),\n', None),
    ('range', 'lib/features/events/add_event_form_sheet.dart', 'Form: title from all chosen subcategories', '    final matchedPreset = _selectedSubcategoryId == null\n', '    final storedTitle = canonicalizeEventTitle(', "    final selectedSubcategoryNames = <String>[];\n    for (final id in _selectedSubcategoryIds) {\n      final preset = presets\n          .where((p) => p.type == _type && p.subcategoryId == id)\n          .firstOrNull;\n      final custom = preset == null\n          ? await db.getActivitySubcategory(id)\n          : null;\n      final name = preset?.nameEn ?? custom?.displayName(isThai: s.isThai);\n      if (name != null && name.isNotEmpty) selectedSubcategoryNames.add(name);\n    }\n    final derivedRawTitle = selectedSubcategoryNames.isEmpty\n        ? _type.label\n        : selectedSubcategoryNames.join(', ');\n", None),
    ('all', 'firestore.rules', 'Rules: allow several subcategory ids (100 -> 400 chars)', "isOptionalNullableString('subtype', 100)", None, "isOptionalNullableString('subtype', 400)", None),
    ('all', 'firestore.rules', 'Rules: allow several subcategory ids on subcategoryId field', "isOptionalNullableString('subcategoryId', 100)", None, "isOptionalNullableString('subcategoryId', 400)", None),
]


def apply_one(text, kind, start, end, new, check):
    """Returns (new_text, status) where status is OK, SKIP or an error."""
    if new and new in text:
        return text, "SKIP"
    if kind == "all":
        if text.count(start) == 0:
            return text, "FAIL: anchor not found"
        return text.replace(start, new), "OK"
    if kind == "exact":
        n = text.count(start)
        if n == 0 and not new:
            return text, "SKIP"
        if n != 1:
            return text, f"FAIL: anchor found {n} times (need 1)"
        return text.replace(start, new, 1), "OK"
    i = text.find(start)
    if i < 0:
        return (text, "SKIP") if not new else (text, "FAIL: start marker not found")
    j = text.find(end, i + len(start))
    if j < 0:
        return text, "FAIL: end marker not found"
    if text.count(start) != 1:
        return text, "FAIL: start marker not unique"
    if check == "one_member":
        members = re.findall(
            r"^  (?:Future|Widget|void|static|String|bool|@override)\b",
            text[i:j],
            re.M,
        )
        if len(members) != 1:
            return text, f"FAIL: expected 1 class member in removed region, found {len(members)}"
    return text[:i] + new + text[j:], "OK"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    texts: dict[str, str] = {}
    ok = True
    for kind, path, desc, start, end, new, check in PATCHES:
        p = Path(path)
        if not p.exists():
            print(f"[FAIL] {desc}: {path} not found (run from repo root)")
            ok = False
            continue
        text = texts.setdefault(path, p.read_text(encoding="utf-8"))
        text, status = apply_one(text, kind, start, end, new, check)
        texts[path] = text
        tag = "[ OK ]" if status == "OK" else "[SKIP]" if status == "SKIP" else "[FAIL]"
        extra = "" if status in ("OK", "SKIP") else " " + status
        print(f"{tag} {desc} ({path}){extra}")
        if status.startswith("FAIL"):
            ok = False

    if not ok:
        print("Nothing written.")
        return 1
    if args.dry_run:
        print("Dry run: nothing written.")
        return 0
    for path, text in texts.items():
        Path(path).write_text(text, encoding="utf-8")
    print("Done. Now run: flutter analyze")
    return 0


if __name__ == "__main__":
    sys.exit(main())

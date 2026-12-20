import '../core/l10n/app_strings.dart';
import '../core/theme/theme_provider.dart';
import '../data/local/app_database.dart';
import '../data/local/tables.dart';
import 'meal.dart';
import 'presets.dart';
import 'weight_insights.dart';

final _enStrings = AppStrings.of(AppLanguage.en);
final _thStrings = AppStrings.of(AppLanguage.th);

const _waterCanonicalAliases = <String>{
  'water',
  'drink water',
  'น้ำดื่ม',
  'ดื่มน้ำ',
};

const _weightPrefixAliases = <String>['weight:', 'น้ำหนัก:'];

Preset? _presetForSubcategoryId(
  String? subcategoryId, {
  EventType? preferredType,
}) {
  final sub = subcategoryId?.trim();
  if (sub == null || sub.isEmpty) return null;
  if (preferredType != null) {
    final exact = presets
        .where((p) => p.type == preferredType && p.subcategoryId == sub)
        .firstOrNull;
    if (exact != null) return exact;
  }
  return presets.where((p) => p.subcategoryId == sub).firstOrNull;
}

/// Localized label for an event/reminder with several subcategories, or `null`
/// when there is only one (or one is not a built-in preset, in which case the
/// stored title is used).
String? _multiSubcategoryLabel(String? raw, EventType type, AppStrings s) {
  final ids = splitSubcategoryIds(raw);
  if (ids.length < 2) return null;
  final labels = <String>[];
  for (final id in ids) {
    final preset = _presetForSubcategoryId(id, preferredType: type);
    if (preset == null) return null;
    labels.add(preset.displayLabel(isThai: s.isThai));
  }
  return labels.join(', ');
}

Preset? _presetMatchingTitle(String trimmedLower, EventType type) {
  for (final p in presets) {
    if (p.type != type) continue;
    if (p.nameEn.toLowerCase() == trimmedLower ||
        p.nameTh.toLowerCase() == trimmedLower) {
      return p;
    }
  }
  return null;
}

MealSlot? _mealSlotMatchingTitle(String trimmedLower) {
  for (final slot in MealSlot.values) {
    if (slot.name.toLowerCase() == trimmedLower ||
        slot.label.toLowerCase() == trimmedLower ||
        _enStrings.mealSlotLabel(slot).toLowerCase() == trimmedLower ||
        _thStrings.mealSlotLabel(slot).toLowerCase() == trimmedLower) {
      return slot;
    }
  }
  return null;
}

MealSlot? _mealSlotFromSubcategoryId(String? subcategoryId) {
  final sub = subcategoryId?.trim().toLowerCase();
  if (sub == null || sub.isEmpty) return null;
  for (final slot in MealSlot.values) {
    if (slot.name.toLowerCase() == sub) return slot;
  }
  return null;
}

bool _isDefaultTypeTitle(String trimmedLower, EventType type) {
  return trimmedLower == type.label.toLowerCase() ||
      trimmedLower == _enStrings.eventTypeLabel(type).toLowerCase() ||
      trimmedLower == _thStrings.eventTypeLabel(type).toLowerCase();
}

bool _isCanonicalWeightTitle(String trimmedLower) {
  if (_isDefaultTypeTitle(trimmedLower, EventType.weight)) return true;
  if (trimmedLower == 'weight check' || trimmedLower == 'ชั่งน้ำหนัก') {
    return true;
  }
  return _weightPrefixAliases.any(trimmedLower.startsWith);
}

/// Converts a form-entered title into a language-neutral canonical key when it
/// matches a known preset, meal slot, water action, weight default, or event
/// type label. Custom user-typed titles are returned trimmed without alteration.
String canonicalizeEventTitle({
  required EventType type,
  required String rawTitle,
  String? subcategoryId,
  double? valueKg,
}) {
  final trimmed = rawTitle.trim();
  final lower = trimmed.toLowerCase();

  if (type == EventType.weight && valueKg != null) {
    if (trimmed.isEmpty || _isCanonicalWeightTitle(lower)) {
      return EventType.weight.label;
    }
  }

  if (type == EventType.water && _waterCanonicalAliases.contains(lower)) {
    return EventType.water.label;
  }

  if (type == EventType.meal || type == EventType.treat) {
    final slotMatch = _mealSlotMatchingTitle(lower);
    if (slotMatch != null) return slotMatch.label;
  }

  final subtypePreset = _presetForSubcategoryId(
    subcategoryId,
    preferredType: type,
  );
  if (subtypePreset != null &&
      (lower == subtypePreset.nameEn.toLowerCase() ||
          lower == subtypePreset.nameTh.toLowerCase())) {
    return subtypePreset.nameEn;
  }

  final titlePreset = _presetMatchingTitle(lower, type);
  if (titlePreset != null) {
    return titlePreset.nameEn;
  }

  if (_isDefaultTypeTitle(lower, type)) {
    return type.label;
  }

  return trimmed;
}

/// Dynamically translates canonical/legacy known event titles using the active
/// [AppStrings] language and [weightUnit], while preserving custom user titles.
String localizedEventTitle(
  Event event,
  AppStrings s, {
  String weightUnit = 'kg',
}) {
  final trimmed = event.title.trim();
  final lower = trimmed.toLowerCase();

  if (event.type == EventType.weight &&
      event.value != null &&
      (trimmed.isEmpty || _isCanonicalWeightTitle(lower))) {
    return '${s.eventTypeLabel(EventType.weight)}: '
        '${formatWeightValue(event.value!, weightUnit)}';
  }

  if (event.type == EventType.water && _waterCanonicalAliases.contains(lower)) {
    return s.water;
  }

  if (event.type == EventType.meal || event.type == EventType.treat) {
    final slotByTitle = _mealSlotMatchingTitle(lower);
    if (slotByTitle != null) {
      return s.mealSlotLabel(slotByTitle);
    }
    if (trimmed.isEmpty || _isDefaultTypeTitle(lower, event.type)) {
      final slotBySubtype = _mealSlotFromSubcategoryId(event.subcategoryId);
      if (slotBySubtype != null) {
        return s.mealSlotLabel(slotBySubtype);
      }
    }
  }

  final multiLabel = _multiSubcategoryLabel(event.subcategoryId, event.type, s);
  if (multiLabel != null) return multiLabel;

  final subtypePreset = _presetForSubcategoryId(
    event.subcategoryId,
    preferredType: event.type,
  );
  if (subtypePreset != null &&
      (trimmed.isEmpty ||
          lower == subtypePreset.nameEn.toLowerCase() ||
          lower == subtypePreset.nameTh.toLowerCase() ||
          _isDefaultTypeTitle(lower, event.type))) {
    return subtypePreset.displayLabel(isThai: s.isThai);
  }

  if (event.subcategoryId == null || event.subcategoryId!.trim().isEmpty) {
    final matchingPreset = _presetMatchingTitle(lower, event.type);
    if (matchingPreset != null) {
      return matchingPreset.displayLabel(isThai: s.isThai);
    }
  }

  if (_isDefaultTypeTitle(lower, event.type)) {
    return s.eventTypeLabel(event.type);
  }

  return event.title;
}

/// Dynamically translates canonical/legacy known reminder titles using [s],
/// while preserving custom user titles.
String localizedReminderTitle(Reminder reminder, AppStrings s) {
  final trimmed = reminder.title.trim();
  final lower = trimmed.toLowerCase();

  final multiLabel = _multiSubcategoryLabel(
    reminder.subcategoryId,
    reminder.eventType,
    s,
  );
  if (multiLabel != null) return multiLabel;

  final subtypePreset = _presetForSubcategoryId(
    reminder.subcategoryId,
    preferredType: reminder.eventType,
  );
  if (subtypePreset != null &&
      (trimmed.isEmpty ||
          lower == subtypePreset.nameEn.toLowerCase() ||
          lower == subtypePreset.nameTh.toLowerCase() ||
          _isDefaultTypeTitle(lower, reminder.eventType))) {
    return subtypePreset.displayLabel(isThai: s.isThai);
  }

  final matchingPreset = _presetMatchingTitle(lower, reminder.eventType);
  if (matchingPreset != null) {
    return matchingPreset.displayLabel(isThai: s.isThai);
  }

  if (_isDefaultTypeTitle(lower, reminder.eventType)) {
    return s.eventTypeLabel(reminder.eventType);
  }

  return reminder.title;
}

/// Translates system-generated event notes (such as `'Skipped'`), leaving
/// user-written notes untouched.
String? localizedEventNote(String? note, AppStrings s) {
  if (note == null) return null;
  if (note.trim().toLowerCase() == 'skipped') return s.skipped;
  return note;
}

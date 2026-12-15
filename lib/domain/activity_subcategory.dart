import '../../data/local/tables.dart';

/// Household-scoped user-defined event subcategory. [id] is immutable;
/// localized names may be edited without changing historical references.
class ActivitySubcategory {
  const ActivitySubcategory({
    required this.id,
    required this.householdId,
    required this.eventType,
    required this.nameEn,
    required this.nameTh,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String householdId;
  final EventType eventType;
  final String nameEn;
  final String nameTh;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  String displayName({required bool isThai}) {
    final localized = isThai ? nameTh.trim() : nameEn.trim();
    return localized.isNotEmpty ? localized : (isThai ? nameEn : nameTh);
  }
}

import '../data/local/app_database.dart';
import '../data/local/tables.dart';

/// Date range presets for filtering the weight chart.
enum WeightRangeFilter { threeMonths, oneYear, allTime }

const double kgToLbFactor = 2.20462;

/// Converts a weight stored in kilograms to the user's active unit (`kg` or `lb`).
double convertKgToUnit(double kg, String unit) =>
    unit == 'lb' ? kg * kgToLbFactor : kg;

/// Formats a weight stored in kilograms using the active display unit.
String formatWeightValue(double kg, String unit) {
  final value = convertKgToUnit(kg, unit);
  final decimals = value < 1.0 ? 2 : 1;
  return '${value.toStringAsFixed(decimals)} $unit';
}

/// Rule-based general healthy weight range (in kilograms) for a species & size class.
class HealthyWeightRange {
  const HealthyWeightRange({
    required this.minKg,
    required this.maxKg,
  });

  final double minKg;
  final double maxKg;
}

/// Returns an approximate healthy weight band in kilograms, or `null` when
/// no generic rule-based band exists for [species].
HealthyWeightRange? healthyWeightRangeFor({
  required String species,
  String? sizeClass,
}) {
  final sp = species.trim().toLowerCase();
  final size = sizeClass?.trim().toLowerCase();
  return switch (sp) {
    'dog' => switch (size) {
        'small' => const HealthyWeightRange(minKg: 2.0, maxKg: 10.0),
        'large' => const HealthyWeightRange(minKg: 25.0, maxKg: 45.0),
        _ => const HealthyWeightRange(minKg: 10.0, maxKg: 25.0),
      },
    'cat' => switch (size) {
        'small' => const HealthyWeightRange(minKg: 2.5, maxKg: 4.0),
        'large' => const HealthyWeightRange(minKg: 5.5, maxKg: 8.5),
        _ => const HealthyWeightRange(minKg: 3.5, maxKg: 5.5),
      },
    'rabbit' => switch (size) {
        'small' => const HealthyWeightRange(minKg: 1.0, maxKg: 2.0),
        'large' => const HealthyWeightRange(minKg: 3.5, maxKg: 6.0),
        _ => const HealthyWeightRange(minKg: 2.0, maxKg: 3.5),
      },
    'bird' => switch (size) {
        'small' => const HealthyWeightRange(minKg: 0.03, maxKg: 0.12),
        'large' => const HealthyWeightRange(minKg: 0.4, maxKg: 1.2),
        _ => const HealthyWeightRange(minKg: 0.12, maxKg: 0.4),
      },
    _ => null,
  };
}

/// Filters [events] to valid weight entries within [filter], sorted oldest-first.
List<Event> filterWeightEvents(
  List<Event> events,
  WeightRangeFilter filter, {
  DateTime? now,
}) {
  final refNow = now ?? DateTime.now();
  final cutoff = switch (filter) {
    WeightRangeFilter.threeMonths => refNow.subtract(const Duration(days: 90)),
    WeightRangeFilter.oneYear => refNow.subtract(const Duration(days: 365)),
    WeightRangeFilter.allTime => null,
  };

  final weightEvents = events
      .where(
        (e) =>
            e.type == EventType.weight &&
            e.value != null &&
            (cutoff == null || !e.occurredAt.isBefore(cutoff)),
      )
      .toList()
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

  return weightEvents;
}

/// Summary of recent weight changes and whether the 10% in 30 days threshold fired.
class WeightChangeAnalysis {
  const WeightChangeAnalysis({
    required this.latestKg,
    required this.latestDate,
    this.previousKg,
    this.deltaFromPreviousKg,
    this.baseline30DayKg,
    this.percentChange30Day,
    this.daysBetween30Day,
    required this.hasRapidChangeAlert,
  });

  final double latestKg;
  final DateTime latestDate;
  final double? previousKg;
  final double? deltaFromPreviousKg;
  final double? baseline30DayKg;
  final double? percentChange30Day;
  final int? daysBetween30Day;
  final bool hasRapidChangeAlert;
}

/// Analyzes positive weight events and checks whether weight changed by >=10%
/// compared to any earlier entry within the preceding 30 days.
WeightChangeAnalysis? analyzeWeightHistory(List<Event> events) {
  final sorted = events
      .where((e) => e.type == EventType.weight && e.value != null && e.value! > 0)
      .toList()
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

  if (sorted.isEmpty) return null;

  final latest = sorted.last;
  final previous = sorted.length >= 2 ? sorted[sorted.length - 2] : null;
  final latestKg = latest.value!;
  final previousKg = previous?.value;
  final deltaFromPreviousKg = previousKg != null ? latestKg - previousKg : null;

  double? bestBaselineKg;
  double? bestPctChange;
  int? bestDaysBetween;

  for (var i = 0; i < sorted.length - 1; i++) {
    final candidate = sorted[i];
    if (candidate.occurredAt.isAfter(latest.occurredAt)) continue;
    final daysBetween = latest.occurredAt.difference(candidate.occurredAt).inDays;
    if (daysBetween > 30) continue;

    final pct = ((latestKg - candidate.value!) / candidate.value!) * 100.0;
    if (bestPctChange == null || pct.abs() > bestPctChange.abs()) {
      bestPctChange = pct;
      bestBaselineKg = candidate.value;
      bestDaysBetween = daysBetween;
    }
  }

  final hasAlert = bestPctChange != null && bestPctChange.abs() >= 10.0;

  return WeightChangeAnalysis(
    latestKg: latestKg,
    latestDate: latest.occurredAt,
    previousKg: previousKg,
    deltaFromPreviousKg: deltaFromPreviousKg,
    baseline30DayKg: bestBaselineKg,
    percentChange30Day: bestPctChange,
    daysBetween30Day: bestDaysBetween,
    hasRapidChangeAlert: hasAlert,
  );
}

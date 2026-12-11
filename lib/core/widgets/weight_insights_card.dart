import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/local/app_database.dart';
import '../../domain/weight_insights.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'empty_state.dart';
import 'glass_surface.dart';

/// Shared interactive weight chart card with date range chips (`3M`, `1Y`, `All`),
/// optional data-dot toggle, clean Y-axis ticks, tap-to-open chart points, and a 10%/30d alert.
class WeightInsightsCard extends ConsumerStatefulWidget {
  const WeightInsightsCard({
    super.key,
    required this.allEvents,
    this.pet,
    required this.weightUnit,
    this.onLogWeight,
    this.onTapPoint,
    this.showEmptyState = true,
  });

  final List<Event> allEvents;
  final Pet? pet;
  final String weightUnit;
  final VoidCallback? onLogWeight;
  final void Function(Event event)? onTapPoint;
  final bool showEmptyState;

  @override
  ConsumerState<WeightInsightsCard> createState() => _WeightInsightsCardState();
}

class _WeightInsightsCardState extends ConsumerState<WeightInsightsCard> {
  WeightRangeFilter _range = WeightRangeFilter.allTime;
  bool _showDots = true;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final isDark = theme.brightness == Brightness.dark;

    final analysis = analyzeWeightHistory(widget.allEvents);
    if (analysis == null) {
      if (widget.showEmptyState) {
        return EmptyState(
          icon: Icons.monitor_weight_outlined,
          message: s.noWeightLogsYet,
          actionLabel: s.addFirstEvent,
          onAction: widget.onLogWeight,
        );
      }
      return GlassSurface(
        borderRadius: 24,
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.timelineWeight,
                    style: AppTheme.headingStyle(
                      fontSize: 18,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.noWeightLogsYet,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: subtextColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.onLogWeight != null)
              FilledButton.tonal(
                onPressed: widget.onLogWeight,
                child: Text(s.weightLogAction),
              ),
          ],
        ),
      );
    }

    final filteredEvents = filterWeightEvents(widget.allEvents, _range);
    final filteredPoints = filteredEvents
        .map((e) => (e, convertKgToUnit(e.value!, widget.weightUnit)))
        .toList();

    final deltaKg = analysis.deltaFromPreviousKg;
    final trendText = _buildTrendSentence(s, deltaKg);

    return GlassSurface(
      borderRadius: 26,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.weightLatest,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: subtextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatWeightValue(analysis.latestKg, widget.weightUnit),
                      style: AppTheme.headingStyle(
                        fontSize: 24,
                        color: onSurface,
                      ),
                    ),
                    if (trendText != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        trendText,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: subtextColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (filter, label) in [
                (WeightRangeFilter.threeMonths, s.weightRange3M),
                (WeightRangeFilter.oneYear, s.weightRange1Y),
                (WeightRangeFilter.allTime, s.weightRangeAll),
              ]) ...[
                _RangeFilterChip(
                  label: label,
                  selected: _range == filter,
                  isDark: isDark,
                  onTap: () => setState(() => _range = filter),
                ),
                if (filter != WeightRangeFilter.allTime)
                  const SizedBox(width: 8),
              ],
              const Spacer(),
              _DotsToggleChip(
                label: s.weightDotsLabel,
                selected: _showDots,
                isDark: isDark,
                onTap: () => setState(() => _showDots = !_showDots),
              ),
            ],
          ),
          if (analysis.hasRapidChangeAlert &&
              analysis.percentChange30Day != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.overdue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.overdue.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: AppColors.overdue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.weightChangeAlert(
                        analysis.percentChange30Day!,
                        math.max(1, analysis.daysBetween30Day ?? 1),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            height: 196,
            child: filteredPoints.isEmpty
                ? Center(
                    child: Text(
                      s.weightNoLogsInRange,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subtextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final chartSize = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      final geometry = _computeChartGeometry(
                        size: chartSize,
                        points: filteredPoints,
                      );
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: widget.onTapPoint == null
                            ? null
                            : (details) {
                                final tap = details.localPosition;
                                int? bestIdx;
                                double bestDist = 24.0;
                                for (
                                  var i = 0;
                                  i < geometry.coords.length;
                                  i++
                                ) {
                                  final dist =
                                      (geometry.coords[i] - tap).distance;
                                  if (dist <= bestDist) {
                                    bestDist = dist;
                                    bestIdx = i;
                                  }
                                }
                                if (bestIdx != null) {
                                  HapticFeedback.selectionClick();
                                  widget.onTapPoint!(
                                    filteredPoints[bestIdx].$1,
                                  );
                                }
                              },
                        child: CustomPaint(
                          size: chartSize,
                          painter: _WeightChartPainter(
                            points: filteredPoints,
                            geometry: geometry,
                            showDots: _showDots,
                            lineColor: AppColors.peach,
                            labelColor: subtextColor,
                            gridColor: onSurface.withValues(alpha: 0.12),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String? _buildTrendSentence(AppStrings s, double? deltaKg) {
    if (deltaKg == null) return null;
    final absDelta = deltaKg.abs();
    if (absDelta < 0.05) return s.weightTrendSteady;
    final formatted = formatWeightValue(absDelta, widget.weightUnit);
    return deltaKg > 0
        ? s.weightTrendUp(formatted)
        : s.weightTrendDown(formatted);
  }
}

class _RangeFilterChip extends StatelessWidget {
  const _RangeFilterChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.peach
              : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.50)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.peach
                : Colors.white.withValues(alpha: isDark ? 0.18 : 0.8),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: selected ? AppColors.ink : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _DotsToggleChip extends StatelessWidget {
  const _DotsToggleChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = selected ? AppColors.ink : theme.colorScheme.onSurfaceVariant;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.butter.withValues(alpha: 0.85)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.45)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.butter
                : Colors.white.withValues(alpha: isDark ? 0.18 : 0.75),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.scatter_plot_rounded, size: 14, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartGeometry {
  const _ChartGeometry({
    required this.leftPad,
    required this.topPad,
    required this.chartWidth,
    required this.chartHeight,
    required this.axis,
    required this.coords,
  });

  final double leftPad;
  final double topPad;
  final double chartWidth;
  final double chartHeight;
  final WeightAxisScale axis;
  final List<Offset> coords;

  double get yMin => axis.min;
  double get yRange => math.max(0.1, axis.max - axis.min);

  double yForValue(double value) {
    final normalized = ((value - yMin) / yRange).clamp(0.0, 1.0);
    return topPad + chartHeight * (1 - normalized);
  }
}

_ChartGeometry _computeChartGeometry({
  required Size size,
  required List<(Event, double)> points,
}) {
  const leftPad = 38.0;
  const rightPad = 12.0;
  const topPad = 12.0;
  const bottomPad = 24.0;

  final chartWidth = math.max(1.0, size.width - leftPad - rightPad);
  final chartHeight = math.max(1.0, size.height - topPad - bottomPad);

  final axis = computeNiceWeightAxis([for (final p in points) p.$2]);
  final yMin = axis.min;
  final yRange = math.max(0.1, axis.max - axis.min);

  final coords = <Offset>[];
  if (points.length == 1) {
    final normalized = ((points.first.$2 - yMin) / yRange).clamp(0.0, 1.0);
    coords.add(
      Offset(leftPad + chartWidth / 2, topPad + chartHeight * (1 - normalized)),
    );
  } else {
    final firstMs = points.first.$1.occurredAt.millisecondsSinceEpoch;
    final lastMs = points.last.$1.occurredAt.millisecondsSinceEpoch;
    final totalMs = lastMs - firstMs;

    for (var i = 0; i < points.length; i++) {
      final t = totalMs > 0
          ? (points[i].$1.occurredAt.millisecondsSinceEpoch - firstMs) / totalMs
          : i / (points.length - 1);
      final dx = leftPad + chartWidth * t;
      final normalized = ((points[i].$2 - yMin) / yRange).clamp(0.0, 1.0);
      final dy = topPad + chartHeight * (1 - normalized);
      coords.add(Offset(dx, dy));
    }
  }

  return _ChartGeometry(
    leftPad: leftPad,
    topPad: topPad,
    chartWidth: chartWidth,
    chartHeight: chartHeight,
    axis: axis,
    coords: coords,
  );
}

class _WeightChartPainter extends CustomPainter {
  const _WeightChartPainter({
    required this.points,
    required this.geometry,
    required this.showDots,
    required this.lineColor,
    required this.labelColor,
    required this.gridColor,
  });

  final List<(Event, double)> points;
  final _ChartGeometry geometry;
  final bool showDots;
  final Color lineColor;
  final Color labelColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final leftPad = geometry.leftPad;
    final topPad = geometry.topPad;
    final chartWidth = geometry.chartWidth;
    final chartHeight = geometry.chartHeight;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (final tick in geometry.axis.ticks) {
      final y = geometry.yForValue(tick);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + chartWidth, y),
        gridPaint,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: formatAxisTick(tick),
          style: TextStyle(
            fontSize: 10,
            color: labelColor,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    final coords = geometry.coords;
    if (coords.length >= 2) {
      final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
      for (var i = 1; i < coords.length; i++) {
        final prev = coords[i - 1];
        final curr = coords[i];
        final midX = (prev.dx + curr.dx) / 2;
        linePath.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
      }

      final fillPath = Path.from(linePath)
        ..lineTo(coords.last.dx, topPad + chartHeight)
        ..lineTo(coords.first.dx, topPad + chartHeight)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.36),
            lineColor.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(leftPad, topPad, chartWidth, chartHeight));
      canvas.drawPath(fillPath, fillPaint);

      final strokePaint = Paint()
        ..color = lineColor
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(linePath, strokePaint);
    }

    if (showDots || coords.length == 1) {
      final dotFill = Paint()..color = lineColor;
      final dotStroke = Paint()
        ..color = Colors.white
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;

      for (final c in coords) {
        canvas.drawCircle(c, 5, dotFill);
        canvas.drawCircle(c, 5, dotStroke);
      }
    }

    final dateIndices = coords.length == 1 ? [0] : [0, coords.length - 1];
    for (final idx in dateIndices) {
      final label = _shortDate(points[idx].$1.occurredAt);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontSize: 10,
            color: labelColor,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final x = (coords[idx].dx - tp.width / 2).clamp(
        leftPad,
        leftPad + chartWidth - tp.width,
      );
      tp.paint(canvas, Offset(x, topPad + chartHeight + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _WeightChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.showDots != showDots ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.labelColor != labelColor ||
        oldDelegate.gridColor != gridColor;
  }
}

String _shortDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day} ${months[date.month - 1]}';
}

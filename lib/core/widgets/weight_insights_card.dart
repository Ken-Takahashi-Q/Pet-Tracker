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
  int? _scrubIndex;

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
                  onTap: () => setState(() {
                    _range = filter;
                    _scrubIndex = null;
                  }),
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
            height: 212,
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
                        pet: widget.pet,
                        weightUnit: widget.weightUnit,
                      );
                      final activeScrubIndex =
                          _scrubIndex != null &&
                              _scrubIndex! >= 0 &&
                              _scrubIndex! < filteredPoints.length
                          ? _scrubIndex
                          : null;

                      int nearestByX(double dx) {
                        var bestIdx = 0;
                        var bestDist = double.infinity;
                        for (var i = 0; i < geometry.coords.length; i++) {
                          final dist = (geometry.coords[i].dx - dx).abs();
                          if (dist < bestDist) {
                            bestDist = dist;
                            bestIdx = i;
                          }
                        }
                        return bestIdx;
                      }

                      void updateScrub(Offset localPos) {
                        if (geometry.coords.isEmpty) return;
                        final idx = nearestByX(localPos.dx);
                        if (idx != _scrubIndex) {
                          HapticFeedback.selectionClick();
                          setState(() => _scrubIndex = idx);
                        }
                      }

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (details) =>
                            updateScrub(details.localPosition),
                        onHorizontalDragUpdate: (details) =>
                            updateScrub(details.localPosition),
                        onLongPressStart: (details) =>
                            updateScrub(details.localPosition),
                        onLongPressMoveUpdate: (details) =>
                            updateScrub(details.localPosition),
                        onTapUp: (details) {
                          final tap = details.localPosition;
                          int? directDotIdx;
                          double bestDist = 24.0;
                          for (var i = 0; i < geometry.coords.length; i++) {
                            final dist = (geometry.coords[i] - tap).distance;
                            if (dist <= bestDist) {
                              bestDist = dist;
                              directDotIdx = i;
                            }
                          }
                          if (directDotIdx != null) {
                            HapticFeedback.selectionClick();
                            if (widget.onTapPoint != null &&
                                (_scrubIndex == null ||
                                    _scrubIndex == directDotIdx)) {
                              setState(() => _scrubIndex = directDotIdx);
                              widget.onTapPoint!(
                                filteredPoints[directDotIdx].$1,
                              );
                            } else {
                              setState(() => _scrubIndex = directDotIdx);
                            }
                          } else {
                            final nearest = nearestByX(tap.dx);
                            HapticFeedback.selectionClick();
                            setState(() {
                              _scrubIndex = _scrubIndex == nearest
                                  ? null
                                  : nearest;
                            });
                          }
                        },
                        child: CustomPaint(
                          size: chartSize,
                          painter: _WeightChartPainter(
                            points: filteredPoints,
                            geometry: geometry,
                            showDots: _showDots,
                            selectedIndex: activeScrubIndex,
                            weightUnit: widget.weightUnit,
                            formatDate: s.shortDate,
                            lineColor: AppColors.peach,
                            labelColor: subtextColor,
                            gridColor: onSurface.withValues(alpha: 0.12),
                            tooltipBgColor: isDark
                                ? const Color(0xFF2E2A26)
                                : Colors.white,
                            tooltipTextColor: onSurface,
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

class _SensibleAxisScale {
  const _SensibleAxisScale({
    required this.min,
    required this.max,
    required this.ticks,
  });

  final double min;
  final double max;
  final List<double> ticks;
}

_SensibleAxisScale _computeSensibleWeightAxis(
  List<double> values, {
  required Pet? pet,
  required String weightUnit,
}) {
  if (values.isEmpty) {
    return const _SensibleAxisScale(min: 0, max: 5, ticks: [0, 1, 2, 3, 4, 5]);
  }

  final isLb = weightUnit == 'lb';
  final dataMin = values.reduce(math.min);
  final dataMax = values.reduce(math.max);
  final maxKg = isLb ? dataMax / 2.20462 : dataMax;
  final species = (pet?.species ?? '').trim().toLowerCase();

  // Choose a sensible minimum Y-axis span so small daily fluctuations do not
  // look exaggerated (e.g. a small cat displays a 4 kg range such as 1–5 kg).
  double minSpanKg;
  if (species == 'hamster' ||
      species == 'bird' ||
      species == 'fish' ||
      maxKg < 1.2) {
    minSpanKg = 1.0;
  } else if (species == 'cat' || species == 'rabbit' || maxKg <= 7.0) {
    minSpanKg = 4.0;
  } else if (maxKg <= 20.0) {
    minSpanKg = 8.0;
  } else {
    minSpanKg = 12.0;
  }

  final minSpan = isLb ? minSpanKg * 2.0 : minSpanKg;
  final dataSpan = dataMax - dataMin;
  final targetSpan = math.max(dataSpan * 1.35, minSpan);

  const steps = <double>[0.25, 0.5, 1.0, 2.0, 2.5, 5.0, 10.0, 20.0];
  var step = steps.last;
  for (final candidate in steps) {
    if (targetSpan / candidate <= 4.5) {
      step = candidate;
      break;
    }
  }

  final mid = (dataMin + dataMax) / 2;
  final centerTick = (mid / step).round() * step;
  var axisMin = math.max(0.0, centerTick - 2 * step);
  var axisMax = axisMin + 4 * step;

  // Ensure all data points sit comfortably inside the axis bounds.
  while (dataMin < axisMin && axisMin > 0) {
    axisMin = math.max(0.0, axisMin - step);
  }
  while (dataMax > axisMax) {
    axisMax += step;
  }
  if (axisMax - axisMin < 4 * step) {
    axisMax = axisMin + 4 * step;
  }

  // Keep tick count compact (max 6 ticks) if data grew very widely.
  while (((axisMax - axisMin) / step).round() > 5) {
    final nextIdx = steps.indexOf(step) + 1;
    if (nextIdx >= steps.length) break;
    step = steps[nextIdx];
    axisMin = math.max(0.0, (dataMin / step).floor() * step);
    axisMax = (dataMax / step).ceil() * step;
    if (axisMax - axisMin < 4 * step) {
      axisMax = axisMin + 4 * step;
    }
  }

  final tickCount = ((axisMax - axisMin) / step).round();
  final ticks = <double>[
    for (var i = 0; i <= tickCount; i++)
      double.parse((axisMin + i * step).toStringAsFixed(2)),
  ];

  return _SensibleAxisScale(min: ticks.first, max: ticks.last, ticks: ticks);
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
  final _SensibleAxisScale axis;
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
  required Pet? pet,
  required String weightUnit,
}) {
  const leftPad = 38.0;
  const rightPad = 12.0;
  const topPad = 28.0;
  const bottomPad = 24.0;

  final chartWidth = math.max(1.0, size.width - leftPad - rightPad);
  final chartHeight = math.max(1.0, size.height - topPad - bottomPad);

  final axis = _computeSensibleWeightAxis(
    [for (final p in points) p.$2],
    pet: pet,
    weightUnit: weightUnit,
  );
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
    required this.selectedIndex,
    required this.weightUnit,
    required this.formatDate,
    required this.lineColor,
    required this.labelColor,
    required this.gridColor,
    required this.tooltipBgColor,
    required this.tooltipTextColor,
  });

  final List<(Event, double)> points;
  final _ChartGeometry geometry;
  final bool showDots;
  final int? selectedIndex;
  final String weightUnit;
  final String Function(DateTime date) formatDate;
  final Color lineColor;
  final Color labelColor;
  final Color gridColor;
  final Color tooltipBgColor;
  final Color tooltipTextColor;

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

    if (selectedIndex != null &&
        selectedIndex! >= 0 &&
        selectedIndex! < coords.length) {
      final idx = selectedIndex!;
      final c = coords[idx];
      final ev = points[idx].$1;

      final guidePaint = Paint()
        ..color = lineColor.withValues(alpha: 0.55)
        ..strokeWidth = 1.5;
      canvas.drawLine(
        Offset(c.dx, topPad),
        Offset(c.dx, topPad + chartHeight),
        guidePaint,
      );

      canvas.drawCircle(
        c,
        10,
        Paint()..color = lineColor.withValues(alpha: 0.25),
      );
      canvas.drawCircle(c, 6, Paint()..color = lineColor);
      canvas.drawCircle(
        c,
        6,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2.2
          ..style = PaintingStyle.stroke,
      );

      final tooltipLabel =
          '${formatWeightValue(ev.value!, weightUnit)} • ${formatDate(ev.occurredAt)}';
      final tp = TextPainter(
        text: TextSpan(
          text: tooltipLabel,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: tooltipTextColor,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();

      const padH = 9.0;
      const padV = 4.0;
      final pillW = tp.width + padH * 2;
      final pillH = tp.height + padV * 2;
      final pillX = (c.dx - pillW / 2)
          .clamp(leftPad, math.max(leftPad, leftPad + chartWidth - pillW))
          .toDouble();
      final pillY = math.max(0.0, topPad - pillH - 4);
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(pillX, pillY, pillW, pillH),
        const Radius.circular(10),
      );

      canvas.drawRRect(
        pillRect,
        Paint()..color = tooltipBgColor.withValues(alpha: 0.94),
      );
      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = lineColor.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      tp.paint(canvas, Offset(pillX + padH, pillY + padV));
    }

    final dateIndices = coords.length == 1 ? [0] : [0, coords.length - 1];
    for (final idx in dateIndices) {
      final label = formatDate(points[idx].$1.occurredAt);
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
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.weightUnit != weightUnit ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.labelColor != labelColor ||
        oldDelegate.gridColor != gridColor;
  }
}

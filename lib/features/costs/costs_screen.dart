import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/event_type_style.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/app_skeleton.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../../domain/activity_subcategory.dart';
import '../../domain/currency.dart';
import '../../domain/event_display.dart';
import '../../domain/presets.dart';
import '../events/add_event_form_sheet.dart';

/// Screen 11: Costs — live monthly & lifetime totals plus multi-pet / species filters.
class CostsScreen extends ConsumerStatefulWidget {
  const CostsScreen({
    super.key,
    required this.selectedPetId,
    required this.onAddExpense,
  });

  final String? selectedPetId;
  final VoidCallback onAddExpense;

  @override
  ConsumerState<CostsScreen> createState() => _CostsScreenState();
}

enum _CostPeriod { monthly, yearly }

enum _CostTab { record, graph }

class _CostsScreenState extends ConsumerState<CostsScreen> {
  _CostPeriod _period = _CostPeriod.monthly;
  _CostTab _tab = _CostTab.record;
  bool _showDots = true;
  final Set<String> _selectedSubcategories = <String>{};
  final Set<EventType> _selectedTypes = <EventType>{};
  late DateTime _focusedMonth;
  late int _focusedYear;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
    _focusedYear = now.year;
  }

  void _shiftPeriod(int delta) {
    setState(() {
      if (_period == _CostPeriod.monthly) {
        _focusedMonth = DateTime(
          _focusedMonth.year,
          _focusedMonth.month + delta,
          1,
        );
        _focusedYear = _focusedMonth.year;
      } else {
        _focusedYear += delta;
        _focusedMonth = DateTime(_focusedYear, _focusedMonth.month, 1);
      }
    });
  }

  Future<void> _pickPeriodDate() async {
    final s = ref.read(stringsProvider);
    if (_period == _CostPeriod.monthly) {
      final picked = await showDialog<DateTime>(
        context: context,
        builder: (_) =>
            _CostMonthPickerDialog(s: s, selectedMonth: _focusedMonth),
      );
      if (picked != null && mounted) {
        setState(() {
          _focusedMonth = DateTime(picked.year, picked.month, 1);
          _focusedYear = picked.year;
        });
      }
    } else {
      final pickedYear = await showDialog<int>(
        context: context,
        builder: (_) => _CostYearPickerDialog(selectedYear: _focusedYear),
      );
      if (pickedYear != null && mounted) {
        setState(() {
          _focusedYear = pickedYear;
          _focusedMonth = DateTime(pickedYear, _focusedMonth.month, 1);
        });
      }
    }
  }

  Future<void> _openCostFilter(
    AppStrings s,
    Map<EventType, List<ActivitySubcategory>> customSubcategories,
  ) async {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final draft = Set<String>.from(_selectedSubcategories);
    final draftTypes = Set<EventType>.from(_selectedTypes);
    const filterableTypes = <EventType>[
      EventType.expense,
      EventType.medication,
      EventType.vetVisit,
      EventType.vaccine,
    ];

    final applied = await showModalBottomSheet<_CostFilterSelection>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final selectedType = draftTypes.isEmpty ? null : draftTypes.first;
          final selectedPresets = selectedType == null
              ? const <Preset>[]
              : presets.where((preset) => preset.type == selectedType).toList();
          final selectedCustomSubcategories = selectedType == null
              ? const <ActivitySubcategory>[]
              : (customSubcategories[selectedType] ??
                    const <ActivitySubcategory>[]);
          final sheetColor = isDark
              ? const Color(0xFF221F1C).withValues(alpha: 0.92)
              : Colors.white.withValues(alpha: 0.92);
          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: 18,
                sigmaY: 18,
                tileMode: TileMode.clamp,
              ),
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(sheetCtx).size.height * 0.78,
                ),
                decoration: BoxDecoration(
                  color: sheetColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(32),
                  ),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(
                        alpha: isDark ? 0.18 : 0.78,
                      ),
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: onSurface.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.isThai
                                        ? 'กรองค่าใช้จ่าย'
                                        : 'Filter expenses',
                                    style: AppTheme.headingStyle(
                                      fontSize: 22,
                                      color: onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: s.isThai ? 'ปิด' : 'Close',
                              onPressed: () => Navigator.of(sheetCtx).pop(),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.isThai ? 'หมวดหมู่หลัก' : 'Category',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 8),
                              GridView.count(
                                crossAxisCount: 2,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                                childAspectRatio: 4.0,
                                children: [
                                  for (final type in filterableTypes)
                                    PressableScale(
                                      onTap: () => setSheetState(() {
                                        final wasSelected = draftTypes.contains(
                                          type,
                                        );
                                        draftTypes.clear();
                                        draft.clear();
                                        if (!wasSelected) draftTypes.add(type);
                                      }),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: draftTypes.contains(type)
                                              ? eventTypeStyle(type).tile
                                              : (isDark
                                                    ? Colors.white.withValues(
                                                        alpha: 0.10,
                                                      )
                                                    : Colors.white.withValues(
                                                        alpha: 0.6,
                                                      )),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: draftTypes.contains(type)
                                                ? AppColors.ink.withValues(
                                                    alpha: 0.35,
                                                  )
                                                : Colors.white.withValues(
                                                    alpha: isDark ? 0.20 : 0.85,
                                                  ),
                                            width: draftTypes.contains(type)
                                                ? 1.5
                                                : 1,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            EventTypeIcon(
                                              type: type,
                                              size: 16,
                                              color: draftTypes.contains(type)
                                                  ? AppColors.ink
                                                  : onSurface,
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                s.eventTypeLabel(type),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.center,
                                                style: theme
                                                    .textTheme
                                                    .labelMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          draftTypes.contains(
                                                            type,
                                                          )
                                                          ? AppColors.ink
                                                          : onSurface,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 20),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      s.eventSubcategoryLabel,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.8,
                                          ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => setSheetState(() {
                                      draft.clear();
                                      draftTypes.clear();
                                    }),
                                    child: Text(
                                      s.isThai ? 'ล้างทั้งหมด' : 'Clear all',
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              if (selectedType == null)
                                Text(
                                  s.isThai
                                      ? 'เลือกหมวดหมู่หลักก่อน เพื่อแสดงหมวดหมู่ย่อย'
                                      : 'Choose a category to see its subcategories.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                )
                              else
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    ChoiceChip(
                                      label: Text(
                                        s.isThai ? 'ทั้งหมด' : 'All',
                                        style: theme.textTheme.labelSmall,
                                      ),
                                      selected: draft.isEmpty,
                                      showCheckmark: false,
                                      visualDensity: VisualDensity.compact,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      selectedColor: eventTypeStyle(
                                        selectedType,
                                      ).tile,
                                      onSelected: (_) =>
                                          setSheetState(draft.clear),
                                    ),
                                    for (final preset in selectedPresets)
                                      ChoiceChip(
                                        label: Text(
                                          preset.displayLabel(isThai: s.isThai),
                                          style: theme.textTheme.labelSmall,
                                        ),
                                        selected: draft.contains(
                                          preset.subcategoryId,
                                        ),
                                        showCheckmark: false,
                                        visualDensity: VisualDensity.compact,
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        selectedColor: eventTypeStyle(
                                          selectedType,
                                        ).tile,
                                        onSelected: (_) => setSheetState(() {
                                          if (!draft.remove(
                                            preset.subcategoryId,
                                          )) {
                                            draft.add(preset.subcategoryId);
                                          }
                                        }),
                                      ),
                                    for (final item
                                        in selectedCustomSubcategories)
                                      ChoiceChip(
                                        label: Text(
                                          item.displayName(isThai: s.isThai),
                                          style: theme.textTheme.labelSmall,
                                        ),
                                        selected: draft.contains(item.id),
                                        showCheckmark: false,
                                        visualDensity: VisualDensity.compact,
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        selectedColor: eventTypeStyle(
                                          selectedType,
                                        ).tile,
                                        onSelected: (_) => setSheetState(() {
                                          if (!draft.remove(item.id)) {
                                            draft.add(item.id);
                                          }
                                        }),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.of(sheetCtx).pop(
                                  const _CostFilterSelection(
                                    types: <EventType>{},
                                    subcategories: <String>{},
                                  ),
                                ),
                                child: Text(
                                  s.isThai ? 'แสดงทั้งหมด' : 'Show all',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.peach,
                                  foregroundColor: AppColors.ink,
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                onPressed: () => Navigator.of(sheetCtx).pop(
                                  _CostFilterSelection(
                                    types: draftTypes,
                                    subcategories: draft,
                                  ),
                                ),
                                child: Text(
                                  s.isThai ? 'ใช้ตัวกรอง' : 'Apply filter',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    if (applied != null && mounted) {
      setState(() {
        _selectedSubcategories
          ..clear()
          ..addAll(applied.subcategories);
        _selectedTypes
          ..clear()
          ..addAll(applied.types);
      });
    }
  }

  /// Line chart (selected period vs the previous one) plus category and
  /// subcategory shares of the selected period, as percentages.
  List<Widget> _buildGraphChildren({
    required ThemeData theme,
    required AppStrings s,
    required List<Event> allExpenses,
    required List<Event> periodExpenses,
  }) {
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    if (allExpenses.isEmpty) {
      return [
        EmptyState(
          icon: Icons.show_chart,
          message: s.noExpensesYet,
          actionLabel: s.logExpense,
          onAction: widget.onAddExpense,
        ),
      ];
    }

    final now = DateTime.now();
    final monthly = _period == _CostPeriod.monthly;
    final List<double> current;
    final List<double> previous;
    final List<int> currentMarkerIndices;
    final List<int> previousMarkerIndices;
    final int xCount;
    final int labelStep;
    final String Function(int) xLabel;
    final String currentLabel;
    final String previousLabel;

    if (monthly) {
      final prevMonth = DateTime(
        _focusedMonth.year,
        _focusedMonth.month - 1,
        1,
      );
      final daysCurrent = DateTime(
        _focusedMonth.year,
        _focusedMonth.month + 1,
        0,
      ).day;
      final daysPrevious = DateTime(prevMonth.year, prevMonth.month + 1, 0).day;
      List<double> cumulative(DateTime month, int days, int upTo) {
        final perDay = List<double>.filled(days, 0);
        for (final e in allExpenses) {
          if (e.occurredAt.year == month.year &&
              e.occurredAt.month == month.month) {
            perDay[e.occurredAt.day - 1] += e.amountMinor!.toDouble();
          }
        }
        final out = <double>[];
        var running = 0.0;
        for (var d = 0; d < upTo; d++) {
          running += perDay[d];
          out.add(running);
        }
        return out;
      }

      final isCurrentMonth =
          _focusedMonth.year == now.year && _focusedMonth.month == now.month;
      final currentDays = isCurrentMonth ? now.day : daysCurrent;
      current = cumulative(_focusedMonth, daysCurrent, currentDays);
      previous = cumulative(prevMonth, daysPrevious, daysPrevious);
      currentMarkerIndices =
          allExpenses
              .where(
                (e) =>
                    e.occurredAt.year == _focusedMonth.year &&
                    e.occurredAt.month == _focusedMonth.month &&
                    e.occurredAt.day <= currentDays,
              )
              .map((e) => e.occurredAt.day - 1)
              .toSet()
              .toList()
            ..sort();
      previousMarkerIndices =
          allExpenses
              .where(
                (e) =>
                    e.occurredAt.year == prevMonth.year &&
                    e.occurredAt.month == prevMonth.month,
              )
              .map((e) => e.occurredAt.day - 1)
              .toSet()
              .toList()
            ..sort();
      xCount = daysCurrent > daysPrevious ? daysCurrent : daysPrevious;
      labelStep = 5;
      xLabel = (i) => '${i + 1}';
      currentLabel =
          '${s.shortMonthName(_focusedMonth.month)} ${_focusedMonth.year}';
      previousLabel = '${s.shortMonthName(prevMonth.month)} ${prevMonth.year}';
    } else {
      List<double> perMonth(int year, int upTo) {
        final totals = List<double>.filled(12, 0);
        for (final e in allExpenses) {
          if (e.occurredAt.year == year) {
            totals[e.occurredAt.month - 1] += e.amountMinor!.toDouble();
          }
        }
        return totals.sublist(0, upTo);
      }

      final currentMonths = _focusedYear == now.year ? now.month : 12;
      current = perMonth(_focusedYear, currentMonths);
      previous = perMonth(_focusedYear - 1, 12);
      currentMarkerIndices =
          allExpenses
              .where(
                (e) =>
                    e.occurredAt.year == _focusedYear &&
                    e.occurredAt.month <= currentMonths,
              )
              .map((e) => e.occurredAt.month - 1)
              .toSet()
              .toList()
            ..sort();
      previousMarkerIndices =
          allExpenses
              .where((e) => e.occurredAt.year == _focusedYear - 1)
              .map((e) => e.occurredAt.month - 1)
              .toSet()
              .toList()
            ..sort();
      xCount = 12;
      labelStep = 1;
      xLabel = (i) => s.shortMonthName(i + 1);
      currentLabel = '$_focusedYear';
      previousLabel = '${_focusedYear - 1}';
    }

    final currentColor = AppColors.ctaEnd;
    final previousColor = onSurface.withValues(alpha: 0.35);

    final totalMinor = periodExpenses.fold<int>(
      0,
      (a, e) => a + e.amountMinor!,
    );

    final byType = <EventType, double>{};
    for (final e in periodExpenses) {
      byType[e.type] = (byType[e.type] ?? 0) + e.amountMinor!;
    }
    final categoryOrder = <EventType>[
      EventType.expense,
      EventType.medication,
      EventType.vetVisit,
      EventType.vaccine,
    ];
    final typeRows = <_CostShareRow>[
      for (final type in categoryOrder)
        if ((byType[type] ?? 0) > 0)
          _CostShareRow(
            label: s.eventTypeLabel(type),
            amountMinor: byType[type]!.round(),
            fraction: totalMinor == 0 ? 0 : byType[type]! / totalMinor,
            icon: switch (type) {
              EventType.expense => Icons.payments_rounded,
              EventType.medication => Icons.medication_rounded,
              EventType.vetVisit => Icons.medical_services_rounded,
              EventType.vaccine => Icons.vaccines_rounded,
              _ => Icons.category_rounded,
            },
          ),
    ];

    List<_CostShareRow> withWholePercentages(List<_CostShareRow> rows) {
      if (rows.isEmpty) return rows;
      final totalWeight = rows.fold<double>(
        0,
        (sum, row) => sum + row.fraction,
      );
      if (totalWeight <= 0) {
        return [for (final row in rows) row.copyWith(percentage: 0)];
      }
      final exact = [for (final row in rows) row.fraction / totalWeight * 100];
      final whole = [for (final value in exact) value.floor()];
      final remainder = 100 - whole.fold<int>(0, (sum, value) => sum + value);
      final order = List<int>.generate(rows.length, (i) => i)
        ..sort((a, b) => (exact[b] - whole[b]).compareTo(exact[a] - whole[a]));
      for (var i = 0; i < remainder && i < order.length; i++) {
        whole[order[i]]++;
      }
      return [
        for (var i = 0; i < rows.length; i++)
          rows[i].copyWith(percentage: whole[i]),
      ];
    }

    final balancedTypeRows = withWholePercentages(typeRows);

    const noSubcategoryKey = '__none__';
    final bySub = <String, double>{};
    final subLabels = <String, String>{};
    for (final e in periodExpenses) {
      final ids = splitSubcategoryIds(e.subcategoryId);
      if (ids.isEmpty) {
        bySub[noSubcategoryKey] =
            (bySub[noSubcategoryKey] ?? 0) + e.amountMinor!;
        subLabels[noSubcategoryKey] = s.isThai
            ? 'ไม่ระบุหมวดหมู่ย่อย'
            : 'No subcategory';
        continue;
      }
      // An event with several subcategories splits its amount equally.
      final share = e.amountMinor! / ids.length;
      for (final id in ids) {
        bySub[id] = (bySub[id] ?? 0) + share;
        subLabels.putIfAbsent(id, () {
          final preset = presetForSubcategoryId(id);
          if (preset != null) return preset.displayLabel(isThai: s.isThai);
          return ids.length == 1 ? e.title : id.replaceAll('_', ' ');
        });
      }
    }
    var subRows = <_CostShareRow>[
      for (final entry in bySub.entries)
        _CostShareRow(
          label: subLabels[entry.key] ?? entry.key,
          amountMinor: entry.value.round(),
          fraction: totalMinor == 0 ? 0 : entry.value / totalMinor,
        ),
    ]..sort((a, b) => b.amountMinor.compareTo(a.amountMinor));
    if (subRows.length > 8) {
      final tail = subRows.sublist(7);
      subRows = [
        ...subRows.sublist(0, 7),
        _CostShareRow(
          label: s.isThai ? 'อื่นๆ' : 'Other',
          amountMinor: tail.fold<int>(0, (a, r) => a + r.amountMinor),
          fraction: tail.fold<double>(0, (a, r) => a + r.fraction),
        ),
      ];
    }
    subRows = withWholePercentages(subRows);

    return [
      FadeSlideIn(
        child: GlassSurface(
          borderRadius: 24,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      monthly
                          ? (s.isThai
                                ? 'สะสมรายวัน เทียบเดือนก่อน'
                                : 'Daily running total vs last month')
                          : (s.isThai
                                ? 'รายเดือน เทียบปีก่อน'
                                : 'Monthly totals vs last year'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: subtextColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  _CostDotsToggleChip(
                    label: s.weightDotsLabel,
                    selected: _showDots,
                    isDark: theme.brightness == Brightness.dark,
                    onTap: () => setState(() => _showDots = !_showDots),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 190,
                child: LayoutBuilder(
                  builder: (_, constraints) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) {
                      if (!_showDots) return;
                      const leftInset = 40.0;
                      const rightInset = 10.0;
                      final plotWidth = constraints.maxWidth;
                      final usableWidth = plotWidth - leftInset - rightInset;
                      if (usableWidth <= 0 || current.isEmpty) return;
                      final ratio =
                          ((details.localPosition.dx - leftInset) / usableWidth)
                              .clamp(0.0, 1.0);
                      final index = (ratio * (xCount - 1)).round().clamp(
                        0,
                        current.length - 1,
                      );
                      final currentValue = current[index].round();
                      final previousValue = index < previous.length
                          ? previous[index].round()
                          : 0;
                      final isDark = theme.brightness == Brightness.dark;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            duration: const Duration(seconds: 3),
                            backgroundColor: isDark
                                ? const Color(0xFF302B27)
                                : theme.colorScheme.inverseSurface,
                            content: Text(
                              '${xLabel(index)} • ${s.isThai ? 'ปัจจุบัน' : 'Current'}: ${formatThb(currentValue)}'
                              '  |  ${s.isThai ? 'ก่อนหน้า' : 'Previous'}: ${formatThb(previousValue)}',
                              style: TextStyle(
                                color: isDark
                                    ? Colors.white
                                    : theme.colorScheme.onInverseSurface,
                              ),
                            ),
                          ),
                        );
                    },
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _CostLineChartPainter(
                        current: current,
                        previous: previous,
                        currentMarkerIndices: currentMarkerIndices,
                        previousMarkerIndices: previousMarkerIndices,
                        showDots: _showDots,
                        rotateXLabels: !monthly,
                        xCount: xCount,
                        labelStep: labelStep,
                        xLabel: xLabel,
                        currentColor: currentColor,
                        previousColor: previousColor,
                        textColor: subtextColor,
                        gridColor: onSurface.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _CostLegendDot(color: currentColor, label: currentLabel),
                  const SizedBox(width: 16),
                  _CostLegendDot(color: previousColor, label: previousLabel),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      if (periodExpenses.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: Text(
              s.noExpensesYet,
              style: theme.textTheme.bodyMedium?.copyWith(color: subtextColor),
            ),
          ),
        )
      else ...[
        _CostBreakdownCard(
          title: s.isThai ? 'สัดส่วนตามหมวดหมู่' : 'Share by category',
          rows: balancedTypeRows,
          showCategoryCapsules: true,
        ),
        const SizedBox(height: 14),
        _CostBreakdownCard(
          title: s.isThai ? 'สัดส่วนตามหมวดหมู่ย่อย' : 'Share by subcategory',
          rows: subRows,
        ),
      ],
    ];
  }

  Future<void> _openExpenseDetail(Event event, Pet? pet) async {
    final s = ref.read(stringsProvider);
    final action = await showModalBottomSheet<_ExpenseAction>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (sheetCtx) => _ExpenseDetailSheet(event: event, pet: pet, s: s),
    );
    if (action == null || !mounted) return;
    if (action == _ExpenseAction.edit) {
      await showAddEventFormSheet(
        context,
        type: event.type,
        existingEvent: event,
      );
    } else if (action == _ExpenseAction.delete) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: Text(s.deleteEventConfirmTitle),
          content: Text(s.deleteEventConfirmBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.overdue),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(s.delete),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await ref.read(appDatabaseProvider).softDeleteEventGroup(event);
      HapticFeedback.lightImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final petsAsync = ref.watch(petsStreamProvider);
    final eventsAsync = ref.watch(timelineStreamProvider(widget.selectedPetId));
    final customSubcategoriesByType = <EventType, List<ActivitySubcategory>>{
      for (final type in const [
        EventType.expense,
        EventType.medication,
        EventType.vetVisit,
        EventType.vaccine,
      ])
        type:
            ref.watch(activitySubcategoriesStreamProvider(type)).valueOrNull ??
            const <ActivitySubcategory>[],
    };
    if ((petsAsync.isLoading && !petsAsync.hasValue) ||
        (eventsAsync.isLoading && !eventsAsync.hasValue)) {
      return const ListLoadingSkeleton();
    }
    final pets = petsAsync.valueOrNull ?? const <Pet>[];
    final events = eventsAsync.valueOrNull ?? const <Event>[];

    final petById = {for (final pet in pets) pet.id: pet};
    final allExpenses = events
        .where(
          (e) =>
              e.amountMinor != null &&
              e.amountMinor! > 0 &&
              (_selectedTypes.isEmpty || _selectedTypes.contains(e.type)) &&
              (_selectedSubcategories.isEmpty ||
                  splitSubcategoryIds(e.subcategoryId)
                      .any(_selectedSubcategories.contains)),
        )
        .toList();

    final periodExpenses = allExpenses.where((e) {
      if (_period == _CostPeriod.monthly) {
        return e.occurredAt.year == _focusedMonth.year &&
            e.occurredAt.month == _focusedMonth.month;
      }
      return e.occurredAt.year == _focusedYear;
    }).toList();

    final now = DateTime.now();
    final periodMinor = periodExpenses.fold<int>(
      0,
      (sum, e) => sum + e.amountMinor!,
    );
    final yearMinor = allExpenses
        .where((e) => e.occurredAt.year == _focusedYear)
        .fold<int>(0, (sum, e) => sum + e.amountMinor!);
    final monthsInFocusedYear = _focusedYear == now.year ? now.month : 12;
    final monthlyAvgMinor = yearMinor == 0
        ? 0
        : (yearMinor / monthsInFocusedYear).round();
    final lifetimeMinor = allExpenses.fold<int>(
      0,
      (sum, e) => sum + e.amountMinor!,
    );
    final activeYears = {for (final e in allExpenses) e.occurredAt.year};
    final yearlyAvgMinor = activeYears.isEmpty
        ? 0
        : (lifetimeMinor / activeYears.length).round();

    final periodLabel = _period == _CostPeriod.monthly
        ? '${s.shortMonthName(_focusedMonth.month)} ${_focusedMonth.year}'
        : '$_focusedYear';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 112),
      children: [
        FadeSlideIn(
          child: GlassSurface(
            borderRadius: 24,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 146,
                      child: GlassSegmentedControl<_CostPeriod>(
                        height: 36,
                        borderRadius: 18,
                        padding: const EdgeInsets.all(4),
                        fontSize: 12,
                        enableBlur: false,
                        options: const [
                          _CostPeriod.monthly,
                          _CostPeriod.yearly,
                        ],
                        selected: _period,
                        labelBuilder: (p) => p == _CostPeriod.monthly
                            ? s.costsMonthly
                            : s.costsYearly,
                        onChanged: (p) => setState(() => _period = p),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _shiftPeriod(-1),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.chevron_left,
                                size: 20,
                                color: onSurface,
                              ),
                            ),
                          ),
                          Flexible(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: _pickPeriodDate,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    periodLabel,
                                    maxLines: 1,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _shiftPeriod(1),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.chevron_right,
                                size: 20,
                                color: onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  formatThb(periodMinor),
                  style: AppTheme.headingStyle(fontSize: 32, color: onSurface),
                ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  thickness: 0.6,
                  color: onSurface.withValues(alpha: 0.10),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _SummaryStat(
                        label: s.monthlyAverageLabel,
                        value: formatThb(monthlyAvgMinor),
                      ),
                    ),
                    Expanded(
                      child: _SummaryStat(
                        label: s.yearlyAverageLabel,
                        value: formatThb(yearlyAvgMinor),
                      ),
                    ),
                    Expanded(
                      child: _SummaryStat(
                        label: s.allTime,
                        value: formatThb(lifetimeMinor),
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: GlassSegmentedControl<_CostTab>(
                height: 34,
                borderRadius: 17,
                padding: const EdgeInsets.all(3),
                fontSize: 12,
                enableBlur: false,
                options: const [_CostTab.record, _CostTab.graph],
                selected: _tab,
                labelBuilder: (t) => t == _CostTab.record
                    ? (s.isThai ? 'บันทึก' : 'Record')
                    : (s.isThai ? 'กราฟ' : 'Graph'),
                onChanged: (t) => setState(() => _tab = t),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 34,
              height: 34,
              child: Container(
                decoration: BoxDecoration(
                  color:
                      _selectedTypes.isNotEmpty ||
                          _selectedSubcategories.isNotEmpty
                      ? AppColors.ctaEnd.withValues(alpha: 0.16)
                      : onSurface.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: IconButton(
                  tooltip: s.isThai ? 'ตัวกรอง' : 'Filter',
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                  onPressed: () =>
                      _openCostFilter(s, customSubcategoriesByType),
                  icon: Icon(
                    Icons.filter_alt,
                    size: 18,
                    color:
                        _selectedTypes.isNotEmpty ||
                            _selectedSubcategories.isNotEmpty
                        ? AppColors.ctaEnd
                        : onSurface,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_tab == _CostTab.graph)
          ..._buildGraphChildren(
            theme: theme,
            s: s,
            allExpenses: allExpenses,
            periodExpenses: periodExpenses,
          )
        else if (periodExpenses.isEmpty) ...[
          EmptyState(
            icon: Icons.receipt_long_outlined,
            message: s.noExpensesYet,
            actionLabel: s.logExpense,
            onAction: widget.onAddExpense,
          ),
        ] else ...[
          const SizedBox(height: 10),
          for (var i = 0; i < periodExpenses.length; i++)
            FadeSlideIn(
              delay: Duration(milliseconds: (i * 35).clamp(0, 210)),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PressableScale(
                  onTap: () => _openExpenseDetail(
                    periodExpenses[i],
                    petById[periodExpenses[i].petId],
                  ),
                  child: GlassSurface(
                    borderRadius: 20,
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        PetAvatarArt(
                          species:
                              petById[periodExpenses[i].petId]?.species ??
                              'dog',
                          photoRef: petById[periodExpenses[i].petId]?.photoRef,
                          size: 44,
                          borderRadius: 14,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                localizedEventTitle(periodExpenses[i], s),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${s.shortDate(periodExpenses[i].occurredAt)} • ${petById[periodExpenses[i].petId]?.name ?? ''}${periodExpenses[i].subcategoryId != null ? ' • ${subcategoryNameForId(periodExpenses[i].subcategoryId!, isThai: s.isThai)}' : ''}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: subtextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          formatThb(periodExpenses[i].amountMinor!),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _CostMonthPickerDialog extends StatefulWidget {
  const _CostMonthPickerDialog({required this.s, required this.selectedMonth});

  final AppStrings s;
  final DateTime selectedMonth;

  @override
  State<_CostMonthPickerDialog> createState() => _CostMonthPickerDialogState();
}

class _CostMonthPickerDialogState extends State<_CostMonthPickerDialog> {
  static const int _initialPage = 1000;
  late final int _baseYear;
  late final PageController _pageController;
  late int _displayYear;

  @override
  void initState() {
    super.initState();
    _baseYear = widget.selectedMonth.year;
    _displayYear = _baseYear;
    _pageController = PageController(initialPage: _initialPage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _shiftYear(int delta) {
    final current = _pageController.page?.round() ?? _initialPage;
    _pageController.animateToPage(
      current + delta,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final now = DateTime.now();

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: () => _shiftYear(-1),
            icon: Icon(Icons.chevron_left, color: onSurface),
          ),
          Text(
            '$_displayYear',
            style: AppTheme.headingStyle(fontSize: 20, color: onSurface),
          ),
          IconButton(
            onPressed: () => _shiftYear(1),
            icon: Icon(Icons.chevron_right, color: onSurface),
          ),
        ],
      ),
      content: SizedBox(
        width: 280,
        height: 156,
        child: PageView.builder(
          controller: _pageController,
          onPageChanged: (page) {
            setState(() => _displayYear = _baseYear + (page - _initialPage));
          },
          itemBuilder: (context, page) {
            final year = _baseYear + (page - _initialPage);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 12,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.45,
              ),
              itemBuilder: (context, index) {
                final month = index + 1;
                final isSelected =
                    widget.selectedMonth.year == year &&
                    widget.selectedMonth.month == month;
                final isCurrent = now.year == year && now.month == month;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () =>
                      Navigator.of(context).pop(DateTime(year, month, 1)),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.peach : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: isCurrent && !isSelected
                          ? Border.all(color: AppColors.peach, width: 1.4)
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      widget.s.shortMonthName(month),
                      maxLines: 1,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: isSelected || isCurrent
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSelected ? AppColors.ink : onSurface,
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _CostYearPickerDialog extends StatefulWidget {
  const _CostYearPickerDialog({required this.selectedYear});

  final int selectedYear;

  @override
  State<_CostYearPickerDialog> createState() => _CostYearPickerDialogState();
}

class _CostYearPickerDialogState extends State<_CostYearPickerDialog> {
  static const int _initialPage = 1000;
  static const int _pageSpan = 12;
  late final int _baseStartYear;
  late final PageController _pageController;
  late int _startYear;

  @override
  void initState() {
    super.initState();
    _baseStartYear = (widget.selectedYear ~/ _pageSpan) * _pageSpan;
    _startYear = _baseStartYear;
    _pageController = PageController(initialPage: _initialPage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _shiftDecade(int delta) {
    final current = _pageController.page?.round() ?? _initialPage;
    _pageController.animateToPage(
      current + delta,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final currentYear = DateTime.now().year;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: () => _shiftDecade(-1),
            icon: Icon(Icons.chevron_left, color: onSurface),
          ),
          Text(
            '$_startYear – ${_startYear + _pageSpan - 1}',
            style: AppTheme.headingStyle(fontSize: 19, color: onSurface),
          ),
          IconButton(
            onPressed: () => _shiftDecade(1),
            icon: Icon(Icons.chevron_right, color: onSurface),
          ),
        ],
      ),
      content: SizedBox(
        width: 280,
        height: 156,
        child: PageView.builder(
          controller: _pageController,
          onPageChanged: (page) {
            setState(
              () => _startYear =
                  _baseStartYear + (page - _initialPage) * _pageSpan,
            );
          },
          itemBuilder: (context, page) {
            final pageStart =
                _baseStartYear + (page - _initialPage) * _pageSpan;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _pageSpan,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.45,
              ),
              itemBuilder: (context, index) {
                final year = pageStart + index;
                final isSelected = year == widget.selectedYear;
                final isCurrent = year == currentYear;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(context).pop(year),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.peach : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: isCurrent && !isSelected
                          ? Border.all(color: AppColors.peach, width: 1.4)
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$year',
                      maxLines: 1,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: isSelected || isCurrent
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSelected ? AppColors.ink : onSurface,
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.value,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: AppTheme.headingStyle(
              fontSize: 15,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

const List<Color> _costPalette = <Color>[
  AppColors.ctaEnd,
  AppColors.secondary,
  Color(0xFF6C8EBF),
  Color(0xFFD9A441),
  Color(0xFF9B7BC9),
  Color(0xFF4FA3A5),
  Color(0xFFCB6B6B),
  Color(0xFF8A8F98),
];

class _CostFilterSelection {
  const _CostFilterSelection({
    required this.types,
    required this.subcategories,
  });

  final Set<EventType> types;
  final Set<String> subcategories;
}

class _CostShareRow {
  const _CostShareRow({
    required this.label,
    required this.amountMinor,
    required this.fraction,
    this.icon,
    this.percentage = 0,
  });

  final String label;
  final int amountMinor;
  final double fraction;
  final IconData? icon;
  final int percentage;

  _CostShareRow copyWith({int? percentage}) => _CostShareRow(
    label: label,
    amountMinor: amountMinor,
    fraction: fraction,
    icon: icon,
    percentage: percentage ?? this.percentage,
  );
}

class _CostDotsToggleChip extends StatelessWidget {
  const _CostDotsToggleChip({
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

class _CostLegendDot extends StatelessWidget {
  const _CostLegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _CostBreakdownCard extends StatelessWidget {
  const _CostBreakdownCard({
    required this.title,
    required this.rows,
    this.showCategoryCapsules = false,
  });

  final String title;
  final List<_CostShareRow> rows;
  final bool showCategoryCapsules;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    return GlassSurface(
      borderRadius: 24,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              color: subtextColor,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < rows.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: showCategoryCapsules ? 12 : 0,
                  vertical: showCategoryCapsules ? 10 : 0,
                ),
                decoration: showCategoryCapsules
                    ? BoxDecoration(
                        color: _costPalette[i % _costPalette.length].withValues(
                          alpha: 0.10,
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: _costPalette[i % _costPalette.length]
                              .withValues(alpha: 0.28),
                        ),
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (showCategoryCapsules) ...[
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: _costPalette[i % _costPalette.length]
                                  .withValues(alpha: 0.20),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              rows[i].icon ?? Icons.category_rounded,
                              size: 16,
                              color: _costPalette[i % _costPalette.length],
                            ),
                          ),
                          const SizedBox(width: 9),
                        ] else ...[
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: _costPalette[i % _costPalette.length],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            rows[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: onSurface,
                            ),
                          ),
                        ),
                        Text(
                          formatThb(rows[i].amountMinor),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: subtextColor,
                          ),
                        ),
                        SizedBox(
                          width: 56,
                          child: Text(
                            '${rows[i].percentage}%',
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: rows[i].fraction.clamp(0.0, 1.0).toDouble(),
                        minHeight: 6,
                        backgroundColor: onSurface.withValues(alpha: 0.08),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          _costPalette[i % _costPalette.length],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Dependency-free line chart: [current] and [previous] are plotted on the
/// same scale over [xCount] positions (values are in satang).
class _CostLineChartPainter extends CustomPainter {
  _CostLineChartPainter({
    required this.current,
    required this.previous,
    required this.currentMarkerIndices,
    required this.previousMarkerIndices,
    required this.showDots,
    required this.rotateXLabels,
    required this.xCount,
    required this.labelStep,
    required this.xLabel,
    required this.currentColor,
    required this.previousColor,
    required this.textColor,
    required this.gridColor,
  });

  final List<double> current;
  final List<double> previous;
  final List<int> currentMarkerIndices;
  final List<int> previousMarkerIndices;
  final bool showDots;
  final bool rotateXLabels;
  final int xCount;
  final int labelStep;
  final String Function(int) xLabel;
  final Color currentColor;
  final Color previousColor;
  final Color textColor;
  final Color gridColor;

  static double _niceMax(double v) {
    if (v <= 0) return 1;
    var mag = 1.0;
    while (mag * 10 <= v) {
      mag *= 10;
    }
    while (mag > v) {
      mag /= 10;
    }
    for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (v <= m * mag) return m * mag;
    }
    return 10 * mag;
  }

  static String _formatBahtAxis(double minor) {
    final value = (minor / 100).round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      if (i > 0 && (value.length - i) % 3 == 0) buffer.write(',');
      buffer.write(value[i]);
    }
    return buffer.toString();
  }

  void _text(
    Canvas canvas,
    String text,
    Offset anchor, {
    required bool centered,
    bool rightAligned = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: textColor, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = centered
        ? anchor.dx - painter.width / 2
        : rightAligned
        ? anchor.dx - painter.width
        : anchor.dx;
    painter.paint(canvas, Offset(dx, anchor.dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 40.0;
    const right = 10.0;
    const top = 10.0;
    final bottom = rotateXLabels ? 48.0 : 24.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    if (w <= 0 || h <= 0 || xCount <= 0) return;

    var maxValue = 0.0;
    for (final v in current) {
      if (v > maxValue) maxValue = v;
    }
    for (final v in previous) {
      if (v > maxValue) maxValue = v;
    }
    final niceMax = _niceMax(maxValue);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = top + h - h * i / 4;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), gridPaint);
      _text(
        canvas,
        _formatBahtAxis(niceMax * i / 4),
        Offset(left - 6, y - 6),
        centered: false,
        rightAligned: true,
      );
    }

    double xAt(int i) =>
        xCount <= 1 ? left + w / 2 : left + w * i / (xCount - 1);
    double yAt(double v) => top + h - h * (v / niceMax);

    void drawSeries(
      List<double> data,
      Color color,
      double stroke, {
      bool fill = false,
      required List<int> markerIndices,
    }) {
      if (data.isEmpty) return;
      final points = [
        for (var i = 0; i < data.length; i++) Offset(xAt(i), yAt(data[i])),
      ];
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        final prev = points[i - 1];
        final curr = points[i];
        final midX = (prev.dx + curr.dx) / 2;
        path.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
      }

      if (fill && points.length >= 2) {
        final fillPath = Path.from(path)
          ..lineTo(points.last.dx, top + h)
          ..lineTo(points.first.dx, top + h)
          ..close();
        final fillPaint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.30),
              color.withValues(alpha: 0.015),
            ],
          ).createShader(Rect.fromLTWH(left, top, w, h));
        canvas.drawPath(fillPath, fillPaint);
      }

      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      if (showDots) {
        for (final index in markerIndices) {
          if (index < 0 || index >= points.length) continue;
          final point = points[index];
          canvas.drawCircle(point, 3.2, Paint()..color = color);
          canvas.drawCircle(
            point,
            3.2,
            Paint()
              ..color = Colors.white.withValues(alpha: 0.92)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2,
          );
        }
      }
    }

    drawSeries(
      previous,
      previousColor,
      2,
      markerIndices: previousMarkerIndices,
    );
    drawSeries(
      current,
      currentColor,
      3,
      fill: true,
      markerIndices: currentMarkerIndices,
    );

    for (var i = 0; i < xCount; i += labelStep) {
      if (!rotateXLabels) {
        _text(canvas, xLabel(i), Offset(xAt(i), top + h + 6), centered: true);
        continue;
      }
      final labelPainter = TextPainter(
        text: TextSpan(
          text: xLabel(i),
          style: TextStyle(color: textColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(xAt(i), top + h + 7);
      canvas.rotate(-0.7853981633974483);
      labelPainter.paint(canvas, Offset(-labelPainter.width, 0));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CostLineChartPainter old) => true;
}

enum _ExpenseAction { edit, delete }

class _ExpenseDetailSheet extends StatelessWidget {
  const _ExpenseDetailSheet({
    required this.event,
    required this.pet,
    required this.s,
  });

  final Event event;
  final Pet? pet;
  final AppStrings s;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final dateText =
        '${event.occurredAt.day} ${s.shortMonthName(event.occurredAt.month)} ${event.occurredAt.year}';
    final subtypeLabel = event.subcategoryId != null
        ? subcategoryNameForId(event.subcategoryId!, isThai: s.isThai)
        : null;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: 16,
          sigmaY: 16,
          tileMode: TileMode.clamp,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF221F1C).withValues(alpha: 0.78)
                : Colors.white.withValues(alpha: 0.72),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.78),
                width: 1.0,
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: onSurface.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    PetAvatarArt(
                      species: pet?.species ?? 'dog',
                      photoRef: pet?.photoRef,
                      size: 52,
                      borderRadius: 18,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            localizedEventTitle(event, s),
                            style: AppTheme.headingStyle(
                              fontSize: 22,
                              color: onSurface,
                            ),
                          ),
                          Text(
                            '${s.eventTypeLabel(event.type)}${pet != null ? ' • ${pet!.name}' : ''}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: subtextColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                GlassSurface(
                  borderRadius: 20,
                  enableBlur: false,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ExpenseDetailRow(
                        label: s.eventDetailAmount,
                        value: formatThb(event.amountMinor!),
                      ),
                      _ExpenseDetailRow(
                        label: s.eventDetailDate,
                        value: dateText,
                      ),
                      if (subtypeLabel != null)
                        _ExpenseDetailRow(
                          label: s.eventDetailSubcategory,
                          value: subtypeLabel,
                        ),
                      if (event.note != null && event.note!.trim().isNotEmpty)
                        _ExpenseDetailRow(
                          label: s.eventDetailNote,
                          value: event.note!.trim(),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(_ExpenseAction.delete),
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 16,
                          color: AppColors.overdue,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            s.delete,
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(color: AppColors.overdue),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(_ExpenseAction.edit),
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: onSurface,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            s.edit,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(color: onSurface),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(s.close, maxLines: 1, softWrap: false),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpenseDetailRow extends StatelessWidget {
  const _ExpenseDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

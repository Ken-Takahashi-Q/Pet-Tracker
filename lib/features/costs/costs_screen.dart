import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/app_skeleton.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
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

class _CostsScreenState extends ConsumerState<CostsScreen> {
  _CostPeriod _period = _CostPeriod.monthly;
  final Set<String> _selectedSubcategories = <String>{};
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
        builder: (_) => _CostMonthPickerDialog(
          s: s,
          selectedMonth: _focusedMonth,
        ),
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

  Future<void> _openCostFilter() async {
    final s = ref.read(stringsProvider);
    final expensePresets = presets
        .where((preset) => preset.type == EventType.expense)
        .toList();
    final selected = await showModalBottomSheet<Set<String>>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final draft = Set<String>.from(_selectedSubcategories);
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final theme = Theme.of(context);
            return SafeArea(
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.78,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.isThai ? 'กรองค่าใช้จ่าย' : 'Filter costs',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setSheetState(draft.clear),
                            child: Text(s.isThai ? 'ล้างทั้งหมด' : 'Clear all'),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          s.isThai ? 'หมวดหมู่หลัก' : 'Category',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.receipt_long_outlined, size: 18),
                            const SizedBox(width: 10),
                            Text(
                              s.isThai ? 'ค่าใช้จ่าย' : 'Expenses',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Icon(Icons.lock_outline,
                                size: 16,
                                color: theme.colorScheme.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          s.isThai ? 'หมวดหมู่ย่อย' : 'Subcategories',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final preset in expensePresets)
                            CheckboxListTile(
                              value: draft.contains(preset.subcategoryId),
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(
                                preset.displayLabel(isThai: s.isThai),
                                style: theme.textTheme.bodyMedium,
                              ),
                              onChanged: (checked) {
                                setSheetState(() {
                                  if (checked == true) {
                                    draft.add(preset.subcategoryId);
                                  } else {
                                    draft.remove(preset.subcategoryId);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.of(sheetContext).pop(draft),
                          child: Text(s.isThai
                              ? 'แสดงผล (${draft.length})'
                              : 'Show results (${draft.length})'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (selected != null && mounted) {
      setState(() {
        _selectedSubcategories
          ..clear()
          ..addAll(selected);
      });
    }
  }

  Future<void> _openExpenseDetail(Event event, Pet? pet) async {
    final s = ref.read(stringsProvider);
    final action = await showModalBottomSheet<_ExpenseAction>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (sheetCtx) => _ExpenseDetailSheet(
        event: event,
        pet: pet,
        s: s,
      ),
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
    if ((petsAsync.isLoading && !petsAsync.hasValue) ||
        (eventsAsync.isLoading && !eventsAsync.hasValue)) {
      return const ListLoadingSkeleton();
    }
    final pets = petsAsync.valueOrNull ?? const <Pet>[];
    final events = eventsAsync.valueOrNull ?? const <Event>[];

    final petById = {for (final pet in pets) pet.id: pet};
    final allExpenses = events
        .where((e) =>
            e.amountMinor != null &&
            e.amountMinor! > 0 &&
            (_selectedSubcategories.isEmpty ||
                splitSubcategoryIds(
                  e.subcategoryId,
                ).any(_selectedSubcategories.contains)))
        .toList();

    final periodExpenses = allExpenses.where((e) {
      if (_period == _CostPeriod.monthly) {
        return e.occurredAt.year == _focusedMonth.year &&
            e.occurredAt.month == _focusedMonth.month;
      }
      return e.occurredAt.year == _focusedYear;
    }).toList();

    final now = DateTime.now();
    final periodMinor =
        periodExpenses.fold<int>(0, (sum, e) => sum + e.amountMinor!);
    final yearMinor = allExpenses
        .where((e) => e.occurredAt.year == _focusedYear)
        .fold<int>(0, (sum, e) => sum + e.amountMinor!);
    final monthsInFocusedYear = _focusedYear == now.year ? now.month : 12;
    final monthlyAvgMinor = yearMinor == 0
        ? 0
        : (yearMinor / monthsInFocusedYear).round();
    final lifetimeMinor =
        allExpenses.fold<int>(0, (sum, e) => sum + e.amountMinor!);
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
                  style: AppTheme.headingStyle(
                    fontSize: 32,
                    color: onSurface,
                  ),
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
        const SizedBox(height: 16),
        if (periodExpenses.isEmpty) ...[
          if (_selectedSubcategories.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _openCostFilter,
                icon: const Icon(Icons.tune, size: 17),
                label: Text(s.isThai ? 'แก้ไขตัวกรอง' : 'Edit filters'),
              ),
            ),
          EmptyState(
            icon: Icons.receipt_long_outlined,
            message: s.noExpensesYet,
            actionLabel: s.logExpense,
            onAction: widget.onAddExpense,
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  s.recentExpenses,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: subtextColor,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _openCostFilter,
                icon: Icon(
                  Icons.tune,
                  size: 17,
                  color: _selectedSubcategories.isEmpty
                      ? subtextColor
                      : AppColors.peach,
                ),
                label: Text(
                  s.isThai ? 'ตัวกรอง' : 'Filter',
                  style: TextStyle(
                    color: _selectedSubcategories.isEmpty
                        ? subtextColor
                        : AppColors.peach,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (_selectedSubcategories.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final id in _selectedSubcategories)
                    InputChip(
                      label: Text(
                        subcategoryNameForId(id, isThai: s.isThai),
                      ),
                      onDeleted: () => setState(
                        () => _selectedSubcategories.remove(id),
                      ),
                    ),
                ],
              ),
            ),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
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
  const _CostMonthPickerDialog({
    required this.s,
    required this.selectedMonth,
  });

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
              () =>
                  _startYear = _baseStartYear + (page - _initialPage) * _pageSpan,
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
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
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
                          child: Text(
                            s.close,
                            maxLines: 1,
                            softWrap: false,
                          ),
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
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

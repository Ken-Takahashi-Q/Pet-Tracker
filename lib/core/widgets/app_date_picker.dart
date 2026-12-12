import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../theme/theme_provider.dart';
import 'glass_surface.dart';

/// Compact, app-localized date picker dialog matching the app's glass theme.
Future<DateTime?> showAppDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  return showDialog<DateTime>(
    context: context,
    barrierColor: AppColors.ink.withValues(alpha: 0.4),
    builder: (dialogContext) => _AppDatePickerDialog(
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    ),
  );
}

class _AppDatePickerDialog extends ConsumerStatefulWidget {
  const _AppDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  ConsumerState<_AppDatePickerDialog> createState() =>
      _AppDatePickerDialogState();
}

class _AppDatePickerDialogState extends ConsumerState<_AppDatePickerDialog> {
  late DateTime _firstDay;
  late DateTime _lastDay;
  late DateTime _selectedDay;
  late DateTime _focusedMonth;
  bool _pickingYear = false;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    _firstDay = _dateOnly(widget.firstDate);
    _lastDay = _dateOnly(widget.lastDate);
    if (_lastDay.isBefore(_firstDay)) {
      _lastDay = _firstDay;
    }
    var init = _dateOnly(widget.initialDate);
    if (init.isBefore(_firstDay)) init = _firstDay;
    if (init.isAfter(_lastDay)) init = _lastDay;
    _selectedDay = init;
    _focusedMonth = DateTime(init.year, init.month, 1);
  }

  bool get _canGoPrevMonth {
    final prevMonthLastDay = DateTime(
      _focusedMonth.year,
      _focusedMonth.month,
      0,
    );
    return !prevMonthLastDay.isBefore(_firstDay);
  }

  bool get _canGoNextMonth {
    final nextMonthFirstDay = DateTime(
      _focusedMonth.year,
      _focusedMonth.month + 1,
      1,
    );
    return !nextMonthFirstDay.isAfter(_lastDay);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _focusedMonth = DateTime(
        _focusedMonth.year,
        _focusedMonth.month + delta,
        1,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final startOnSunday =
        ref.watch(weekStartProvider) == CalendarWeekStart.sunday;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final today = _dateOnly(DateTime.now());
    final canPickToday =
        !today.isBefore(_firstDay) && !today.isAfter(_lastDay);

    final daysInMonth = DateTime(
      _focusedMonth.year,
      _focusedMonth.month + 1,
      0,
    ).day;
    final leadingBlanks = startOnSunday
        ? (_focusedMonth.weekday % 7)
        : (_focusedMonth.weekday - 1);
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 350),
        child: GlassSurface(
          borderRadius: 28,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _pickingYear || !_canGoPrevMonth
                        ? null
                        : () => _shiftMonth(-1),
                    icon: Icon(
                      Icons.chevron_left_rounded,
                      color: !_pickingYear && _canGoPrevMonth
                          ? onSurface
                          : subtextColor.withValues(alpha: 0.3),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () =>
                          setState(() => _pickingYear = !_pickingYear),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                s.monthYearLabel(_focusedMonth),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.headingStyle(
                                  fontSize: 17,
                                  color: onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              _pickingYear
                                  ? Icons.arrow_drop_up_rounded
                                  : Icons.arrow_drop_down_rounded,
                              size: 20,
                              color: onSurface,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _pickingYear || !_canGoNextMonth
                        ? null
                        : () => _shiftMonth(1),
                    icon: Icon(
                      Icons.chevron_right_rounded,
                      color: !_pickingYear && _canGoNextMonth
                          ? onSurface
                          : subtextColor.withValues(alpha: 0.3),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (_pickingYear)
                SizedBox(
                  height: 220,
                  child: GridView.builder(
                    itemCount: _lastDay.year - _firstDay.year + 1,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                          childAspectRatio: 2.2,
                        ),
                    itemBuilder: (context, index) {
                      final year = _lastDay.year - index;
                      final isSelectedYear = year == _focusedMonth.year;
                      return GestureDetector(
                        onTap: () {
                          var target = DateTime(year, _focusedMonth.month, 1);
                          if (target.isBefore(
                            DateTime(_firstDay.year, _firstDay.month, 1),
                          )) {
                            target = DateTime(
                              _firstDay.year,
                              _firstDay.month,
                              1,
                            );
                          } else if (target.isAfter(
                            DateTime(_lastDay.year, _lastDay.month, 1),
                          )) {
                            target = DateTime(_lastDay.year, _lastDay.month, 1);
                          }
                          setState(() {
                            _focusedMonth = target;
                            _pickingYear = false;
                          });
                        },
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isSelectedYear
                                ? AppColors.peach
                                : onSurface.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$year',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isSelectedYear ? AppColors.ink : onSurface,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                )
              else ...[
                Row(
                  children: [
                    for (final wd in s.weekdayLabels(startOnSunday))
                      Expanded(
                        child: Center(
                          child: Text(
                            wd,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: subtextColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: totalCells,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                    childAspectRatio: 1.15,
                  ),
                  itemBuilder: (context, index) {
                    final dayNumber = index - leadingBlanks + 1;
                    if (dayNumber < 1 || dayNumber > daysInMonth) {
                      return const SizedBox.shrink();
                    }
                    final date = DateTime(
                      _focusedMonth.year,
                      _focusedMonth.month,
                      dayNumber,
                    );
                    final enabled =
                        !date.isBefore(_firstDay) && !date.isAfter(_lastDay);
                    final isSelected = date == _selectedDay;
                    final isToday = date == today;

                    return GestureDetector(
                      onTap: enabled
                          ? () {
                              HapticFeedback.selectionClick();
                              Navigator.of(context).pop(date);
                            }
                          : null,
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.peach
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: isToday && !isSelected
                              ? Border.all(
                                  color: AppColors.peach,
                                  width: 1.4,
                                )
                              : null,
                        ),
                        child: Text(
                          '$dayNumber',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: isSelected || isToday
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: !enabled
                                ? subtextColor.withValues(alpha: 0.3)
                                : (isSelected ? AppColors.ink : onSurface),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (canPickToday)
                    TextButton(
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).pop(today);
                      },
                      child: Text(s.navToday),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(s.cancel),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

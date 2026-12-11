import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/inline_field_error.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';

/// Quick Weight sheet reached from the Today weight tile. Returns the created
/// event ID when saved.
Future<String?> showLogWeightSheet(
  BuildContext context, {
  required Pet pet,
  double? lastWeightKg,
  DateTime? occurredAt,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (context) => _LogWeightSheet(
      pet: pet,
      lastWeightKg: lastWeightKg,
      occurredAt: occurredAt,
    ),
  );
}

class _LogWeightSheet extends ConsumerStatefulWidget {
  const _LogWeightSheet({
    required this.pet,
    this.lastWeightKg,
    this.occurredAt,
  });

  final Pet pet;
  final double? lastWeightKg;
  final DateTime? occurredAt;

  @override
  ConsumerState<_LogWeightSheet> createState() => _LogWeightSheetState();
}

class _LogWeightSheetState extends ConsumerState<_LogWeightSheet> {
  final TextEditingController _controller = TextEditingController();
  String _unit = 'kg';
  bool _saving = false;
  String? _weightError;

  @override
  void initState() {
    super.initState();
    _unit = ref.read(weightUnitProvider);
    if (widget.lastWeightKg != null) {
      final display = _unit == 'lb'
          ? widget.lastWeightKg! * 2.20462
          : widget.lastWeightKg!;
      _controller.text = display.toStringAsFixed(1);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double? get _parsedKg {
    final raw = double.tryParse(_controller.text.trim().replaceAll(',', '.'));
    if (raw == null || raw <= 0) return null;
    return _unit == 'lb' ? raw * 0.45359237 : raw;
  }

  Future<void> _saveWeight() async {
    final s = ref.read(stringsProvider);
    final kg = _parsedKg;
    if (kg == null) {
      setState(() => _weightError = s.enterValidWeight);
      return;
    }

    setState(() {
      _saving = true;
      _weightError = null;
    });
    try {
      final raw = double.parse(_controller.text.trim().replaceAll(',', '.'));
      final db = ref.read(appDatabaseProvider);
      final eventId = await db.addEvent(
        householdId: widget.pet.householdId,
        petId: widget.pet.id,
        type: EventType.weight,
        subtype: 'weigh_in',
        title: 'Weight: ${raw.toStringAsFixed(1)} $_unit',
        value: double.parse(kg.toStringAsFixed(2)),
        occurredAt: widget.occurredAt ?? DateTime.now(),
      );
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(eventId);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final currentKg = _parsedKg;
    final prevKg = widget.lastWeightKg;
    String? deltaText;
    if (currentKg != null && prevKg != null) {
      final diff = currentKg - prevKg;
      final sign = diff >= 0 ? '+' : '';
      deltaText =
          '$sign${diff.toStringAsFixed(1)} kg from previous (${prevKg.toStringAsFixed(1)} kg)';
    } else if (prevKg != null) {
      deltaText = 'Previous: ${prevKg.toStringAsFixed(1)} kg';
    }

    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 18,
            sigmaY: 18,
            tileMode: TileMode.clamp,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF221F1C).withValues(alpha: 0.72)
                  : Colors.white.withValues(alpha: 0.68),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(32)),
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
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.logWeightFor(widget.pet.name),
                    style: AppTheme.headingStyle(
                      fontSize: 22,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 14),
                  GlassSurface(
                    borderRadius: 20,
                    borderColor:
                        _weightError != null ? AppColors.overdue : null,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _controller,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      autofocus: true,
                      onChanged: (_) => setState(() => _weightError = null),
                      style: AppTheme.headingStyle(
                        fontSize: 28,
                        color: onSurface,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: '0.0',
                        suffixText: ' $_unit',
                        suffixStyle: AppTheme.headingStyle(
                          fontSize: 20,
                          color: subtextColor,
                        ),
                      ),
                    ),
                  ),
                  InlineFieldError(message: _weightError),
                  if (deltaText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      deltaText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subtextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  PressableScale(
                    onTap: _saving ? null : _saveWeight,
                    child: Container(
                      height: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(27),
                        gradient: const LinearGradient(
                          colors: [AppColors.ctaStart, AppColors.ctaEnd],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        s.saveWeight,
                        style: AppTheme.headingStyle(
                          fontSize: 18,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/inline_field_error.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../../domain/event_display.dart';

/// Opens a Liquid Glass bottom sheet to create or edit a scheduled care reminder.
/// Returns the saved reminder UUID.
Future<String?> showAddReminderSheet(
  BuildContext context, {
  String? initialPetId,
  DateTime? initialDate,
  Reminder? existingReminder,
  bool editThisOccurrenceOnly = false,
  DateTime? occurrenceDate,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (context) => _AddReminderSheet(
      initialPetId: initialPetId,
      initialDate: initialDate,
      existingReminder: existingReminder,
      editThisOccurrenceOnly: editThisOccurrenceOnly,
      occurrenceDate: occurrenceDate,
    ),
  );
}

/// Opens a Liquid Glass detail modal for an upcoming [reminder], with options
/// to Edit, Delete, or Complete it.
Future<void> showReminderDetailSheet(
  BuildContext context, {
  required Reminder reminder,
  required Pet? pet,
  required VoidCallback onEdit,
  required VoidCallback onDelete,
  VoidCallback? onComplete,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (sheetCtx) => Consumer(
      builder: (sheetCtx, ref, _) {
        final theme = Theme.of(sheetCtx);
        final s = ref.watch(stringsProvider);
        final isDark = theme.brightness == Brightness.dark;
        final onSurface = theme.colorScheme.onSurface;
        final subtextColor = theme.colorScheme.onSurfaceVariant;
        final repeatText = s.repeatUnitLabel(reminder.repeatUnit);
        final dueText =
            '${reminder.nextDue.day} ${s.shortMonthName(reminder.nextDue.month)} ${reminder.nextDue.year}';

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
                                localizedReminderTitle(reminder, s),
                                style: AppTheme.headingStyle(
                                  fontSize: 22,
                                  color: onSurface,
                                ),
                              ),
                              Text(
                                '${s.eventTypeLabel(reminder.eventType)}${pet != null ? ' • ${pet.name}' : ''}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: subtextColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (onComplete != null)
                          IconButton(
                            onPressed: () {
                              Navigator.of(sheetCtx).pop();
                              onComplete();
                            },
                            icon: const Icon(
                              Icons.check_circle_outline,
                              color: AppColors.secondary,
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
                          _ReminderDetailRow(
                            label: s.dueDateLabel,
                            value: dueText,
                          ),
                          _ReminderDetailRow(
                            label: s.repeatLabel,
                            value: repeatText,
                          ),
                          _ReminderDetailRow(
                            label: s.categoryLabelTitle,
                            value: s.eventTypeLabel(reminder.eventType),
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
                            onPressed: () {
                              Navigator.of(sheetCtx).pop();
                              onDelete();
                            },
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
                            onPressed: () {
                              Navigator.of(sheetCtx).pop();
                              onEdit();
                            },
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
                            onPressed: () => Navigator.of(sheetCtx).pop(),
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
      },
    ),
  );
}

class _ReminderDetailRow extends StatelessWidget {
  const _ReminderDetailRow({required this.label, required this.value});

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

enum _RepeatCadence { once, daily, weekly, monthly, yearly }

class _SuggestedTemplate {
  const _SuggestedTemplate({
    required this.title,
    required this.type,
    required this.subtype,
    required this.cadence,
  });

  final String title;
  final EventType type;
  final String subtype;
  final _RepeatCadence cadence;
}

class _AddReminderSheet extends ConsumerStatefulWidget {
  const _AddReminderSheet({
    this.initialPetId,
    this.initialDate,
    this.existingReminder,
    this.editThisOccurrenceOnly = false,
    this.occurrenceDate,
  });

  final String? initialPetId;
  final DateTime? initialDate;
  final Reminder? existingReminder;
  final bool editThisOccurrenceOnly;
  final DateTime? occurrenceDate;

  @override
  ConsumerState<_AddReminderSheet> createState() => _AddReminderSheetState();
}

class _AddReminderSheetState extends ConsumerState<_AddReminderSheet> {
  final TextEditingController _titleController = TextEditingController();

  String? _selectedPetId;
  EventType _eventType = EventType.medication;
  String? _subtype;
  late DateTime _dueDate;
  _RepeatCadence _cadence = _RepeatCadence.monthly;
  bool _saving = false;
  String? _titleError;

  static const List<_SuggestedTemplate> _suggestions = [
    _SuggestedTemplate(
      title: 'Flea and tick',
      type: EventType.medication,
      subtype: 'flea_tick',
      cadence: _RepeatCadence.monthly,
    ),
    _SuggestedTemplate(
      title: 'Rabies booster',
      type: EventType.vaccine,
      subtype: 'rabies',
      cadence: _RepeatCadence.yearly,
    ),
    _SuggestedTemplate(
      title: 'Nail trim',
      type: EventType.grooming,
      subtype: 'nail_trim',
      cadence: _RepeatCadence.monthly,
    ),
    _SuggestedTemplate(
      title: 'Heartworm',
      type: EventType.medication,
      subtype: 'heartworm',
      cadence: _RepeatCadence.monthly,
    ),
    _SuggestedTemplate(
      title: 'Annual checkup',
      type: EventType.vetVisit,
      subtype: 'checkup',
      cadence: _RepeatCadence.yearly,
    ),
  ];

  static const List<EventType> _typeChoices = [
    EventType.vaccine,
    EventType.medication,
    EventType.grooming,
    EventType.vetVisit,
    EventType.weight,
    EventType.renewal,
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingReminder;
    if (existing != null) {
      _selectedPetId = existing.petId;
      _titleController.text = existing.title;
      _eventType = existing.eventType;
      _subtype = existing.subtype;
      final occ = widget.occurrenceDate;
      _dueDate = occ != null
          ? DateTime(
              occ.year,
              occ.month,
              occ.day,
              existing.nextDue.hour,
              existing.nextDue.minute,
            )
          : existing.nextDue;
      _cadence = widget.editThisOccurrenceOnly
          ? _RepeatCadence.once
          : switch (existing.repeatUnit) {
              'day' => _RepeatCadence.daily,
              'week' => _RepeatCadence.weekly,
              'month' => _RepeatCadence.monthly,
              'year' => _RepeatCadence.yearly,
              _ => _RepeatCadence.once,
            };
    } else {
      _selectedPetId = widget.initialPetId;
      final base = widget.initialDate ?? DateTime.now();
      _dueDate = DateTime(base.year, base.month, base.day, 9, 0);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() {
        _dueDate = DateTime(picked.year, picked.month, picked.day, 9, 0);
      });
    }
  }

  Future<void> _save(List<Pet> pets) async {
    final pet = pets.where((p) => p.id == _selectedPetId).firstOrNull ??
        pets.firstOrNull;
    if (pet == null) return;

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = ref.read(stringsProvider).enterTitleWarning);
      return;
    }

    final (every, unit) = switch (_cadence) {
      _RepeatCadence.once => (null, null),
      _RepeatCadence.daily => (1, 'day'),
      _RepeatCadence.weekly => (1, 'week'),
      _RepeatCadence.monthly => (1, 'month'),
      _RepeatCadence.yearly => (1, 'year'),
    };

    setState(() => _saving = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final existing = widget.existingReminder;
      late final String id;
      if (existing != null && widget.editThisOccurrenceOnly) {
        await db.skipOccurrenceWithoutEvent(
          existing,
          occurrenceDate: widget.occurrenceDate,
        );
        id = await db.addReminder(
          householdId: pet.householdId,
          petId: pet.id,
          title: title,
          eventType: _eventType,
          subtype: _subtype,
          nextDue: _dueDate,
          leadDays: existing.leadDays,
          leadMinutes: existing.leadMinutes,
          note: existing.note,
        );
      } else if (existing != null) {
        await db.updateReminder(
          id: existing.id,
          petId: pet.id,
          title: title,
          eventType: _eventType,
          subtype: _subtype,
          nextDue: _dueDate,
          repeatEvery: every,
          repeatUnit: unit,
        );
        id = existing.id;
      } else {
        id = await db.addReminder(
          householdId: pet.householdId,
          petId: pet.id,
          title: title,
          eventType: _eventType,
          subtype: _subtype,
          nextDue: _dueDate,
          repeatEvery: every,
          repeatUnit: unit,
          leadDays: 1,
        );
      }
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(id);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _formatDate(DateTime date) {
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
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final sheetColor = isDark
        ? const Color(0xFF221F1C).withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.68);
    final topBorder = Border(
      top: BorderSide(
        color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.78),
        width: 1.0,
      ),
    );

    if (pets.isEmpty) {
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 18,
            sigmaY: 18,
            tileMode: TileMode.clamp,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: sheetColor,
              border: topBorder,
            ),
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PetAvatarArt(species: 'dog', size: 80),
                  const SizedBox(height: 12),
                  Text(
                    'Add a pet first',
                    style: AppTheme.headingStyle(fontSize: 22, color: onSurface),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Create a pet profile before adding care reminders.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: subtextColor,
                    ),
                  ),
                  const SizedBox(height: 16),
                  PressableScale(
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(AppRoutes.addPet);
                    },
                    child: Container(
                      height: 50,
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(25),
                        gradient: const LinearGradient(
                          colors: [AppColors.ctaStart, AppColors.ctaEnd],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Add pet',
                        style: AppTheme.headingStyle(
                          fontSize: 17,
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
      );
    }

    final activePet = pets.where((p) => p.id == _selectedPetId).firstOrNull ??
        pets.first;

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
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.88,
            ),
            decoration: BoxDecoration(
              color: sheetColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(32)),
              border: topBorder,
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
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          widget.existingReminder != null
                              ? ref.watch(stringsProvider).editReminderTitle
                              : ref.watch(stringsProvider).newReminderTitle,
                          style: AppTheme.headingStyle(
                            fontSize: 22,
                            color: onSurface,
                          ),
                        ),
                        PressableScale(
                          onTap: _pickDueDate,
                          child: GlassSurface(
                            borderRadius: 18,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 14,
                                  color: onSurface,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _formatDate(_dueDate),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 40,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: pets.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (context, index) {
                                final pet = pets[index];
                                final selected = pet.id == activePet.id;
                                return PressableScale(
                                  onTap: () =>
                                      setState(() => _selectedPetId = pet.id),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? AppColors.peach
                                          : (isDark
                                              ? Colors.white
                                                  .withValues(alpha: 0.10)
                                              : Colors.white
                                                  .withValues(alpha: 0.60)),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: selected
                                            ? AppColors.peach
                                            : Colors.white.withValues(
                                                alpha: isDark ? 0.20 : 0.85,
                                              ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        PetAvatarArt(
                                          species: pet.species,
                                          photoRef: pet.photoRef,
                                          size: 24,
                                          borderRadius: 12,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          pet.name,
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: selected
                                                ? AppColors.ink
                                                : onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 14),
                          _ReminderLabel('Suggested schedules', subtextColor),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final s in _suggestions)
                                ChoiceChip(
                                  label: Text(s.title),
                                  selected: _subtype == s.subtype &&
                                      _titleController.text == s.title,
                                  selectedColor: AppColors.peach,
                                  onSelected: (_) {
                                    setState(() {
                                      _titleController.text = s.title;
                                      _eventType = s.type;
                                      _subtype = s.subtype;
                                      _cadence = s.cadence;
                                      _titleError = null;
                                    });
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _ReminderLabel('Title', subtextColor),
                          GlassSurface(
                            borderRadius: 16,
                            borderColor:
                                _titleError != null ? AppColors.overdue : null,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _titleController,
                              textCapitalization: TextCapitalization.sentences,
                              onChanged: (_) =>
                                  setState(() => _titleError = null),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: 'e.g. Flea and tick treatment',
                              ),
                            ),
                          ),
                          InlineFieldError(message: _titleError),
                          const SizedBox(height: 14),
                          _ReminderLabel('Category', subtextColor),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in _typeChoices)
                                ChoiceChip(
                                  label: Text(t.label),
                                  selected: _eventType == t,
                                  selectedColor: AppColors.peach,
                                  onSelected: (_) =>
                                      setState(() => _eventType = t),
                                ),
                            ],
                          ),
                          if (!widget.editThisOccurrenceOnly) ...[
                            const SizedBox(height: 14),
                            _ReminderLabel(
                              ref.watch(stringsProvider).repeatLabel,
                              subtextColor,
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final c in _RepeatCadence.values)
                                  ChoiceChip(
                                    label: Text(
                                      switch (c) {
                                        _RepeatCadence.once =>
                                          ref.watch(stringsProvider).repeatNone,
                                        _RepeatCadence.daily =>
                                          ref.watch(stringsProvider).repeatDaily,
                                        _RepeatCadence.weekly =>
                                          ref.watch(stringsProvider).repeatWeekly,
                                        _RepeatCadence.monthly =>
                                          ref.watch(stringsProvider).repeatMonthly,
                                        _RepeatCadence.yearly =>
                                          ref.watch(stringsProvider).repeatYearly,
                                      },
                                    ),
                                    selected: _cadence == c,
                                    showCheckmark: false,
                                    selectedColor: AppColors.peach,
                                    onSelected: (_) =>
                                        setState(() => _cadence = c),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    child: PressableScale(
                      onTap: _saving ? null : () => _save(pets),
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
                          widget.existingReminder != null
                              ? ref.watch(stringsProvider).save
                              : ref.watch(stringsProvider).saveReminderButton,
                          style: AppTheme.headingStyle(
                            fontSize: 18,
                            color: AppColors.ink,
                          ),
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

class _ReminderLabel extends StatelessWidget {
  const _ReminderLabel(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
            ),
      ),
    );
  }
}

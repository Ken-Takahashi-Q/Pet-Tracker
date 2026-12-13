import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/event_type_style.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/photo_viewer.dart';
import '../../core/widgets/inline_field_error.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../core/widgets/pet_avatar_picker.dart';
import '../../core/widgets/pet_photo_image.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import 'more_types_screen.dart';
import '../../domain/currency.dart';
import '../../domain/event_display.dart';
import '../../domain/presets.dart';
import '../../domain/reminder_schedule.dart';

/// Opens the contextual Add/Edit Event form sheet for [type] and returns the
/// saved event ID.
Future<String?> showAddEventFormSheet(
  BuildContext context, {
  required EventType type,
  String? initialPetId,
  String? presetTitle,
  String? presetSubtype,
  DateTime? initialDate,
  Event? existingEvent,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (context) => _AddEventFormSheet(
      type: type,
      initialPetId: initialPetId,
      presetTitle: presetTitle,
      presetSubtype: presetSubtype,
      initialDate: initialDate,
      existingEvent: existingEvent,
    ),
  );
}

class _AddEventFormSheet extends ConsumerStatefulWidget {
  const _AddEventFormSheet({
    required this.type,
    this.initialPetId,
    this.presetTitle,
    this.presetSubtype,
    this.initialDate,
    this.existingEvent,
  });

  final EventType type;
  final String? initialPetId;
  final String? presetTitle;
  final String? presetSubtype;
  final DateTime? initialDate;
  final Event? existingEvent;

  @override
  ConsumerState<_AddEventFormSheet> createState() => _AddEventFormSheetState();
}

class _AddEventFormSheetState extends ConsumerState<_AddEventFormSheet> {
  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _costController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  final Set<String> _selectedPetIds = <String>{};
  bool _petsInitialized = false;
  bool _splitCostEqually = true;
  String? _selectedSubtype;
  DateTime _occurredAt = DateTime.now();
  String _weightUnit = 'kg';
  bool _remindMe = false;
  int _leadMinutes = 15;
  String? _repeatUnit;
  String? _mediaRef;
  bool _mediaChanged = false;
  late EventType _type;
  String? _groupId;
  List<Event> _groupEvents = const <Event>[];
  bool _saving = false;
  String? _petError;
  String? _weightError;
  String? _costError;
  String? _mediaError;

  static const int _maxFreePhotos = 1;
  static const double _maxImageDimension = 1280;
  static const int _imageQuality = 75;
  static const int _maxImageBytes = 2 * 1024 * 1024;

  static const List<int> _leadOptions = [15, 30, 60, 360, 1440];
  static const List<String?> _repeatOptions = [
    null,
    'day',
    'week',
    'month',
    'year',
  ];

  @override
  void initState() {
    super.initState();
    _type = widget.type;
    final existing = widget.existingEvent;
    if (existing != null) {
      _selectedPetIds.add(existing.petId);
      _petsInitialized = true;
      _selectedSubtype = existing.subtype;
      _occurredAt = existing.occurredAt;
      if (existing.value != null) {
        _weightController.text = existing.value!.toStringAsFixed(1);
      }
      if (existing.amountMinor != null) {
        _costController.text = (existing.amountMinor! / 100.0).toStringAsFixed(
          2,
        );
      }
      if (existing.note != null) {
        _noteController.text = existing.note!;
      }
      _mediaRef = existing.mediaRef;
      _loadGroup(existing);
    } else {
      _selectedSubtype = widget.presetSubtype;
      _weightUnit = ref.read(weightUnitProvider);
      if (widget.initialDate != null) {
        _occurredAt = widget.initialDate!;
      }
    }
  }

  @override
  void dispose() {
    _weightController.dispose();
    _costController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  bool get _showsWeight => _type == EventType.weight && !_isFutureReminder;

  bool get _showsCost =>
      !_isFutureReminder &&
      (_type == EventType.expense ||
          _type == EventType.vetVisit ||
          _type == EventType.vaccine);

  /// When editing an event that was logged for several pets, load its siblings
  /// so the form edits the whole group (date, type, note, photo, pets).
  Future<void> _loadGroup(Event existing) async {
    final groupId = existing.groupId;
    if (groupId == null) return;
    final group = await ref.read(appDatabaseProvider).eventsInGroup(groupId);
    if (!mounted || group.length < 2) return;
    setState(() {
      _groupId = groupId;
      _groupEvents = group;
      _selectedPetIds
        ..clear()
        ..addAll(group.map((e) => e.petId));
      final costs = group.map((e) => e.amountMinor).whereType<int>();
      if (costs.isNotEmpty) {
        // The form works with the total; it is split again on save.
        final total = costs.fold<int>(0, (a, b) => a + b);
        _costController.text = (total / 100.0).toStringAsFixed(2);
      }
    });
  }

  /// Per-pet cost shares: equal split with the remainder spread over the first
  /// pets, or the full amount for each pet when splitting is off.
  List<int?> _splitMinor(int? amountMinor, int petCount) {
    if (amountMinor == null) return List<int?>.filled(petCount, null);
    if (!_splitCostEqually || petCount < 2) {
      return List<int?>.filled(petCount, amountMinor);
    }
    final base = amountMinor ~/ petCount;
    final remainder = amountMinor % petCount;
    return [for (var i = 0; i < petCount; i++) i < remainder ? base + 1 : base];
  }

  /// A new item dated in the future is saved as a reminder, not an event.
  bool get _isFutureReminder =>
      widget.existingEvent == null && _occurredAt.isAfter(DateTime.now());

  Future<void> _pickMoreType() async {
    final pick = await context.push<MoreEventPick>(AppRoutes.moreEventTypes);
    if (pick == null || !mounted) return;
    setState(() {
      _type = pick.type;
      _selectedSubtype = pick.subtype;
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_occurredAt),
    );
    if (picked != null && mounted) {
      setState(() {
        _occurredAt = DateTime(
          _occurredAt.year,
          _occurredAt.month,
          _occurredAt.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(now.year - 25),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() {
        _occurredAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _occurredAt.hour,
          _occurredAt.minute,
        );
      });
    }
  }

  Future<void> _pickEventImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: _maxImageDimension,
        maxHeight: _maxImageDimension,
        imageQuality: _imageQuality,
      );
      if (picked == null || !mounted) return;
      final sizeBytes = await picked.length();
      if (!mounted) return;
      if (sizeBytes > _maxImageBytes) {
        setState(() {
          _mediaError = ref.read(stringsProvider).imageTooLargeWarning;
        });
        return;
      }
      setState(() {
        _mediaRef = picked.path;
        _mediaChanged = true;
        _mediaError = null;
      });
    } catch (_) {
      // Ignore canceled or unavailable image picker invocation.
    }
  }

  Future<void> _chooseImageSource() async {
    await _pickEventImage(ImageSource.gallery);
  }

  Future<void> _showReminderLeadSelector() async {
    final s = ref.read(stringsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      builder: (sheetCtx) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 18,
            sigmaY: 18,
            tileMode: TileMode.clamp,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF221F1C).withValues(alpha: 0.86)
                  : Colors.white.withValues(alpha: 0.86),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.78),
                ),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
                  const SizedBox(height: 14),
                  Text(
                    s.notifyBeforeLabel,
                    style: AppTheme.headingStyle(
                      fontSize: 20,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(s.notifyOffLabel),
                        selected: !_remindMe,
                        showCheckmark: false,
                        selectedColor: AppColors.secondary.withValues(
                          alpha: 0.35,
                        ),
                        onSelected: (_) => Navigator.of(sheetCtx).pop(0),
                      ),
                      for (final minutes in _leadOptions)
                        ChoiceChip(
                          label: Text(s.leadTimeLabel(minutes)),
                          selected: _remindMe && _leadMinutes == minutes,
                          showCheckmark: false,
                          selectedColor: AppColors.secondary.withValues(
                            alpha: 0.35,
                          ),
                          onSelected: (_) =>
                              Navigator.of(sheetCtx).pop(minutes),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (selected == 0) {
        _remindMe = false;
      } else {
        _remindMe = true;
        _leadMinutes = selected;
      }
    });
  }

  Future<void> _save(List<Pet> pets) async {
    if (pets.isEmpty) return;
    final selectedPets = pets
        .where((p) => _selectedPetIds.contains(p.id))
        .toList();

    final s = ref.read(stringsProvider);
    final petError =
        selectedPets.isEmpty ? s.selectAtLeastOnePetWarning : null;

    double? weightKg;
    String? weightError;
    if (_showsWeight) {
      final raw = double.tryParse(
        _weightController.text.trim().replaceAll(',', '.'),
      );
      if (raw == null || raw <= 0) {
        weightError = s.enterValidWeight;
      } else {
        final kg = _weightUnit == 'lb' ? raw * 0.45359237 : raw;
        weightKg = double.parse(kg.toStringAsFixed(2));
      }
    }

    int? amountMinor;
    String? currency;
    String? costError;
    if (_showsCost) {
      final rawCost = _costController.text.trim();
      if (_type == EventType.expense) {
        final amount = double.tryParse(rawCost.replaceAll(',', '.'));
        if (rawCost.isEmpty || amount == null || amount <= 0) {
          costError = s.enterValidAmountWarning;
        } else {
          amountMinor = (amount * 100).round();
          currency = defaultCurrencyCode;
        }
      } else if (rawCost.isNotEmpty) {
        final amount = double.tryParse(rawCost.replaceAll(',', '.'));
        if (amount == null || amount < 0) {
          costError = s.enterValidAmountWarning;
        } else {
          amountMinor = (amount * 100).round();
          currency = defaultCurrencyCode;
        }
      }
    }

    if (petError != null || weightError != null || costError != null) {
      setState(() {
        _petError = petError;
        _weightError = weightError;
        _costError = costError;
      });
      return;
    }
    final targetPets = selectedPets;

    final matchedPreset = _selectedSubtype == null
        ? null
        : presets
              .where((p) => p.type == _type && p.subtype == _selectedSubtype)
              .firstOrNull;
    final derivedRawTitle = matchedPreset?.label ?? _type.label;
    final storedTitle = canonicalizeEventTitle(
      type: _type,
      rawTitle: derivedRawTitle,
      subtype: _selectedSubtype,
      valueKg: weightKg,
    );

    final note = _noteController.text.trim();

    setState(() => _saving = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final existing = widget.existingEvent;
      late final String eventId;
      if (_isFutureReminder) {
        // Dated in the future: one reminder per selected pet.
        String? firstReminderId;
        for (final pet in targetPets) {
          final reminderId = await db.addReminder(
            householdId: pet.householdId,
            petId: pet.id,
            title: storedTitle,
            eventType: _type,
            subtype: _selectedSubtype,
            nextDue: _occurredAt,
            repeatEvery: _repeatUnit != null ? 1 : null,
            repeatUnit: _repeatUnit,
            leadMinutes: _remindMe ? _leadMinutes : 0,
            note: note.isEmpty ? null : note,
          );
          firstReminderId ??= reminderId;
        }
        eventId = firstReminderId!;
      } else if (existing != null) {
        // Edits apply to every selected pet: update siblings that remain, add
        // events for newly selected pets, remove events for deselected pets.
        final current = _groupEvents.isEmpty ? <Event>[existing] : _groupEvents;
        final byPet = {for (final e in current) e.petId: e};
        final groupId = targetPets.length > 1
            ? (_groupId ?? const Uuid().v4())
            : null;
        final shares = _splitMinor(amountMinor, targetPets.length);
        String? keptId;
        for (var i = 0; i < targetPets.length; i++) {
          final pet = targetPets[i];
          final match = byPet[pet.id];
          if (match != null) {
            await db.updateEvent(
              id: match.id,
              petId: pet.id,
              type: _type,
              title: storedTitle,
              occurredAt: _occurredAt,
              subtype: _selectedSubtype,
              note: note.isEmpty ? null : note,
              value: weightKg,
              amountMinor: shares[i],
              currency: currency,
              mediaRef: _mediaRef,
              updateMedia: _mediaChanged,
              groupId: groupId,
              updateGroupId: true,
            );
            keptId ??= match.id;
          } else {
            final createdId = await db.addEvent(
              householdId: pet.householdId,
              petId: pet.id,
              type: _type,
              subtype: _selectedSubtype,
              occurredAt: _occurredAt,
              title: storedTitle,
              note: note.isEmpty ? null : note,
              value: weightKg,
              amountMinor: shares[i],
              currency: currency,
              mediaRef: _mediaRef,
              groupId: groupId,
            );
            keptId ??= createdId;
          }
          if (_repeatUnit != null) {
            final nextDue = advanceReminderDate(
              _occurredAt,
              1,
              _repeatUnit!,
              anchorDay: _occurredAt.day,
            );
            await db.addReminder(
              householdId: pet.householdId,
              petId: pet.id,
              title: storedTitle,
              eventType: _type,
              subtype: _selectedSubtype,
              nextDue: nextDue,
              repeatEvery: 1,
              repeatUnit: _repeatUnit,
              leadMinutes: _remindMe ? _leadMinutes : 0,
              note: note.isEmpty ? null : note,
            );
          }
        }
        for (final e in current) {
          if (!targetPets.any((p) => p.id == e.petId)) {
            await db.softDeleteEvent(e.id);
          }
        }
        eventId = keptId ?? existing.id;
      } else {
        late String firstCreatedId;
        final groupId = targetPets.length > 1 ? const Uuid().v4() : null;
        final petCount = targetPets.length;
        final baseMinor =
            (amountMinor != null && _splitCostEqually && petCount > 1)
            ? amountMinor ~/ petCount
            : amountMinor;
        final remainderMinor =
            (amountMinor != null && _splitCostEqually && petCount > 1)
            ? amountMinor % petCount
            : 0;

        for (var i = 0; i < petCount; i++) {
          final pet = targetPets[i];
          final petAmountMinor = baseMinor == null
              ? null
              : (i < remainderMinor ? baseMinor + 1 : baseMinor);
          final createdId = await db.addEvent(
            householdId: pet.householdId,
            petId: pet.id,
            type: _type,
            subtype: _selectedSubtype,
            occurredAt: _occurredAt,
            title: storedTitle,
            note: note.isEmpty ? null : note,
            value: weightKg,
            amountMinor: petAmountMinor,
            currency: currency,
            mediaRef: _mediaRef,
            groupId: groupId,
          );
          if (i == 0) {
            firstCreatedId = createdId;
          }

          if (_repeatUnit != null) {
            final nextDue = advanceReminderDate(
              _occurredAt,
              1,
              _repeatUnit!,
              anchorDay: _occurredAt.day,
            );
            await db.addReminder(
              householdId: pet.householdId,
              petId: pet.id,
              title: storedTitle,
              eventType: _type,
              subtype: _selectedSubtype,
              nextDue: nextDue,
              repeatEvery: 1,
              repeatUnit: _repeatUnit,
              leadMinutes: _remindMe ? _leadMinutes : 0,
              note: note.isEmpty ? null : note,
            );
          }
        }
        eventId = firstCreatedId;
      }

      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(eventId);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _formatDate(DateTime date, AppStrings s) {
    final now = DateTime.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return s.navToday;
    }
    return '${date.day} ${s.shortMonthName(date.month)} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final pets = (ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[])
        .where((p) => p.passedAwayAt == null)
        .toList();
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
            decoration: BoxDecoration(color: sheetColor, border: topBorder),
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PetAvatarArt(species: 'dog', size: 84),
                  const SizedBox(height: 14),
                  Text(
                    'Add a pet first',
                    style: AppTheme.headingStyle(
                      fontSize: 22,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Create your first pet profile so we know who this ${_type.label.toLowerCase()} belongs to.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: subtextColor,
                    ),
                  ),
                  const SizedBox(height: 18),
                  PressableScale(
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(AppRoutes.addPet);
                    },
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        gradient: const LinearGradient(
                          colors: [AppColors.ctaStart, AppColors.ctaEnd],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Add your first pet',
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
      );
    }

    if (!_petsInitialized) {
      if (widget.initialPetId != null &&
          pets.any((p) => p.id == widget.initialPetId)) {
        _selectedPetIds.add(widget.initialPetId!);
      } else {
        _selectedPetIds.add(pets.first.id);
      }
      _petsInitialized = true;
    }
    final activeIds = pets
        .where((p) => _selectedPetIds.contains(p.id))
        .map((p) => p.id)
        .toSet();
    final typeStyle = eventTypeStyle(_type);
    final matchingPresets = presets.where((p) => p.type == _type).toList();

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
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(32),
              ),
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
                          s.eventTypeLabel(_type),
                          style: AppTheme.headingStyle(
                            fontSize: 24,
                            color: onSurface,
                          ),
                        ),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: typeStyle.tile,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            typeStyle.icon,
                            size: 22,
                            color: AppColors.ink,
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
                          PetAvatarPicker(
                            pets: pets,
                            selectedIds: activeIds,
                            onToggle: (petId) {
                              setState(() {
                                if (_selectedPetIds.contains(petId)) {
                                  _selectedPetIds.remove(petId);
                                } else {
                                  _selectedPetIds.add(petId);
                                  _petError = null;
                                }
                              });
                            },
                          ),
                          InlineFieldError(message: _petError),
                          const SizedBox(height: 10),
                          _TypeGrid(
                            selected: _type,
                            labelFor: s.eventTypeLabel,
                            moreLabel: s.more,
                            onSelect: (t) => setState(() {
                              _type = t;
                              _selectedSubtype = null;
                            }),
                            onMore: _pickMoreType,
                          ),
                          const SizedBox(height: 10),
                          _WhenRow(
                            dateLabel: _formatDate(_occurredAt, s),
                            timeLabel: TimeOfDay.fromDateTime(_occurredAt)
                                .format(context),
                            dateCaption: s.eventDetailDate,
                            timeCaption: s.eventTimeLabel,
                            onPickDate: _pickDate,
                            onPickTime: _pickTime,
                            showBell: true,
                            bellActive: _remindMe,
                            bellLabel: _remindMe
                                ? s.leadTimeLabel(_leadMinutes)
                                : null,
                            onTapBell: _showReminderLeadSelector,
                          ),
                          const SizedBox(height: 12),
                          _SheetLabel(s.repeatLabel),
                          _RepeatPillRow(
                            options: _repeatOptions,
                            selected: _repeatUnit,
                            labelFor: s.repeatUnitLabel,
                            onSelect: (unit) =>
                                setState(() => _repeatUnit = unit),
                          ),
                          if (matchingPresets.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            _SheetLabel(s.eventSubcategoryLabel),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final preset in matchingPresets)
                                  ChoiceChip(
                                    label: Text(
                                      preset.displayLabel(isThai: s.isThai),
                                    ),
                                    selected:
                                        _selectedSubtype == preset.subtype,
                                    showCheckmark: false,
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    selectedColor: typeStyle.tile,
                                    onSelected: (_) {
                                      final isAlreadySelected =
                                          _selectedSubtype == preset.subtype;
                                      setState(() {
                                        _selectedSubtype = isAlreadySelected
                                            ? null
                                            : preset.subtype;
                                      });
                                    },
                                  ),
                              ],
                            ),
                          ],
                          if (_showsWeight) ...[
                            const SizedBox(height: 14),
                            _SheetLabel(s.timelineWeight),
                            GlassSurface(
                              borderRadius: 16,
                              borderColor: _weightError != null
                                  ? AppColors.overdue
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: TextField(
                                controller: _weightController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'^\d*[.,]?\d{0,2}'),
                                  ),
                                ],
                                onChanged: (_) =>
                                    setState(() => _weightError = null),
                                style: AppTheme.headingStyle(
                                  fontSize: 22,
                                  color: onSurface,
                                ),
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  hintText: '0.0',
                                  suffixText: ' $_weightUnit',
                                  suffixStyle: AppTheme.headingStyle(
                                    fontSize: 16,
                                    color: subtextColor,
                                  ),
                                ),
                              ),
                            ),
                            InlineFieldError(message: _weightError),
                          ],
                          if (_showsCost) ...[
                            const SizedBox(height: 14),
                            _SheetLabel(
                              _type == EventType.expense
                                  ? s.amountThbLabel
                                  : s.costOptionalThbLabel,
                            ),
                            GlassSurface(
                              borderRadius: 16,
                              borderColor: _costError != null
                                  ? AppColors.overdue
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: TextField(
                                controller: _costController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'^\d*[.,]?\d{0,2}'),
                                  ),
                                ],
                                onChanged: (_) =>
                                    setState(() => _costError = null),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  prefixText: '฿ ',
                                  hintText: '0.00',
                                ),
                              ),
                            ),
                            InlineFieldError(message: _costError),
                            if (activeIds.length > 1) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ChoiceChip(
                                    label: Text(s.splitCostEqually),
                                    selected: _splitCostEqually,
                                    showCheckmark: false,
                                    selectedColor: AppColors.peach,
                                    onSelected: (_) => setState(
                                      () => _splitCostEqually = true,
                                    ),
                                  ),
                                  ChoiceChip(
                                    label: Text(s.fullAmountEach),
                                    selected: !_splitCostEqually,
                                    showCheckmark: false,
                                    selectedColor: AppColors.peach,
                                    onSelected: (_) => setState(
                                      () => _splitCostEqually = false,
                                    ),
                                  ),
                                ],
                              ),
                              Builder(
                                builder: (context) {
                                  final parsed = double.tryParse(
                                    _costController.text.trim().replaceAll(
                                      ',',
                                      '.',
                                    ),
                                  );
                                  if (!_splitCostEqually ||
                                      parsed == null ||
                                      parsed <= 0) {
                                    return const SizedBox.shrink();
                                  }
                                  final perPetMinor =
                                      ((parsed * 100) / activeIds.length)
                                          .round();
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      s.perPetCostPreview(
                                        formatThb(perPetMinor),
                                        activeIds.length,
                                      ),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: subtextColor,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                          const SizedBox(height: 14),
                          _SheetLabel(
                            _type == EventType.medication
                                ? s.eventDoseNoteLabel
                                : s.eventNoteLabel,
                          ),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: TextField(
                              controller: _noteController,
                              maxLines: 2,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                hintText: s.eventNoteHint,
                              ),
                            ),
                          ),
                          if (activeIds.length > 1)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: _SharedHint(
                                pets: pets
                                    .where((p) => activeIds.contains(p.id))
                                    .toList(),
                                text: s.sharedNoteHint(
                                  pets
                                      .where((p) => activeIds.contains(p.id))
                                      .map((p) => p.name)
                                      .join(', '),
                                ),
                              ),
                            ),
                          const SizedBox(height: 14),
                          if (!_isFutureReminder)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    _SheetLabel(s.eventPhotoLabel),
                                    Text(
                                      '${_mediaRef != null ? 1 : 0}/$_maxFreePhotos',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: subtextColor,
                                          ),
                                    ),
                                  ],
                                ),
                                if (_mediaRef == null)
                                  PressableScale(
                                    onTap: _chooseImageSource,
                                    child: GlassSurface(
                                      borderRadius: 16,
                                      enableBlur: false,
                                      borderColor: _mediaError != null
                                          ? AppColors.overdue
                                          : null,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            color: onSurface,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  s.addEventPhoto,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: onSurface,
                                                      ),
                                                ),
                                                Text(
                                                  s.freePhotoLimitHint,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: subtextColor,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                else
                                  GlassSurface(
                                    borderRadius: 18,
                                    enableBlur: false,
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        GestureDetector(
                                          onTap: () => showPhotoViewer(
                                            context,
                                            _mediaRef!,
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            child: buildPetPhotoImage(
                                              _mediaRef!,
                                              width: double.infinity,
                                              height: 150,
                                              fallback: Container(
                                                height: 150,
                                                color: onSurface.withValues(
                                                  alpha: 0.08,
                                                ),
                                                child: Center(
                                                  child: Icon(
                                                    Icons.image_outlined,
                                                    size: 36,
                                                    color: subtextColor,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                s.freePhotoLimitHint,
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: subtextColor,
                                                    ),
                                              ),
                                            ),
                                            TextButton(
                                              onPressed: _chooseImageSource,
                                              child: Text(s.changeEventPhoto),
                                            ),
                                            TextButton(
                                              onPressed: () {
                                                setState(() {
                                                  _mediaRef = null;
                                                  _mediaChanged = true;
                                                  _mediaError = null;
                                                });
                                              },
                                              child: Text(
                                                s.removeEventPhoto,
                                                style: const TextStyle(
                                                  color: AppColors.overdue,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                InlineFieldError(message: _mediaError),
                              ],
                            ),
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
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFC86E50)
                                  .withValues(alpha: 0.35),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          widget.existingEvent != null
                              ? s.saveChangesButton
                              : (_isFutureReminder
                                    ? s.setReminderButton
                                    : s.saveEventButton),
                          style: AppTheme.headingStyle(
                            fontSize: 19,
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

class _SheetLabel extends StatelessWidget {
  const _SheetLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _WhenRow extends StatelessWidget {
  const _WhenRow({
    required this.dateLabel,
    required this.timeLabel,
    required this.dateCaption,
    required this.timeCaption,
    required this.onPickDate,
    required this.onPickTime,
    this.showBell = false,
    this.bellActive = false,
    this.bellLabel,
    this.onTapBell,
  });

  final String dateLabel;
  final String timeLabel;
  final String dateCaption;
  final String timeCaption;
  final VoidCallback onPickDate;
  final VoidCallback onPickTime;
  final bool showBell;
  final bool bellActive;
  final String? bellLabel;
  final VoidCallback? onTapBell;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: _WhenCell(
              caption: dateCaption,
              value: dateLabel,
              onTap: onPickDate,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: _WhenCell(
              caption: timeCaption,
              value: timeLabel,
              onTap: onPickTime,
            ),
          ),
          if (showBell) ...[
            const SizedBox(width: 8),
            AspectRatio(
              aspectRatio: 1,
              child: PressableScale(
                onTap: onTapBell,
                child: GlassSurface(
                  borderRadius: 16,
                  borderColor: bellActive
                      ? AppColors.secondary.withValues(alpha: 0.7)
                      : null,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        bellActive
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_none_rounded,
                        size: 20,
                        color: bellActive
                            ? AppColors.secondary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      if (bellLabel != null) ...[
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            bellLabel!,
                            maxLines: 1,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.secondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RepeatPillRow extends StatelessWidget {
  const _RepeatPillRow({
    required this.options,
    required this.selected,
    required this.labelFor,
    required this.onSelect,
  });

  final List<String?> options;
  final String? selected;
  final String Function(String? unit) labelFor;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    return GlassSurface(
      borderRadius: 14,
      enableBlur: false,
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final unit in options)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(unit),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: selected == unit
                        ? AppColors.secondary.withValues(
                            alpha: isDark ? 0.35 : 0.25,
                          )
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labelFor(unit),
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: selected == unit
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected == unit
                            ? (isDark ? Colors.white : AppColors.secondary)
                            : onSurface.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WhenCell extends StatelessWidget {
  const _WhenCell({
    required this.caption,
    required this.value,
    required this.onTap,
  });

  final String caption;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressableScale(
      onTap: onTap,
      child: GlassSurface(
        borderRadius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              caption,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SharedHint extends StatelessWidget {
  const _SharedHint({required this.pets, required this.text});

  final List<Pet> pets;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = pets.take(3).toList();
    return Row(
      children: [
        SizedBox(
          width: 20.0 + (shown.length - 1) * 14,
          height: 20,
          child: Stack(
            children: [
              for (var i = 0; i < shown.length; i++)
                Positioned(
                  left: i * 14.0,
                  child: PetAvatarArt(
                    species: shown[i].species,
                    photoRef: shown[i].photoRef,
                    size: 20,
                    borderRadius: 10,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.secondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _TypeGrid extends StatelessWidget {
  const _TypeGrid({
    required this.selected,
    required this.labelFor,
    required this.moreLabel,
    required this.onSelect,
    required this.onMore,
  });

  final EventType selected;
  final String Function(EventType type) labelFor;
  final String moreLabel;
  final ValueChanged<EventType> onSelect;
  final VoidCallback onMore;

  static const List<EventType> _types = [
    EventType.vetVisit,
    EventType.vaccine,
    EventType.medication,
    EventType.expense,
    EventType.milestone,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    // A type picked from "More" is not one of the five tiles: show it on the
    // More tile so the current type is always visible.
    final fromMore = !_types.contains(selected);

    Widget tile({
      required IconData icon,
      required Color color,
      required String label,
      required bool isSelected,
      required VoidCallback onTap,
    }) {
      return PressableScale(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? color
                : (isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.white.withValues(alpha: 0.6)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? AppColors.ink.withValues(alpha: 0.35)
                  : Colors.white.withValues(alpha: isDark ? 0.20 : 0.85),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? AppColors.ink : onSurface,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isSelected ? AppColors.ink : onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final moreStyle = eventTypeStyle(selected);
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.65,
      children: [
        for (final type in _types)
          tile(
            icon: eventTypeStyle(type).icon,
            color: eventTypeStyle(type).tile,
            label: labelFor(type),
            isSelected: type == selected,
            onTap: () => onSelect(type),
          ),
        tile(
          icon: fromMore ? moreStyle.icon : Icons.more_horiz_rounded,
          color: fromMore ? moreStyle.tile : AppColors.tileMore,
          label: fromMore ? labelFor(selected) : moreLabel,
          isSelected: fromMore,
          onTap: onMore,
        ),
      ],
    );
  }
}

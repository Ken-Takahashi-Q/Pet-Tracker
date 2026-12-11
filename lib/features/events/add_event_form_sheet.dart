import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/inline_field_error.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../core/widgets/pet_filter_bar.dart';
import '../../core/widgets/pet_photo_image.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../../domain/currency.dart';
import '../../domain/event_display.dart';
import '../../domain/presets.dart';

/// Opens the contextual Add/Edit Event form sheet for [type] and returns the
/// saved event ID.
Future<String?> showAddEventFormSheet(
  BuildContext context, {
  required EventType type,
  String? initialPetId,
  String? presetTitle,
  String? presetSubtype,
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
    this.existingEvent,
  });

  final EventType type;
  final String? initialPetId;
  final String? presetTitle;
  final String? presetSubtype;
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
  bool _createFollowUp = false;
  int _followUpMonths = 12;
  DateTime? _customFollowUpDate;
  String? _mediaRef;
  bool _mediaChanged = false;
  bool _saving = false;
  String? _weightError;
  String? _costError;
  String? _mediaError;

  static const int _maxFreePhotos = 1;
  static const double _maxImageDimension = 1280;
  static const int _imageQuality = 75;
  static const int _maxImageBytes = 2 * 1024 * 1024;

  static const List<int> _followUpMonthsOptions = [1, 6, 12];

  @override
  void initState() {
    super.initState();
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
        _costController.text =
            (existing.amountMinor! / 100.0).toStringAsFixed(2);
      }
      if (existing.note != null) {
        _noteController.text = existing.note!;
      }
      _mediaRef = existing.mediaRef;
    } else {
      _selectedSubtype = widget.presetSubtype;
      _weightUnit = ref.read(weightUnitProvider);
    }
  }

  @override
  void dispose() {
    _weightController.dispose();
    _costController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  bool get _showsWeight => widget.type == EventType.weight;

  bool get _showsCost =>
      widget.type == EventType.expense ||
      widget.type == EventType.vetVisit ||
      widget.type == EventType.vaccine;

  bool get _showsFollowUp =>
      widget.existingEvent == null &&
      (widget.type == EventType.vaccine ||
          widget.type == EventType.vetVisit ||
          widget.type == EventType.medication);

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

  Future<void> _pickFollowUpDate() async {
    final minDate = DateTime(_occurredAt.year, _occurredAt.month, _occurredAt.day);
    final maxDate = DateTime(_occurredAt.year + 20, _occurredAt.month, _occurredAt.day);
    var initial = _customFollowUpDate ??
        DateTime(_occurredAt.year, _occurredAt.month, _occurredAt.day + 7);
    if (initial.isBefore(minDate)) initial = minDate;
    if (initial.isAfter(maxDate)) initial = maxDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: minDate,
      lastDate: maxDate,
    );
    if (picked != null && mounted) {
      setState(() {
        _customFollowUpDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          9,
          0,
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
    final s = ref.read(stringsProvider);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final onSurface = Theme.of(sheetCtx).colorScheme.onSurface;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: GlassSurface(
            borderRadius: 24,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(Icons.photo_library_outlined, color: onSurface),
                  title: Text(s.photoFromGallery),
                  onTap: () => Navigator.of(sheetCtx).pop(ImageSource.gallery),
                ),
                ListTile(
                  leading: Icon(Icons.photo_camera_outlined, color: onSurface),
                  title: Text(s.photoFromCamera),
                  onTap: () => Navigator.of(sheetCtx).pop(ImageSource.camera),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (source != null) {
      await _pickEventImage(source);
    }
  }

  Future<void> _save(List<Pet> pets) async {
    if (pets.isEmpty) return;
    final selectedPets = pets.where((p) => _selectedPetIds.contains(p.id)).toList();
    final targetPets = selectedPets.isEmpty ? [pets.first] : selectedPets;

    final s = ref.read(stringsProvider);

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
      if (widget.type == EventType.expense) {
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

    if (weightError != null || costError != null) {
      setState(() {
        _weightError = weightError;
        _costError = costError;
      });
      return;
    }

    final matchedPreset = _selectedSubtype == null
        ? null
        : presets
            .where((p) => p.type == widget.type && p.subtype == _selectedSubtype)
            .firstOrNull;
    final derivedRawTitle = matchedPreset?.label ?? widget.type.label;
    final storedTitle = canonicalizeEventTitle(
      type: widget.type,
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
      if (existing != null) {
        final pet = targetPets.first;
        await db.updateEvent(
          id: existing.id,
          petId: pet.id,
          title: storedTitle,
          occurredAt: _occurredAt,
          subtype: _selectedSubtype,
          note: note.isEmpty ? null : note,
          value: weightKg,
          amountMinor: amountMinor,
          currency: currency,
          mediaRef: _mediaRef,
          updateMedia: _mediaChanged,
        );
        eventId = existing.id;
      } else {
        late String firstCreatedId;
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
            type: widget.type,
            subtype: _selectedSubtype,
            occurredAt: _occurredAt,
            title: storedTitle,
            note: note.isEmpty ? null : note,
            value: weightKg,
            amountMinor: petAmountMinor,
            currency: currency,
            mediaRef: _mediaRef,
          );
          if (i == 0) {
            firstCreatedId = createdId;
          }

          if (_showsFollowUp && _createFollowUp) {
            final customDate = _customFollowUpDate;
            final nextDue = customDate ??
                DateTime(
                  _occurredAt.year,
                  _occurredAt.month + _followUpMonths,
                  _occurredAt.day,
                  9,
                  0,
                );
            await db.addReminder(
              householdId: pet.householdId,
              petId: pet.id,
              title: storedTitle,
              eventType: widget.type,
              subtype: _selectedSubtype,
              nextDue: nextDue,
              repeatEvery: customDate == null ? _followUpMonths : null,
              repeatUnit: customDate == null ? 'month' : null,
              leadDays: 3,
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

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return 'Today';
    }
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
    final s = ref.watch(stringsProvider);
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
                    'Create your first pet profile so we know who this ${widget.type.label.toLowerCase()} belongs to.',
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
    if (activeIds.isEmpty) {
      activeIds.add(pets.first.id);
    }
    final isEditing = widget.existingEvent != null;
    final speciesGroups = groupPetIdsBySpecies(pets);
    final matchingPresets =
        presets.where((p) => p.type == widget.type).toList();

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
                          s.eventTypeLabel(widget.type),
                          style: AppTheme.headingStyle(
                            fontSize: 24,
                            color: onSurface,
                          ),
                        ),
                        PressableScale(
                          onTap: _pickDate,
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
                                  _formatDate(_occurredAt),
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
                          if (!isEditing && pets.length > 1) ...[
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _QuickGroupChip(
                                  label: s.allPets,
                                  selected: activeIds.length == pets.length,
                                  isDark: isDark,
                                  onTap: () {
                                    setState(() {
                                      _selectedPetIds
                                        ..clear()
                                        ..addAll(pets.map((p) => p.id));
                                    });
                                  },
                                ),
                                for (final entry in speciesGroups.entries)
                                  _QuickGroupChip(
                                    label: s.speciesGroupLabel(
                                      entry.key,
                                      entry.value.length,
                                    ),
                                    selected: activeIds.length ==
                                            entry.value.length &&
                                        entry.value.every(activeIds.contains),
                                    isDark: isDark,
                                    onTap: () {
                                      setState(() {
                                        _selectedPetIds
                                          ..clear()
                                          ..addAll(entry.value);
                                      });
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                          SizedBox(
                            height: 40,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: pets.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (context, index) {
                                final pet = pets[index];
                                final selected = activeIds.contains(pet.id);
                                return PressableScale(
                                  onTap: () {
                                    setState(() {
                                      if (isEditing) {
                                        _selectedPetIds
                                          ..clear()
                                          ..add(pet.id);
                                      } else if (selected &&
                                          activeIds.length > 1) {
                                        _selectedPetIds.remove(pet.id);
                                      } else {
                                        _selectedPetIds.add(pet.id);
                                      }
                                    });
                                  },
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
                                                  .withValues(alpha: 0.6)),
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
                                        if (!isEditing &&
                                            pets.length > 1 &&
                                            selected) ...[
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.check_rounded,
                                            size: 14,
                                            color: AppColors.ink,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          if (matchingPresets.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            _SheetLabel(s.eventSubcategoryLabel),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final preset in matchingPresets)
                                  ChoiceChip(
                                    label: Text(
                                      preset.displayLabel(isThai: s.isThai),
                                    ),
                                    selected:
                                        _selectedSubtype == preset.subtype,
                                    showCheckmark: false,
                                    selectedColor: AppColors.peach,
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
                              widget.type == EventType.expense
                                  ? s.amountThbLabel
                                  : s.costOptionalThbLabel,
                            ),
                            GlassSurface(
                              borderRadius: 16,
                              borderColor:
                                  _costError != null ? AppColors.overdue : null,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: TextField(
                                controller: _costController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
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
                            if (!isEditing && activeIds.length > 1) ...[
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
                                    _costController.text
                                        .trim()
                                        .replaceAll(',', '.'),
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
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: subtextColor,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                          if (_showsFollowUp) ...[
                            const SizedBox(height: 14),
                            GlassSurface(
                              borderRadius: 18,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          s.createFollowUpReminder,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      Switch(
                                        value: _createFollowUp,
                                        activeTrackColor: AppColors.peach,
                                        onChanged: (v) => setState(
                                          () => _createFollowUp = v,
                                        ),
                                      ),
                                    ],
                                  ),
                                  AnimatedSize(
                                    duration: const Duration(milliseconds: 180),
                                    child: _createFollowUp
                                        ? Padding(
                                            padding: const EdgeInsets.only(
                                              top: 4,
                                              bottom: 4,
                                            ),
                                            child: SizedBox(
                                              width: double.infinity,
                                              child: Wrap(
                                                spacing: 8,
                                                runSpacing: 6,
                                                children: [
                                                  for (final months
                                                      in _followUpMonthsOptions)
                                                    ChoiceChip(
                                                      label: Text(
                                                        s.followUpMonthsLabel(
                                                          months,
                                                        ),
                                                      ),
                                                      selected:
                                                          _customFollowUpDate ==
                                                                  null &&
                                                              _followUpMonths ==
                                                                  months,
                                                      showCheckmark: false,
                                                      selectedColor:
                                                          AppColors.peach,
                                                      onSelected: (_) =>
                                                          setState(() {
                                                        _followUpMonths =
                                                            months;
                                                        _customFollowUpDate =
                                                            null;
                                                      }),
                                                    ),
                                                  ChoiceChip(
                                                    label: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          Icons
                                                              .calendar_today_rounded,
                                                          size: 14,
                                                          color:
                                                              _customFollowUpDate !=
                                                                      null
                                                                  ? AppColors
                                                                      .ink
                                                                  : onSurface,
                                                        ),
                                                        const SizedBox(width: 5),
                                                        Text(
                                                          _customFollowUpDate !=
                                                                  null
                                                              ? _formatDate(
                                                                  _customFollowUpDate!,
                                                                )
                                                              : s.selectDate,
                                                        ),
                                                      ],
                                                    ),
                                                    selected:
                                                        _customFollowUpDate !=
                                                            null,
                                                    showCheckmark: false,
                                                    selectedColor:
                                                        AppColors.peach,
                                                    onSelected: (_) =>
                                                        _pickFollowUpDate(),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          _SheetLabel(
                            widget.type == EventType.medication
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
                          const SizedBox(height: 14),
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
                                                        .textTheme.bodyMedium
                                                        ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: onSurface,
                                                    ),
                                                  ),
                                                  Text(
                                                    s.freePhotoLimitHint,
                                                    style: theme
                                                        .textTheme.bodySmall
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
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(12),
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
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  s.freePhotoLimitHint,
                                                  style: theme
                                                      .textTheme.labelSmall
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
                              : s.saveEventButton,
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

class _QuickGroupChip extends StatelessWidget {
  const _QuickGroupChip({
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
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.secondary.withValues(alpha: 0.25)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.white.withValues(alpha: 0.45)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.secondary
                : Colors.white.withValues(alpha: isDark ? 0.16 : 0.72),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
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

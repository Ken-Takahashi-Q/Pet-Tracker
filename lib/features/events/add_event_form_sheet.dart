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
import '../../core/widgets/pet_photo_image.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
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
  late final TextEditingController _titleController;
  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _costController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  String? _selectedPetId;
  String? _selectedSubtype;
  DateTime _occurredAt = DateTime.now();
  String _weightUnit = 'kg';
  bool _createFollowUp = false;
  int _followUpMonths = 12;
  String? _mediaRef;
  bool _mediaChanged = false;
  bool _saving = false;
  String? _titleError;
  String? _weightError;
  String? _costError;
  String? _mediaError;

  static const int _maxFreePhotos = 1;
  static const double _maxImageDimension = 1280;
  static const int _imageQuality = 75;
  static const int _maxImageBytes = 2 * 1024 * 1024;

  static const List<String> _milestoneSuggestions = [
    'First snow',
    'Learned to sit',
    'New home',
    'Met a friend',
  ];

  static const List<(int, String)> _followUpOptions = [
    (1, '1 mo'),
    (6, '6 mos'),
    (12, '1 yr'),
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingEvent;
    if (existing != null) {
      _selectedPetId = existing.petId;
      _selectedSubtype = existing.subtype;
      _occurredAt = existing.occurredAt;
      _titleController = TextEditingController(text: existing.title);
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
      _selectedPetId = widget.initialPetId;
      _selectedSubtype = widget.presetSubtype;
      _titleController = TextEditingController(
        text: widget.presetTitle ?? widget.type.label,
      );
      _weightUnit = ref.read(weightUnitProvider);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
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
    final pet = pets.where((p) => p.id == _selectedPetId).firstOrNull ??
        pets.firstOrNull;
    if (pet == null) return;

    final s = ref.read(stringsProvider);
    var title = _titleController.text.trim();
    final titleError = title.isEmpty ? s.enterTitleWarning : null;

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
        if (title == EventType.weight.label) {
          title = 'Weight: ${raw.toStringAsFixed(1)} $_weightUnit';
        }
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
          currency = 'USD';
        }
      } else if (rawCost.isNotEmpty) {
        final amount = double.tryParse(rawCost.replaceAll(',', '.'));
        if (amount == null || amount < 0) {
          costError = s.enterValidAmountWarning;
        } else {
          amountMinor = (amount * 100).round();
          currency = 'USD';
        }
      }
    }

    if (titleError != null || weightError != null || costError != null) {
      setState(() {
        _titleError = titleError;
        _weightError = weightError;
        _costError = costError;
      });
      return;
    }

    final note = _noteController.text.trim();

    setState(() => _saving = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final existing = widget.existingEvent;
      late final String eventId;
      if (existing != null) {
        await db.updateEvent(
          id: existing.id,
          petId: pet.id,
          title: title,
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
        eventId = await db.addEvent(
          householdId: pet.householdId,
          petId: pet.id,
          type: widget.type,
          subtype: _selectedSubtype,
          occurredAt: _occurredAt,
          title: title,
          note: note.isEmpty ? null : note,
          value: weightKg,
          amountMinor: amountMinor,
          currency: currency,
          mediaRef: _mediaRef,
        );

        if (_showsFollowUp && _createFollowUp) {
          final nextDue = DateTime(
            _occurredAt.year,
            _occurredAt.month + _followUpMonths,
            _occurredAt.day,
            9,
            0,
          );
          await db.addReminder(
            householdId: pet.householdId,
            petId: pet.id,
            title: title,
            eventType: widget.type,
            subtype: _selectedSubtype,
            nextDue: nextDue,
            repeatEvery: _followUpMonths,
            repeatUnit: 'month',
            leadDays: 3,
          );
        }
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

    final activePet = pets.where((p) => p.id == _selectedPetId).firstOrNull ??
        pets.first;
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
                          widget.type.label,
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
                          if (matchingPresets.isNotEmpty ||
                              widget.type == EventType.milestone) ...[
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final preset in matchingPresets)
                                  ChoiceChip(
                                    label: Text(preset.label),
                                    selected:
                                        _selectedSubtype == preset.subtype,
                                    selectedColor: AppColors.peach,
                                    onSelected: (_) {
                                      setState(() {
                                        _selectedSubtype = preset.subtype;
                                        _titleController.text = preset.label;
                                        _titleError = null;
                                      });
                                    },
                                  ),
                                if (widget.type == EventType.milestone)
                                  for (final m in _milestoneSuggestions)
                                    ChoiceChip(
                                      label: Text(m),
                                      selected: _titleController.text == m,
                                      selectedColor: AppColors.butter,
                                      onSelected: (_) {
                                        setState(() {
                                          _titleController.text = m;
                                          _titleError = null;
                                        });
                                      },
                                    ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),
                          _SheetLabel('Title'),
                          GlassSurface(
                            borderRadius: 16,
                            borderColor:
                                _titleError != null ? AppColors.overdue : null,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: TextField(
                              controller: _titleController,
                              textCapitalization: TextCapitalization.sentences,
                              onChanged: (_) =>
                                  setState(() => _titleError = null),
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                hintText: widget.type.label,
                              ),
                            ),
                          ),
                          InlineFieldError(message: _titleError),
                          if (_showsWeight) ...[
                            const SizedBox(height: 14),
                            _SheetLabel('Weight'),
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
                                  ? 'Amount (USD)'
                                  : 'Cost (optional, USD)',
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
                                  prefixText: '\$ ',
                                  hintText: '0.00',
                                ),
                              ),
                            ),
                            InlineFieldError(message: _costError),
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
                                          'Create follow-up reminder',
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
                                            child: Row(
                                              children: [
                                                for (final (months, label)
                                                    in _followUpOptions)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                      right: 8,
                                                    ),
                                                    child: ChoiceChip(
                                                      label: Text(label),
                                                      selected:
                                                          _followUpMonths ==
                                                              months,
                                                      selectedColor:
                                                          AppColors.peach,
                                                      onSelected: (_) =>
                                                          setState(
                                                        () => _followUpMonths =
                                                            months,
                                                      ),
                                                    ),
                                                  ),
                                              ],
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
                                ? 'Dose & notes (optional)'
                                : 'Note (optional)',
                          ),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: TextField(
                              controller: _noteController,
                              maxLines: 2,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: 'Add details...',
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Builder(
                            builder: (context) {
                              final s = ref.watch(stringsProvider);
                              return Column(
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
                              );
                            },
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
                          'Save',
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

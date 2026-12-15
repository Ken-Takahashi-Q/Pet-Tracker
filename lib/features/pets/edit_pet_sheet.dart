import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/breed_picker_field.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/inline_field_error.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../core/widgets/pet_photo_cropper.dart';
import '../../core/widgets/pet_photo_image.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import 'planet_card.dart';

/// Opens a Liquid Glass bottom sheet to edit [pet] or delete it.
/// Returns `'saved'`, `'deleted'`, or `null`.
Future<String?> showEditPetSheet(BuildContext context, {required Pet pet}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (context) => _EditPetSheet(pet: pet),
  );
}

class _EditPetSheet extends ConsumerStatefulWidget {
  const _EditPetSheet({required this.pet});

  final Pet pet;

  @override
  ConsumerState<_EditPetSheet> createState() => _EditPetSheetState();
}

class _EditPetSheetState extends ConsumerState<_EditPetSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _speciesController;
  late final TextEditingController _breedController;
  late final TextEditingController _microchipController;
  late final TextEditingController _notesController;
  late final TextEditingController _memorialNoteController;

  String? _gender;
  DateTime? _birthDate;
  DateTime? _adoptionDate;
  late String _sizeClass;
  String? _photoRef;
  Uint8List? _originalPhotoBytes;
  bool _saving = false;
  String? _nameError;
  String? _speciesError;
  String? _adoptionError;
  String? _submitError;

  static const List<(String, String)> _speciesPresets = [
    ('dog', 'Dog'),
    ('cat', 'Cat'),
    ('rabbit', 'Rabbit'),
    ('bird', 'Bird'),
    ('hamster', 'Hamster'),
    ('fish', 'Fish'),
    ('other', 'Other'),
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.pet.name);
    _speciesController = TextEditingController(text: widget.pet.species);
    _breedController = TextEditingController(text: widget.pet.breed ?? '');
    _microchipController = TextEditingController(
      text: widget.pet.microchip ?? '',
    );
    _notesController = TextEditingController(text: widget.pet.notes ?? '');
    _memorialNoteController = TextEditingController(
      text: widget.pet.memorialNote ?? '',
    );
    _gender = widget.pet.gender;
    _birthDate = widget.pet.birthDate;
    _adoptionDate = widget.pet.adoptionDate;
    _sizeClass = widget.pet.sizeClass ?? 'medium';
    _photoRef = widget.pet.photoRef;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _speciesController.dispose();
    _breedController.dispose();
    _microchipController.dispose();
    _notesController.dispose();
    _memorialNoteController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 90,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    final croppedDataUrl = await showPetPhotoCropper(
      context,
      imageBytes: bytes,
    );
    if (croppedDataUrl != null && mounted) {
      setState(() {
        _originalPhotoBytes = bytes;
        _photoRef = croppedDataUrl;
      });
    }
  }

  Future<void> _recropPhoto() async {
    final bytes =
        _originalPhotoBytes ??
        (_photoRef != null ? await readPetPhotoBytes(_photoRef!) : null);
    if (bytes == null || !mounted) return;
    final croppedDataUrl = await showPetPhotoCropper(
      context,
      imageBytes: bytes,
    );
    if (croppedDataUrl != null && mounted) {
      setState(() {
        _originalPhotoBytes ??= bytes;
        _photoRef = croppedDataUrl;
      });
    }
  }

  DateTime _clampDate(DateTime value, DateTime min, DateTime max) {
    if (value.isBefore(min)) return min;
    if (value.isAfter(max)) return max;
    return value;
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final minDate = DateTime(now.year - 30);
    final adoptionDay = _adoptionDate == null
        ? null
        : DateTime(
            _adoptionDate!.year,
            _adoptionDate!.month,
            _adoptionDate!.day,
          );
    final maxDate = (adoptionDay != null && adoptionDay.isBefore(today))
        ? adoptionDay
        : today;
    final initial = _clampDate(
      _birthDate ?? adoptionDay ?? DateTime(now.year - 1, now.month, now.day),
      minDate,
      maxDate,
    );
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: minDate,
      lastDate: maxDate,
    );
    if (picked != null && mounted) {
      final normalized = DateTime(picked.year, picked.month, picked.day);
      setState(() {
        _birthDate = normalized;
        if (_adoptionDate == null || _adoptionDate!.isBefore(normalized)) {
          _adoptionDate = normalized;
        }
        _adoptionError = null;
      });
    }
  }

  Future<void> _pickAdoptionDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final birthDay = _birthDate == null
        ? null
        : DateTime(_birthDate!.year, _birthDate!.month, _birthDate!.day);
    final minDate = birthDay ?? DateTime(now.year - 30);
    final initial = _clampDate(
      _adoptionDate ?? birthDay ?? today,
      minDate,
      today,
    );
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: minDate,
      lastDate: today,
    );
    if (picked != null && mounted) {
      setState(() {
        _adoptionDate = DateTime(picked.year, picked.month, picked.day);
        _adoptionError = null;
      });
    }
  }

  Future<void> _save() async {
    final s = ref.read(stringsProvider);
    final name = _nameController.text.trim();
    final species = _speciesController.text.trim();
    final birthDay = _birthDate == null
        ? null
        : DateTime(_birthDate!.year, _birthDate!.month, _birthDate!.day);
    final adoptionDay = _adoptionDate == null
        ? null
        : DateTime(
            _adoptionDate!.year,
            _adoptionDate!.month,
            _adoptionDate!.day,
          );

    final nameError = name.isEmpty ? s.enterPetNameWarning : null;
    final speciesError = species.isEmpty ? s.enterSpeciesWarning : null;
    final adoptionError =
        (birthDay != null &&
            adoptionDay != null &&
            adoptionDay.isBefore(birthDay))
        ? s.adoptionBeforeBirthdayWarning
        : null;

    if (nameError != null || speciesError != null || adoptionError != null) {
      setState(() {
        _nameError = nameError;
        _speciesError = speciesError;
        _adoptionError = adoptionError;
      });
      return;
    }

    setState(() {
      _saving = true;
      _submitError = null;
    });
    try {
      await ref
          .read(appDatabaseProvider)
          .updatePet(
            id: widget.pet.id,
            name: name,
            gender: _gender,
            species: species.toLowerCase(),
            breed: _nullIfEmpty(_breedController.text),
            birthDate: _birthDate,
            adoptionDate: _adoptionDate,
            sizeClass: _sizeClass,
            microchip: _nullIfEmpty(_microchipController.text),
            notes: _nullIfEmpty(_notesController.text),
            memorialNote: _nullIfEmpty(_memorialNoteController.text),
            updateMemorialNote: widget.pet.passedAwayAt != null,
            photoRef: _photoRef,
            updatePhoto: true,
          );
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop('saved');
    } catch (e) {
      if (mounted) {
        setState(() => _submitError = '$e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openMarkPassedAway() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (_) => _MarkPassedAwaySheet(pet: widget.pet),
    );
    if (result == true && mounted) {
      final allPets =
          ref.read(petsStreamProvider).valueOrNull ?? const <Pet>[];
      final targetSpecies = widget.pet.species.trim().toLowerCase();
      final friendNames = allPets
          .where(
            (p) =>
                p.id != widget.pet.id &&
                p.passedAwayAt != null &&
                p.species.trim().toLowerCase() == targetSpecies,
          )
          .map((p) => p.name)
          .toList();
      final rootNav = Navigator.of(context, rootNavigator: true);
      Navigator.of(context).pop('saved');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (rootNav.mounted) {
        await showPlanetCard(
          rootNav.context,
          pet: widget.pet,
          friendNames: friendNames,
        );
      }
    }
  }

  Future<void> _restoreFromMemorial() async {
    await ref.read(appDatabaseProvider).restorePetFromMemorial(widget.pet.id);
    HapticFeedback.mediumImpact();
    if (mounted) Navigator.of(context).pop('saved');
  }

  Future<void> _confirmDelete() async {
    final s = ref.read(stringsProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.removePetConfirmTitle(widget.pet.name)),
        content: Text(s.removePetConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.overdue,
              foregroundColor: Colors.white,
            ),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(appDatabaseProvider).softDeletePet(widget.pet.id);
    HapticFeedback.mediumImpact();
    if (mounted) Navigator.of(context).pop('deleted');
  }

  String? _nullIfEmpty(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String _formatDate(DateTime? date, AppStrings s) {
    if (date == null) return s.notSet;
    return '${date.day} ${s.shortMonthName(date.month)} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
              maxHeight: MediaQuery.of(context).size.height * 0.90,
            ),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF221F1C).withValues(alpha: 0.72)
                  : Colors.white.withValues(alpha: 0.68),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(32),
              ),
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.78),
                  width: 1.0,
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
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.editPetTitle(widget.pet.name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.headingStyle(
                              fontSize: 22,
                              color: onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        PressableScale(
                          onTap: _saving ? null : _save,
                          child: Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              gradient: const LinearGradient(
                                colors: [AppColors.ctaStart, AppColors.ctaEnd],
                              ),
                            ),
                            alignment: Alignment.center,
                            child: _saving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.ink,
                                    ),
                                  )
                                : Text(
                                    s.saveChangesButton,
                                    style: AppTheme.headingStyle(
                                      fontSize: 14,
                                      color: AppColors.ink,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_submitError != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                      child: InlineFieldError(message: _submitError),
                    ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Column(
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    PetAvatarArt(
                                      species: _speciesController.text.isEmpty
                                          ? widget.pet.species
                                          : _speciesController.text,
                                      photoRef: _photoRef,
                                      size: 88,
                                    ),
                                    if (_photoRef != null)
                                      Positioned(
                                        right: -2,
                                        bottom: -2,
                                        child: Semantics(
                                          button: true,
                                          label: s.recropPhoto,
                                          child: Tooltip(
                                            message: s.recropPhoto,
                                            child: PressableScale(
                                              onTap: _recropPhoto,
                                              child: Container(
                                                width: 30,
                                                height: 30,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: AppColors.peach,
                                                  border: Border.all(
                                                    color: Colors.white,
                                                    width: 2,
                                                  ),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: AppColors.ink
                                                          .withValues(
                                                            alpha: 0.2,
                                                          ),
                                                      blurRadius: 6,
                                                      offset: const Offset(
                                                        0,
                                                        2,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                alignment: Alignment.center,
                                                child: const Icon(
                                                  Icons.crop_rounded,
                                                  size: 15,
                                                  color: AppColors.ink,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 4,
                                  runSpacing: 4,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    TextButton.icon(
                                      onPressed: _pickPhoto,
                                      icon: const Icon(
                                        Icons.photo_library_outlined,
                                        size: 16,
                                      ),
                                      label: Text(
                                        _photoRef == null
                                            ? s.addPhoto
                                            : s.changePhoto,
                                      ),
                                    ),
                                    if (_photoRef != null)
                                      TextButton(
                                        onPressed: () => setState(() {
                                          _photoRef = null;
                                          _originalPhotoBytes = null;
                                        }),
                                        child: Text(
                                          s.removePhoto,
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
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _EditLabel(s.nameLabel, subtextColor),
                              ),
                              SizedBox(
                                width: 92,
                                child: _EditLabel(s.genderLabel, subtextColor),
                              ),
                            ],
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: GlassSurface(
                                  borderRadius: 16,
                                  borderColor: _nameError != null
                                      ? AppColors.overdue
                                      : null,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  child: TextField(
                                    controller: _nameController,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    onChanged: (_) =>
                                        setState(() => _nameError = null),
                                    decoration: const InputDecoration(
                                      border: InputBorder.none,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _EditGenderToggle(
                                value: _gender,
                                maleTooltip: s.genderMale,
                                femaleTooltip: s.genderFemale,
                                onChanged: (v) => setState(() => _gender = v),
                              ),
                            ],
                          ),
                          InlineFieldError(message: _nameError),
                          const SizedBox(height: 12),
                          _EditLabel(s.speciesLabel, subtextColor),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final (value, _) in _speciesPresets)
                                ChoiceChip(
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  showCheckmark: false,
                                  label: Text(s.speciesName(value)),
                                  selected:
                                      _speciesController.text
                                          .trim()
                                          .toLowerCase() ==
                                      value,
                                  selectedColor: AppColors.peach,
                                  onSelected: (_) => setState(() {
                                    if (_speciesController.text
                                            .trim()
                                            .toLowerCase() !=
                                        value) {
                                      _breedController.clear();
                                    }
                                    _speciesController.text = value;
                                    _speciesError = null;
                                  }),
                                ),
                            ],
                          ),
                          if (_speciesController.text
                                  .trim()
                                  .toLowerCase() ==
                              'other') ...[
                            const SizedBox(height: 8),
                            GlassSurface(
                              borderRadius: 16,
                              borderColor: _speciesError != null
                                  ? AppColors.overdue
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: TextField(
                                controller: _speciesController,
                                onChanged: (_) =>
                                    setState(() => _speciesError = null),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                          ],
                          InlineFieldError(message: _speciesError),
                          const SizedBox(height: 12),
                          _EditLabel(s.breedLabel, subtextColor),
                          BreedPickerField(
                            controller: _breedController,
                            species: _speciesController.text,
                            isThai: s.isThai,
                          ),
                          const SizedBox(height: 12),
                          _BirthdayAdoptionRow(
                            birthdayLabel: s.birthdayLabel,
                            adoptionDateLabel: s.adoptionDateLabel,
                            birthDateText: _formatDate(_birthDate, s),
                            adoptionDateText: _formatDate(_adoptionDate, s),
                            hasBirthDate: _birthDate != null,
                            hasAdoptionDate: _adoptionDate != null,
                            adoptionError: _adoptionError,
                            onTapBirthDate: _pickBirthDate,
                            onTapAdoptionDate: _pickAdoptionDate,
                          ),
                          InlineFieldError(message: _adoptionError),
                          const SizedBox(height: 12),
                          _EditLabel(s.sizeLabelTitle, subtextColor),
                          GlassSegmentedControl<String>(
                            options: const ['small', 'medium', 'large'],
                            selected: _sizeClass,
                            labelBuilder: s.sizeLabel,
                            onChanged: (v) => setState(() => _sizeClass = v),
                          ),
                          const SizedBox(height: 12),
                          _EditLabel(s.microchipLabel, subtextColor),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _microchipController,
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                hintText: s.microchipHint,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _EditLabel(s.notesLabel, subtextColor),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _notesController,
                              maxLines: 3,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                hintText: s.petNotesHint,
                              ),
                            ),
                          ),
                          if (widget.pet.passedAwayAt != null) ...[
                            const SizedBox(height: 12),
                            _EditLabel(s.memorialNoteLabel, subtextColor),
                            GlassSurface(
                              borderRadius: 16,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: TextField(
                                controller: _memorialNoteController,
                                maxLines: 3,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  hintText: s.memorialNoteHint(
                                    widget.pet.name,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          Divider(
                            height: 1,
                            color: onSurface.withValues(alpha: 0.12),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            s.lifeEventsHeader,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: subtextColor,
                            ),
                          ),
                          const SizedBox(height: 8),
                          PressableScale(
                            onTap: widget.pet.passedAwayAt == null
                                ? _openMarkPassedAway
                                : _restoreFromMemorial,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6B6580).withValues(
                                  alpha: isDark ? 0.18 : 0.08,
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: const Color(0xFF6B6580).withValues(
                                    alpha: isDark ? 0.35 : 0.25,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFF6B6580).withValues(
                                        alpha: isDark ? 0.28 : 0.14,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.favorite_border_rounded,
                                      size: 18,
                                      color: Color(0xFF6B6580),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      widget.pet.passedAwayAt == null
                                          ? s.markAsPassedAway
                                          : s.restoreFromMemorial,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: onSurface,
                                          ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: subtextColor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (widget.pet.passedAwayAt == null) ...[
                            const SizedBox(height: 6),
                            Text(
                              s.markAsPassedAwayHint,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: subtextColor,
                              ),
                            ),
                          ],
                          const SizedBox(height: 22),
                          Center(
                            child: Column(
                              children: [
                                TextButton.icon(
                                  onPressed: _confirmDelete,
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: AppColors.overdue,
                                  ),
                                  label: Text(
                                    s.deletePetAction,
                                    style: const TextStyle(
                                      color: AppColors.overdue,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text(
                                  s.deletePetHint,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: subtextColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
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

class _EditGenderToggle extends StatelessWidget {
  const _EditGenderToggle({
    required this.value,
    required this.maleTooltip,
    required this.femaleTooltip,
    required this.onChanged,
  });

  final String? value;
  final String maleTooltip;
  final String femaleTooltip;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    Widget btn(String code, IconData icon, Color activeColor, String tip) {
      final selected = value == code;
      return Tooltip(
        message: tip,
        child: PressableScale(
          onTap: () => onChanged(selected ? null : code),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 42,
            height: 46,
            decoration: BoxDecoration(
              color: selected
                  ? activeColor.withValues(alpha: isDark ? 0.35 : 0.28)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.10)
                        : Colors.white.withValues(alpha: 0.60)),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? activeColor
                    : Colors.white.withValues(alpha: isDark ? 0.20 : 0.85),
                width: selected ? 1.5 : 1,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 20,
              color: selected ? activeColor : onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn('male', Icons.male_rounded, AppColors.sexMale, maleTooltip),
        const SizedBox(width: 6),
        btn('female', Icons.female_rounded, AppColors.sexFemale, femaleTooltip),
      ],
    );
  }
}

class _MarkPassedAwaySheet extends ConsumerStatefulWidget {
  const _MarkPassedAwaySheet({required this.pet});

  final Pet pet;

  @override
  ConsumerState<_MarkPassedAwaySheet> createState() =>
      _MarkPassedAwaySheetState();
}

class _MarkPassedAwaySheetState extends ConsumerState<_MarkPassedAwaySheet> {
  static const Color _memorialAccent = Color(0xFF6B6580);

  late DateTime _passedAwayAt;
  final TextEditingController _noteController = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _passedAwayAt = DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final minDate = widget.pet.birthDate ?? DateTime(now.year - 30);
    final picked = await showDatePicker(
      context: context,
      initialDate: _passedAwayAt.isBefore(minDate) ? minDate : _passedAwayAt,
      firstDate: minDate,
      lastDate: today,
    );
    if (picked != null && mounted) {
      setState(
        () => _passedAwayAt = DateTime(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _confirm() async {
    setState(() => _saving = true);
    try {
      final note = _noteController.text.trim();
      await ref
          .read(appDatabaseProvider)
          .markPetPassedAway(
            petId: widget.pet.id,
            passedAwayAt: _passedAwayAt,
            memorialNote: note.isEmpty ? null : note,
          );
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final dateText =
        '${_passedAwayAt.day} ${s.shortMonthName(_passedAwayAt.month)} ${_passedAwayAt.year}';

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
                  ? const Color(0xFF221F1C).withValues(alpha: 0.92)
                  : Colors.white.withValues(alpha: 0.92),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(32),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: onSurface.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _memorialAccent.withValues(alpha: 0.14),
                      ),
                      child: const Icon(
                        Icons.favorite_border_rounded,
                        color: _memorialAccent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      s.markPassedAwayTitle(widget.pet.name),
                      style: AppTheme.headingStyle(
                        fontSize: 24,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.markPassedAwayBody(widget.pet.name),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: subtextColor,
                      ),
                    ),
                    const SizedBox(height: 16),
                    PressableScale(
                      onTap: _pickDate,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: onSurface.withValues(alpha: 0.15),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.eventDetailDate.toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: subtextColor,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dateText,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: onSurface.withValues(alpha: 0.15),
                        ),
                      ),
                      child: TextField(
                        controller: _noteController,
                        maxLines: 2,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: s.memorialNoteHint(widget.pet.name),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _memorialAccent.withValues(
                          alpha: isDark ? 0.18 : 0.08,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _memorialAccent.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.whatChangesTitle,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            s.whatChangesRemindersStop,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: subtextColor,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            s.whatChangesMemorialCard(widget.pet.name),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: subtextColor,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            s.whatChangesCanUndo,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: subtextColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    PressableScale(
                      onTap: _saving ? null : _confirm,
                      child: Container(
                        height: 52,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: _memorialAccent,
                          borderRadius: BorderRadius.circular(26),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          s.markAsPassedAway,
                          style: AppTheme.headingStyle(
                            fontSize: 17,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(
                          s.cancel,
                          style: TextStyle(
                            color: subtextColor,
                            fontWeight: FontWeight.w700,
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
      ),
    );
  }
}

class _BirthdayAdoptionRow extends StatelessWidget {
  const _BirthdayAdoptionRow({
    required this.birthdayLabel,
    required this.adoptionDateLabel,
    required this.birthDateText,
    required this.adoptionDateText,
    required this.hasBirthDate,
    required this.hasAdoptionDate,
    required this.onTapBirthDate,
    required this.onTapAdoptionDate,
    this.adoptionError,
  });

  final String birthdayLabel;
  final String adoptionDateLabel;
  final String birthDateText;
  final String adoptionDateText;
  final bool hasBirthDate;
  final bool hasAdoptionDate;
  final String? adoptionError;
  final VoidCallback onTapBirthDate;
  final VoidCallback onTapAdoptionDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final onSurface = theme.colorScheme.onSurface;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _EditLabel(birthdayLabel, subtextColor),
              PressableScale(
                onTap: onTapBirthDate,
                child: GlassSurface(
                  borderRadius: 16,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            birthDateText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: hasBirthDate ? onSurface : subtextColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                          color: subtextColor,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _EditLabel(adoptionDateLabel, subtextColor),
              PressableScale(
                onTap: onTapAdoptionDate,
                child: GlassSurface(
                  borderRadius: 16,
                  borderColor: adoptionError != null ? AppColors.overdue : null,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            adoptionDateText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: hasAdoptionDate ? onSurface : subtextColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                          color: subtextColor,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditLabel extends StatelessWidget {
  const _EditLabel(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

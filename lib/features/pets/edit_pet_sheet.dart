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

  DateTime? _birthDate;
  DateTime? _adoptionDate;
  late String _sizeClass;
  String? _photoRef;
  Uint8List? _originalPhotoBytes;
  bool _saving = false;
  String? _nameError;
  String? _speciesError;
  String? _adoptionError;

  static const List<(String, String)> _speciesPresets = [
    ('dog', 'Dog'),
    ('cat', 'Cat'),
    ('rabbit', 'Rabbit'),
    ('bird', 'Bird'),
    ('hamster', 'Hamster'),
    ('fish', 'Fish'),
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
    final initial = _clampDate(
      _birthDate ?? DateTime(now.year - 1, now.month, now.day),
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

    setState(() => _saving = true);
    try {
      await ref
          .read(appDatabaseProvider)
          .updatePet(
            id: widget.pet.id,
            name: name,
            species: species.toLowerCase(),
            breed: _nullIfEmpty(_breedController.text),
            birthDate: _birthDate,
            adoptionDate: _adoptionDate,
            sizeClass: _sizeClass,
            microchip: _nullIfEmpty(_microchipController.text),
            notes: _nullIfEmpty(_notesController.text),
            photoRef: _photoRef,
            updatePhoto: true,
          );
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop('saved');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${widget.pet.name}?'),
        content: const Text(
          'This removes the pet profile and pauses their active reminders.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.overdue,
              foregroundColor: Colors.white,
            ),
            child: const Text('Remove'),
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

  String _formatDate(DateTime? date) {
    if (date == null) return 'Not set';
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
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Edit ${widget.pet.name}',
                          style: AppTheme.headingStyle(
                            fontSize: 22,
                            color: onSurface,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _confirmDelete,
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppColors.overdue,
                          ),
                          label: const Text(
                            'Delete',
                            style: TextStyle(color: AppColors.overdue),
                          ),
                        ),
                      ],
                    ),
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
                          _EditLabel('Name', subtextColor),
                          GlassSurface(
                            borderRadius: 16,
                            borderColor: _nameError != null
                                ? AppColors.overdue
                                : null,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              onChanged: (_) =>
                                  setState(() => _nameError = null),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          InlineFieldError(message: _nameError),
                          const SizedBox(height: 12),
                          _EditLabel('Species', subtextColor),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final (value, _) in _speciesPresets)
                                ChoiceChip(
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
                          const SizedBox(height: 8),
                          GlassSurface(
                            borderRadius: 16,
                            borderColor: _speciesError != null
                                ? AppColors.overdue
                                : null,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _speciesController,
                              onChanged: (_) =>
                                  setState(() => _speciesError = null),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                // hintText: s.speciesCustomHint,
                              ),
                            ),
                          ),
                          InlineFieldError(message: _speciesError),
                          const SizedBox(height: 12),
                          _EditLabel(s.breedLabel, subtextColor),
                          BreedPickerField(
                            controller: _breedController,
                            species: _speciesController.text,
                            isThai: s.isThai,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _EditLabel('Birthday', subtextColor),
                                    PressableScale(
                                      onTap: _pickBirthDate,
                                      child: GlassSurface(
                                        borderRadius: 16,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 12,
                                        ),
                                        child: Text(
                                          _formatDate(_birthDate),
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: onSurface,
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
                                    _EditLabel('Adoption date', subtextColor),
                                    PressableScale(
                                      onTap: _pickAdoptionDate,
                                      child: GlassSurface(
                                        borderRadius: 16,
                                        borderColor: _adoptionError != null
                                            ? AppColors.overdue
                                            : null,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 12,
                                        ),
                                        child: Text(
                                          _formatDate(_adoptionDate),
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: onSurface,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          InlineFieldError(message: _adoptionError),
                          const SizedBox(height: 12),
                          _EditLabel('Size', subtextColor),
                          GlassSegmentedControl<String>(
                            options: const ['small', 'medium', 'large'],
                            selected: _sizeClass,
                            labelBuilder: (s) => switch (s) {
                              'small' => 'Small',
                              'large' => 'Large',
                              _ => 'Medium',
                            },
                            onChanged: (s) => setState(() => _sizeClass = s),
                          ),
                          const SizedBox(height: 12),
                          _EditLabel('Microchip', subtextColor),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _microchipController,
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: 'Optional ID',
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _EditLabel('Notes', subtextColor),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _notesController,
                              maxLines: 3,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText:
                                    'Allergies, vet contact, preferences...',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    child: PressableScale(
                      onTap: _saving ? null : _save,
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
                          'Save changes',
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

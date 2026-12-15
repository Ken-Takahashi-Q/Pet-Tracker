import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/breed_picker_field.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/inline_field_error.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../core/widgets/pet_photo_cropper.dart';
import '../../core/widgets/pet_photo_image.dart';
import '../../data/local/database_providers.dart';

/// Screen 2: Create Pet (`CreatePet.dc.html` + `RunHome.dc.html` celebration).
class CreatePetScreen extends ConsumerStatefulWidget {
  const CreatePetScreen({super.key});

  @override
  ConsumerState<CreatePetScreen> createState() => _CreatePetScreenState();
}

class _CreatePetScreenState extends ConsumerState<CreatePetScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _customSpeciesController =
      TextEditingController();
  final TextEditingController _breedController = TextEditingController();

  String? _gender;
  String _species = 'dog';
  DateTime? _birthDate;
  DateTime? _adoptionDate;
  bool _adoptionManuallyEdited = false;
  String _sizeClass = 'medium';
  String? _photoRef;
  Uint8List? _originalPhotoBytes;
  bool _saving = false;

  String? _nameError;
  String? _customSpeciesError;
  String? _adoptionError;
  String? _submitError;

  static const List<(String, String)> _speciesOptions = [
    ('dog', 'Dog'),
    ('cat', 'Cat'),
    ('rabbit', 'Rabbit'),
    ('bird', 'Bird'),
    ('hamster', 'Hamster'),
    ('fish', 'Fish'),
    ('other', 'Other'),
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _customSpeciesController.dispose();
    _breedController.dispose();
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
      _birthDate ?? adoptionDay ?? DateTime(now.year - 2, now.month, now.day),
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
        if (_adoptionDate == null ||
            !_adoptionManuallyEdited ||
            _adoptionDate!.isBefore(normalized)) {
          _adoptionDate = normalized;
        }
        _adoptionError = null;
      });
    }
  }

  Future<void> _pickAdoptionDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final minDate = _birthDate ?? DateTime(now.year - 30);
    final initial = _clampDate(
      _adoptionDate ?? _birthDate ?? today,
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
        _adoptionManuallyEdited = true;
        _adoptionError = null;
      });
    }
  }

  Future<void> _savePet() async {
    final s = ref.read(stringsProvider);
    final name = _nameController.text.trim();
    final customSpecies = _customSpeciesController.text.trim();

    final nameError = name.isEmpty ? s.enterPetNameWarning : null;
    final customSpeciesError = (_species == 'other' && customSpecies.isEmpty)
        ? s.enterSpeciesWarning
        : null;
    final adoptionError =
        (_birthDate != null &&
            _adoptionDate != null &&
            _adoptionDate!.isBefore(_birthDate!))
        ? s.adoptionBeforeBirthdayWarning
        : null;

    if (nameError != null ||
        customSpeciesError != null ||
        adoptionError != null) {
      setState(() {
        _nameError = nameError;
        _customSpeciesError = customSpeciesError;
        _adoptionError = adoptionError;
        _submitError = null;
      });
      return;
    }

    final resolvedSpecies = _species == 'other' ? customSpecies : _species;
    final breed = _breedController.text.trim();

    setState(() {
      _saving = true;
      _submitError = null;
    });
    try {
      final db = ref.read(appDatabaseProvider);
      final householdId = await ref.read(localHouseholdIdProvider.future);
      final petId = await db.addPet(
        householdId: householdId,
        name: name,
        gender: _gender,
        species: resolvedSpecies,
        breed: breed.isEmpty ? null : breed,
        birthDate: _birthDate,
        adoptionDate: _adoptionDate,
        sizeClass: _sizeClass,
        photoRef: _photoRef,
      );

      HapticFeedback.mediumImpact();
      if (!mounted) return;
      await _showWelcomeHomeCelebration(
        s: s,
        name: name,
        species: resolvedSpecies,
        photoRef: _photoRef,
      );
      if (mounted && context.canPop()) {
        context.pop(petId);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitError = 'Could not save pet: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showWelcomeHomeCelebration({
    required AppStrings s,
    required String name,
    required String species,
    String? photoRef,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: AppColors.ink.withValues(alpha: 0.25),
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (dialogContext, _, _) {
        return _WelcomeHomeModal(
          title: s.welcomeHome(name),
          ctaLabel: s.goToToday,
          species: species,
          photoRef: photoRef,
          onDone: () => Navigator.of(dialogContext).pop(),
        );
      },
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '';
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
    final typedName = _nameController.text.trim();
    final ctaLabel = s.savePetCta(typedName);

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    PressableScale(
                      onTap: () {
                        if (context.canPop()) context.pop();
                      },
                      child: GlassSurface(
                        borderRadius: 20,
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Center(
                            child: Text(
                              '×',
                              style: AppTheme.headingStyle(
                                fontSize: 22,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Text(
                      s.meetYourPet,
                      style: AppTheme.headingStyle(
                        fontSize: 22,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                  children: [
                    FadeSlideIn(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF463C32)
                                      .withValues(alpha: 0.18),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 280),
                              switchInCurve: Curves.easeOutBack,
                              transitionBuilder: (child, anim) =>
                                  FadeTransition(
                                    opacity: anim,
                                    child: ScaleTransition(
                                      scale: anim,
                                      child: child,
                                    ),
                                  ),
                              child: PetAvatarArt(
                                key: ValueKey('$_species:${_photoRef ?? ''}'),
                                species: _species,
                                photoRef: _photoRef,
                                size: 78,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                PressableScale(
                                  onTap: _pickPhoto,
                                  child: GlassSurface(
                                    borderRadius: 20,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.photo_library_outlined,
                                          size: 16,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          _photoRef == null
                                              ? s.addPhoto
                                              : s.changePhoto,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                color:
                                                    theme.colorScheme.onSurface,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_photoRef != null) ...[
                                  PressableScale(
                                    onTap: _recropPhoto,
                                    child: GlassSurface(
                                      borderRadius: 20,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.crop_rounded,
                                            size: 16,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            s.recropPhoto,
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  color: theme
                                                      .colorScheme
                                                      .onSurface,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  PressableScale(
                                    onTap: () => setState(() {
                                      _photoRef = null;
                                      _originalPhotoBytes = null;
                                    }),
                                    child: GlassSurface(
                                      borderRadius: 20,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        s.removePhoto,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.overdue,
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 40),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: _FieldLabel(s.nameLabel)),
                              SizedBox(
                                width: 88,
                                child: _FieldLabel(s.genderLabel),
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
                                    onChanged: (_) => setState(() {
                                      _nameError = null;
                                      _submitError = null;
                                    }),
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                    decoration: const InputDecoration(
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _GenderToggle(
                                value: _gender,
                                maleTooltip: s.genderMale,
                                femaleTooltip: s.genderFemale,
                                onChanged: (v) => setState(() => _gender = v),
                              ),
                            ],
                          ),
                          InlineFieldError(message: _nameError),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 80),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel(s.speciesLabel),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final (value, _) in _speciesOptions)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: PressableScale(
                                      onTap: () {
                                        if (_species == value) return;
                                        setState(() {
                                          _species = value;
                                          _breedController.clear();
                                          _customSpeciesError = null;
                                          _submitError = null;
                                        });
                                      },
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        height: 34,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _species == value
                                              ? AppColors.peach
                                              : Colors.white.withValues(
                                                  alpha: 0.55,
                                                ),
                                          borderRadius: BorderRadius.circular(
                                            17,
                                          ),
                                          border: Border.all(
                                            color: _species == value
                                                ? AppColors.peach
                                                : Colors.white.withValues(
                                                    alpha: 0.85,
                                                  ),
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          s.speciesName(value),
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.ink,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            child: _species == 'other'
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        GlassSurface(
                                          borderRadius: 16,
                                          borderColor:
                                              _customSpeciesError != null
                                              ? AppColors.overdue
                                              : null,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                          ),
                                          child: TextField(
                                            controller:
                                                _customSpeciesController,
                                            textCapitalization:
                                                TextCapitalization.words,
                                            onChanged: (_) => setState(() {
                                              _customSpeciesError = null;
                                              _submitError = null;
                                            }),
                                            decoration: const InputDecoration(
                                              border: InputBorder.none,
                                              hintText: 'What kind of pet? (e.g. Hedgehog)',
                                            ),
                                          ),
                                        ),
                                        InlineFieldError(
                                          message: _customSpeciesError,
                                        ),
                                      ],
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                          const SizedBox(height: 10),
                          _FieldLabel(s.breedLabel),
                          BreedPickerField(
                            controller: _breedController,
                            species: _species == 'other'
                                ? _customSpeciesController.text
                                : _species,
                            isThai: s.isThai,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 120),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _FieldLabel(s.birthdayLabel),
                                    PressableScale(
                                      onTap: _pickBirthDate,
                                      child: GlassSurface(
                                        borderRadius: 16,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: SizedBox(
                                          height: 42,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  _formatDate(_birthDate),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color:
                                                            _birthDate == null
                                                            ? theme
                                                                  .colorScheme
                                                                  .onSurfaceVariant
                                                            : theme
                                                                  .colorScheme
                                                                  .onSurface,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Icon(
                                                Icons.calendar_today_outlined,
                                                size: 16,
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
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
                                    _FieldLabel(s.adoptionDateLabel),
                                    PressableScale(
                                      onTap: _pickAdoptionDate,
                                      child: GlassSurface(
                                        borderRadius: 16,
                                        borderColor: _adoptionError != null
                                            ? AppColors.overdue
                                            : null,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: SizedBox(
                                          height: 42,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  _formatDate(_adoptionDate),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color:
                                                            _adoptionDate ==
                                                                null
                                                            ? theme
                                                                  .colorScheme
                                                                  .onSurfaceVariant
                                                            : theme
                                                                  .colorScheme
                                                                  .onSurface,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Icon(
                                                Icons.calendar_today_outlined,
                                                size: 16,
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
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
                          ),
                          InlineFieldError(message: _adoptionError),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 160),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel(s.sizeLabelTitle),
                          GlassSegmentedControl<String>(
                            height: 40,
                            options: const ['small', 'medium', 'large'],
                            selected: _sizeClass,
                            labelBuilder: s.sizeLabel,
                            onChanged: (value) =>
                                setState(() => _sizeClass = value),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_submitError != null) ...[
                      InlineFieldError(message: _submitError),
                      const SizedBox(height: 8),
                    ],
                    PressableScale(
                      onTap: _saving ? null : _savePet,
                      child: Container(
                        height: 50,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(25),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [AppColors.ctaStart, AppColors.ctaEnd],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFC86E50)
                                  .withValues(alpha: 0.35),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: _saving
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: AppColors.ink,
                                ),
                              )
                            : Text(
                                ctaLabel,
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
            ],
          ),
        ),
      ),
    );
  }
}

class _GenderToggle extends StatelessWidget {
  const _GenderToggle({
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
            width: 40,
            height: 40,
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

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(fontWeight: FontWeight.w800, color: AppColors.subtext),
      ),
    );
  }
}

class _WelcomeHomeModal extends StatefulWidget {
  const _WelcomeHomeModal({
    required this.title,
    required this.ctaLabel,
    required this.species,
    required this.onDone,
    this.photoRef,
  });

  final String title;
  final String ctaLabel;
  final String species;
  final String? photoRef;
  final VoidCallback onDone;

  @override
  State<_WelcomeHomeModal> createState() => _WelcomeHomeModalState();
}

class _WelcomeHomeModalState extends State<_WelcomeHomeModal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounceController;
  late final Animation<double> _bounceOffset;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
    _bounceOffset = Tween<double>(begin: 0, end: -10).animate(
      CurvedAnimation(parent: _bounceController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: GlassSurface(
            borderRadius: 30,
            fillAlpha: 0.88,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _bounceOffset,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, _bounceOffset.value),
                    child: child,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 4),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFFD696).withValues(alpha: 0.7),
                          blurRadius: 28,
                          spreadRadius: 6,
                        ),
                      ],
                    ),
                    child: PetAvatarArt(
                      species: widget.species,
                      photoRef: widget.photoRef,
                      size: 112,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  widget.title,
                  style: AppTheme.headingStyle(
                    fontSize: 26,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                PressableScale(
                  onTap: widget.onDone,
                  child: Container(
                    height: 52,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: const LinearGradient(
                        colors: [AppColors.ctaStart, AppColors.ctaEnd],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      widget.ctaLabel,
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
}

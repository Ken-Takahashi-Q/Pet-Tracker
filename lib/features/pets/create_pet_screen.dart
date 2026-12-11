import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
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

  String _species = 'dog';
  DateTime? _birthDate;
  bool _useApproxAge = false;
  String? _approxAgeLabel;
  String _sizeClass = 'medium';
  bool _addSuggestedSchedule = true;
  bool _saving = false;

  static const List<(String, String)> _speciesOptions = [
    ('dog', 'Dog'),
    ('cat', 'Cat'),
    ('rabbit', 'Rabbit'),
    ('bird', 'Bird'),
    ('other', 'Other'),
  ];

  static const List<(String, int)> _approxAgeOptions = [
    ('< 1 yr', 6),
    ('1–3 yrs', 24),
    ('4–7 yrs', 60),
    ('8+ yrs', 108),
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _customSpeciesController.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 2, now.month, now.day),
      firstDate: DateTime(now.year - 30),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() {
        _birthDate = picked;
        _useApproxAge = false;
        _approxAgeLabel = null;
      });
    }
  }

  DateTime? _resolvedBirthDate() {
    if (!_useApproxAge) return _birthDate;
    if (_approxAgeLabel == null) return null;
    final months = _approxAgeOptions
        .firstWhere((e) => e.$1 == _approxAgeLabel, orElse: () => ('', 24))
        .$2;
    final now = DateTime.now();
    return DateTime(now.year, now.month - months, now.day);
  }

  Future<void> _savePet() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your pet’s name')),
      );
      return;
    }

    final resolvedSpecies = _species == 'other' &&
            _customSpeciesController.text.trim().isNotEmpty
        ? _customSpeciesController.text.trim()
        : _species;

    setState(() => _saving = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final householdId = await ref.read(localHouseholdIdProvider.future);
      final petId = await db.addPet(
        householdId: householdId,
        name: name,
        species: resolvedSpecies,
        birthDate: _resolvedBirthDate(),
        sizeClass: _sizeClass,
      );

      if (_addSuggestedSchedule) {
        await db.addSuggestedReminders(
          householdId: householdId,
          petId: petId,
          species: resolvedSpecies,
        );
      }

      HapticFeedback.mediumImpact();
      if (!mounted) return;
      final s = ref.read(stringsProvider);
      await _showWelcomeHomeCelebration(
        s: s,
        name: name,
        species: resolvedSpecies,
      );
      if (mounted && context.canPop()) {
        context.pop(petId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save pet: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showWelcomeHomeCelebration({
    required AppStrings s,
    required String name,
    required String species,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: AppColors.ink.withValues(alpha: 0.25),
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (dialogContext, _, _) {
        return _WelcomeHomeModal(
          title: s.welcomeHome(name),
          subtitle: s.timelineStartsToday,
          ctaLabel: s.goToToday,
          species: species,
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

  String _formatDate(AppStrings s, DateTime? date) {
    if (date == null) return s.selectBirthdayHint;
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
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
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    PressableScale(
                      onTap: () {
                        if (context.canPop()) context.pop();
                      },
                      child: GlassSurface(
                        borderRadius: 22,
                        child: SizedBox(
                          width: 44,
                          height: 44,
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
                    const SizedBox(width: 44),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [
                    FadeSlideIn(
                      child: Center(
                        child: Column(
                          children: [
                            Container(
                              width: 140,
                              height: 140,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 4,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF463C32)
                                        .withValues(alpha: 0.18),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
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
                                  key: ValueKey(_species),
                                  species: _species,
                                  size: 132,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            GlassSurface(
                              borderRadius: 22,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              child: Text(
                                s.photoPickerSoon,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 40),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel(s.nameLabel),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: TextField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              onChanged: (_) => setState(() {}),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: 'e.g. Mochi',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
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
                                      onTap: () =>
                                          setState(() => _species = value),
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 180),
                                        height: 40,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _species == value
                                              ? AppColors.peach
                                              : Colors.white
                                                  .withValues(alpha: 0.55),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color: _species == value
                                                ? AppColors.peach
                                                : Colors.white
                                                    .withValues(alpha: 0.85),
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
                                    child: GlassSurface(
                                      borderRadius: 16,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                      ),
                                      child: TextField(
                                        controller: _customSpeciesController,
                                        textCapitalization:
                                            TextCapitalization.words,
                                        decoration: const InputDecoration(
                                          border: InputBorder.none,
                                          hintText:
                                              'What kind of pet? (e.g. Hedgehog)',
                                        ),
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 120),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel(s.birthdayLabel),
                          PressableScale(
                            onTap: _pickBirthDate,
                            child: GlassSurface(
                              borderRadius: 16,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: SizedBox(
                                height: 48,
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _formatDate(s, _birthDate),
                                      style:
                                          theme.textTheme.bodyLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: _birthDate == null
                                            ? theme.colorScheme.onSurfaceVariant
                                            : theme.colorScheme.onSurface,
                                      ),
                                    ),
                                    Icon(
                                      Icons.calendar_today_outlined,
                                      size: 18,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: () => setState(
                              () => _useApproxAge = !_useApproxAge,
                            ),
                            child: Text(
                              _useApproxAge
                                  ? s.hideApproxAge
                                  : s.approxAgeToggle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            child: _useApproxAge
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        for (final (label, _)
                                            in _approxAgeOptions)
                                          ChoiceChip(
                                            label: Text(label),
                                            selected: _approxAgeLabel == label,
                                            selectedColor: AppColors.peach,
                                            onSelected: (_) => setState(
                                              () => _approxAgeLabel = label,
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
                    const SizedBox(height: 14),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 160),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel(s.sizeLabelTitle),
                          GlassSegmentedControl<String>(
                            options: const ['small', 'medium', 'large'],
                            selected: _sizeClass,
                            labelBuilder: s.sizeLabel,
                            onChanged: (value) =>
                                setState(() => _sizeClass = value),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 200),
                      child: GlassSurface(
                        borderRadius: 20,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.suggestedCareTitle,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    s.suggestedCareSubtitle,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: _addSuggestedSchedule,
                              activeTrackColor: AppColors.peach,
                              onChanged: (value) =>
                                  setState(() => _addSuggestedSchedule = value),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: PressableScale(
                  onTap: _saving ? null : _savePet,
                  child: Container(
                    height: 58,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(29),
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
                          color: const Color(0xFFC86E50).withValues(alpha: 0.35),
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
                              fontSize: 20,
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
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.subtext,
            ),
      ),
    );
  }
}

class _WelcomeHomeModal extends StatefulWidget {
  const _WelcomeHomeModal({
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.species,
    required this.onDone,
  });

  final String title;
  final String subtitle;
  final String ctaLabel;
  final String species;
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
                    child: PetAvatarArt(species: widget.species, size: 112),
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
                const SizedBox(height: 6),
                Text(
                  widget.subtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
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

import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';

/// Opens a Liquid Glass bottom sheet to edit [pet] or delete it.
/// Returns `'saved'`, `'deleted'`, or `null`.
Future<String?> showEditPetSheet(
  BuildContext context, {
  required Pet pet,
}) {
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
  bool _saving = false;

  static const List<(String, String)> _speciesPresets = [
    ('dog', 'Dog'),
    ('cat', 'Cat'),
    ('rabbit', 'Rabbit'),
    ('bird', 'Bird'),
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.pet.name);
    _speciesController = TextEditingController(text: widget.pet.species);
    _breedController = TextEditingController(text: widget.pet.breed ?? '');
    _microchipController =
        TextEditingController(text: widget.pet.microchip ?? '');
    _notesController = TextEditingController(text: widget.pet.notes ?? '');
    _birthDate = widget.pet.birthDate;
    _adoptionDate = widget.pet.adoptionDate;
    _sizeClass = widget.pet.sizeClass ?? 'medium';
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

  Future<void> _pickDate({
    required DateTime? current,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime(now.year - 1, now.month, now.day),
      firstDate: DateTime(now.year - 30),
      lastDate: now,
    );
    if (picked != null && mounted) {
      onPicked(picked);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final species = _speciesController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a name')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(appDatabaseProvider).updatePet(
            id: widget.pet.id,
            name: name,
            species: species.isEmpty ? 'other' : species.toLowerCase(),
            breed: _nullIfEmpty(_breedController.text),
            birthDate: _birthDate,
            adoptionDate: _adoptionDate,
            sizeClass: _sizeClass,
            microchip: _nullIfEmpty(_microchipController.text),
            notes: _nullIfEmpty(_notesController.text),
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
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.90,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [
                        const Color(0xFF2B2724).withValues(alpha: 0.92),
                        AppColors.darkBackground.withValues(alpha: 0.96),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.90),
                        AppColors.bgMid.withValues(alpha: 0.94),
                      ],
              ),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(32)),
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: isDark ? 0.22 : 0.90),
                  width: 1.2,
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
                          _EditLabel('Name', subtextColor),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _EditLabel('Species', subtextColor),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final (value, label) in _speciesPresets)
                                ChoiceChip(
                                  label: Text(label),
                                  selected: _speciesController.text
                                          .trim()
                                          .toLowerCase() ==
                                      value,
                                  selectedColor: AppColors.peach,
                                  onSelected: (_) => setState(
                                    () => _speciesController.text = value,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _speciesController,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: 'dog, cat, rabbit, bird, or custom',
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _EditLabel('Breed', subtextColor),
                          GlassSurface(
                            borderRadius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: TextField(
                              controller: _breedController,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: 'Optional',
                              ),
                            ),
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
                                      onTap: () => _pickDate(
                                        current: _birthDate,
                                        onPicked: (d) =>
                                            setState(() => _birthDate = d),
                                      ),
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
                                      onTap: () => _pickDate(
                                        current: _adoptionDate,
                                        onPicked: (d) =>
                                            setState(() => _adoptionDate = d),
                                      ),
                                      child: GlassSurface(
                                        borderRadius: 16,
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
                                hintText: 'Allergies, vet contact, preferences...',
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
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
            ),
      ),
    );
  }
}

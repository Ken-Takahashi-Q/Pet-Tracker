import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/card_image_saver.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../core/widgets/pet_photo_image.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../../domain/breeds.dart';
import '../../domain/event_display.dart';
import '../../domain/weight_insights.dart';

/// Opens a modal bottom sheet displaying the Veterinary Record ID card with a
/// pet selector and PNG download button. Returns `true` when a card is saved.
Future<bool?> showVetRecordCardSheet(
  BuildContext context, {
  String? initialPetId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (_) => _VetRecordCardSheet(initialPetId: initialPetId),
  );
}

class _VetRecordCardSheet extends ConsumerStatefulWidget {
  const _VetRecordCardSheet({this.initialPetId});

  final String? initialPetId;

  @override
  ConsumerState<_VetRecordCardSheet> createState() =>
      _VetRecordCardSheetState();
}

class _VetRecordCardSheetState extends ConsumerState<_VetRecordCardSheet> {
  final GlobalKey _cardKey = GlobalKey();
  String? _selectedPetId;
  bool _downloading = false;

  @override
  void initState() {
    super.initState();
    _selectedPetId = widget.initialPetId;
  }

  String _fullDate(DateTime date, AppStrings s) =>
      '${date.day} ${s.shortMonthName(date.month)} ${date.year}';

  String _ageText(DateTime birthDate, AppStrings s) {
    final now = DateTime.now();
    var years = now.year - birthDate.year;
    var months = now.month - birthDate.month;
    if (now.day < birthDate.day) months -= 1;
    if (months < 0) {
      years -= 1;
      months += 12;
    }
    if (years <= 0 && months <= 0) {
      final days = now.difference(birthDate).inDays.clamp(0, 30);
      return s.ageDaysOld(days);
    }
    return s.ageYearsMonthsOld(years < 0 ? 0 : years, months < 0 ? 0 : months);
  }

  Future<void> _downloadCard(Pet pet) async {
    if (_downloading) return;
    final s = ref.read(stringsProvider);
    setState(() => _downloading = true);
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.vetCardSaveFailed)),
          );
        }
        return;
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.vetCardSaveFailed)),
          );
        }
        return;
      }
      final safeName = pet.name
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      final fileName =
          'vet_record_${safeName.isEmpty ? 'pet' : safeName}_${DateTime.now().millisecondsSinceEpoch}.png';
      final savedPath = await saveCardPng(
        byteData.buffer.asUint8List(),
        fileName,
      );
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      if (savedPath != null) {
        Navigator.of(context).pop(true);
        messenger.showSnackBar(
          SnackBar(content: Text(s.vetCardSavedSnack(savedPath))),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(content: Text(s.vetCardSaveFailed)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.vetCardSaveFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final weightUnit = ref.watch(weightUnitProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final dividerColor = onSurface.withValues(alpha: 0.10);

    final allPets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final pets = <Pet>[
      for (final p in allPets)
        if (p.passedAwayAt == null) p,
      for (final p in allPets)
        if (p.passedAwayAt != null) p,
    ];
    final pet =
        pets.where((p) => p.id == _selectedPetId).firstOrNull ??
        pets.firstOrNull;

    final events = pet == null
        ? const <Event>[]
        : (ref.watch(timelineStreamProvider(pet.id)).valueOrNull ??
              const <Event>[]);
    final allReminders =
        ref.watch(upcomingRemindersStreamProvider).valueOrNull ??
        const <Reminder>[];
    final petReminders = pet == null
        ? const <Reminder>[]
        : allReminders.where((r) => r.petId == pet.id).toList();

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: 18,
          sigmaY: 18,
          tileMode: ui.TileMode.clamp,
        ),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.92,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF221F1C).withValues(alpha: 0.88)
                : const Color(0xFFFAF7F2).withValues(alpha: 0.92),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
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
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.createVetCard,
                        style: AppTheme.headingStyle(
                          fontSize: 22,
                          color: onSurface,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(Icons.close_rounded, color: onSurface),
                      ),
                    ],
                  ),
                ),
                if (pets.length > 1)
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: pets.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final item = pets[index];
                        final selected = item.id == pet?.id;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedPetId = item.id),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.peach
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.10)
                                        : Colors.white.withValues(alpha: 0.70)),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: selected
                                    ? AppColors.peach
                                    : onSurface.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PetAvatarArt(
                                  species: item.species,
                                  photoRef: item.photoRef,
                                  size: 20,
                                  borderRadius: 10,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  item.name,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: selected ? AppColors.ink : onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (pet == null)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      s.petNotFound,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: subtextColor,
                      ),
                    ),
                  )
                else ...[
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                      child: _buildCard(
                        context: context,
                        pet: pet,
                        events: events,
                        reminders: petReminders,
                        weightUnit: weightUnit,
                        s: s,
                        isDark: isDark,
                        onSurface: onSurface,
                        subtextColor: subtextColor,
                        dividerColor: dividerColor,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                    child: PressableScale(
                      onTap: _downloading ? null : () => _downloadCard(pet),
                      child: Container(
                        height: 50,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(25),
                          gradient: const LinearGradient(
                            colors: [AppColors.ctaStart, AppColors.ctaEnd],
                          ),
                        ),
                        alignment: Alignment.center,
                        child: _downloading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: AppColors.ink,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.download_rounded,
                                    size: 20,
                                    color: AppColors.ink,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    s.downloadVetCard,
                                    style: AppTheme.headingStyle(
                                      fontSize: 16,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard({
    required BuildContext context,
    required Pet pet,
    required List<Event> events,
    required List<Reminder> reminders,
    required String weightUnit,
    required AppStrings s,
    required bool isDark,
    required Color onSurface,
    required Color subtextColor,
    required Color dividerColor,
  }) {
    final theme = Theme.of(context);
    final now = DateTime.now();

    final latestWeight = events
        .where((e) => e.type == EventType.weight && e.value != null)
        .firstOrNull;

    final vaccineEvents = <Event>[];
    final seenVaccines = <String>{};
    for (final e in events) {
      if (e.type != EventType.vaccine) continue;
      final key = (e.subtype ?? e.title).trim().toLowerCase();
      if (seenVaccines.add(key)) {
        vaccineEvents.add(e);
      }
      if (vaccineEvents.length >= 6) break;
    }

    Reminder? nextReminderFor(Event v) {
      final vSub = v.subtype?.trim().toLowerCase();
      final vTitle = v.title.trim().toLowerCase();
      for (final r in reminders) {
        if (r.eventType != EventType.vaccine) continue;
        if (vSub != null &&
            vSub.isNotEmpty &&
            r.subtype?.trim().toLowerCase() == vSub) {
          return r;
        }
        if (r.title.trim().toLowerCase() == vTitle) {
          return r;
        }
      }
      return null;
    }

    final subtitleParts = <String>[
      s.speciesName(pet.species),
      if (pet.breed != null && pet.breed!.trim().isNotEmpty)
        breedDisplayName(pet.breed!, isThai: s.isThai),
      if (pet.birthDate != null) _ageText(pet.birthDate!, s),
    ];

    final weightText = latestWeight != null
        ? '${formatWeightValue(latestWeight.value!, weightUnit)} · ${_fullDate(latestWeight.occurredAt, s)}'
        : '—';

    final photoFallback = FittedBox(
      fit: BoxFit.cover,
      child: PetAvatarArt(
        species: pet.species,
        photoRef: pet.photoRef,
        size: 280,
        borderRadius: 0,
      ),
    );

    return RepaintBoundary(
      key: _cardKey,
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : const Color(0xFFE7DFD5),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF463C32).withValues(alpha: 0.10),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.vetRecordHeader,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.secondary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                Text(
                  _fullDate(now, s),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: subtextColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 1.28,
                child: pet.photoRef != null && pet.photoRef!.isNotEmpty
                    ? buildPetPhotoImage(
                        pet.photoRef!,
                        width: double.infinity,
                        height: double.infinity,
                        fallback: photoFallback,
                      )
                    : photoFallback,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Flexible(
                  child: Text(
                    pet.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.headingStyle(
                      fontSize: 28,
                      color: onSurface,
                    ),
                  ),
                ),
                if (pet.gender == 'male' || pet.gender == 'female') ...[
                  const SizedBox(width: 6),
                  Icon(
                    pet.gender == 'male'
                        ? Icons.male_rounded
                        : Icons.female_rounded,
                    size: 22,
                    color: pet.gender == 'male'
                        ? AppColors.sexMale
                        : AppColors.sexFemale,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              subtitleParts.join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: subtextColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            _VetRecordRow(
              label: s.vetRecordBorn,
              value: pet.birthDate != null
                  ? _fullDate(pet.birthDate!, s)
                  : s.notSet,
            ),
            Divider(height: 1, color: dividerColor),
            _VetRecordRow(
              label: s.vetRecordSize,
              value: s.sizeLabel(pet.sizeClass ?? 'medium'),
            ),
            Divider(height: 1, color: dividerColor),
            _VetRecordRow(label: s.vetRecordWeight, value: weightText),
            Divider(height: 1, color: dividerColor),
            _VetRecordRow(
              label: s.vetRecordMicrochip,
              value: pet.microchip != null && pet.microchip!.trim().isNotEmpty
                  ? pet.microchip!.trim()
                  : s.notSet,
            ),
            Divider(height: 1, color: dividerColor),
            const SizedBox(height: 14),
            Text(
              s.vetRecordVaccines,
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.secondary,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),
            if (vaccineEvents.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  s.vetRecordNoVaccines,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: subtextColor,
                  ),
                ),
              )
            else
              for (var i = 0; i < vaccineEvents.length; i++) ...[
                if (i > 0) Divider(height: 1, color: dividerColor),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          localizedEventTitle(vaccineEvents[i], s),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _fullDate(vaccineEvents[i].occurredAt, s),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                          if (nextReminderFor(vaccineEvents[i])
                              case final next?)
                            Text(
                              s.vetRecordNextDue(_fullDate(next.nextDue, s)),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: subtextColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            Divider(height: 1, color: dividerColor),
            const SizedBox(height: 12),
            Text(
              s.vetRecordFooter,
              style: theme.textTheme.bodySmall?.copyWith(color: subtextColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _VetRecordRow extends StatelessWidget {
  const _VetRecordRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

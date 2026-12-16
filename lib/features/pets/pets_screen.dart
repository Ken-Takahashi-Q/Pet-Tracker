import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/app_skeleton.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../domain/breeds.dart';
import 'edit_pet_sheet.dart';

/// Screen 8: Pets list — active pets with drag-to-reorder and profile links.
class PetsScreen extends ConsumerWidget {
  const PetsScreen({super.key, required this.onAddPet});

  final VoidCallback onAddPet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final petsAsync = ref.watch(petsStreamProvider);
    if (petsAsync.isLoading && !petsAsync.hasValue) {
      return const PetsLoadingSkeleton();
    }
    final pets = petsAsync.valueOrNull ?? const <Pet>[];

    if (pets.isEmpty) {
      return EmptyState(
        icon: Icons.pets_outlined,
        message: s.addFirstPetEmpty,
        actionLabel: s.addPet,
        onAction: onAddPet,
      );
    }

    final activePets = pets.where((p) => p.passedAwayAt == null).toList();
    final memorialPets = pets.where((p) => p.passedAwayAt != null).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              s.yourPets,
              style: AppTheme.headingStyle(fontSize: 28, color: onSurface),
            ),
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 112),
            buildDefaultDragHandles: false,
            footer: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final pet in memorialPets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _MemorialPetCard(pet: pet),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: PressableScale(
                    onTap: onAddPet,
                    child: GlassSurface(
                      borderRadius: 24,
                      borderColor: AppColors.peach,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_rounded, size: 20, color: onSurface),
                          const SizedBox(width: 6),
                          Text(
                            s.addPet,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            proxyDecorator: (child, index, animation) {
              return AnimatedBuilder(
                animation: animation,
                builder: (context, child) {
                  final scale = lerpDouble(1.0, 1.02, animation.value);
                  return Transform.scale(
                    scale: scale,
                    child: Material(color: Colors.transparent, child: child),
                  );
                },
                child: child,
              );
            },
            itemCount: activePets.length,
            onReorderItem: (oldIndex, newIndex) {
              if (oldIndex == newIndex) return;
              final ids = [for (final p in activePets) p.id];
              final moved = ids.removeAt(oldIndex);
              ids.insert(newIndex, moved);
              HapticFeedback.selectionClick();
              ref.read(petOrderProvider.notifier).setOrder(ids);
            },
            itemBuilder: (context, i) {
              final pet = activePets[i];
              return Padding(
                key: ValueKey(pet.id),
                padding: const EdgeInsets.only(bottom: 12),
                child: PressableScale(
                  onTap: () => context.push('/pets/${pet.id}'),
                  child: GlassSurface(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        if (activePets.length > 1)
                          ReorderableDragStartListener(
                            index: i,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Icon(
                                Icons.drag_handle_rounded,
                                color: subtextColor,
                                size: 22,
                              ),
                            ),
                          ),
                        PetAvatarArt(
                          species: pet.species,
                          photoRef: pet.photoRef,
                          size: 64,
                          borderRadius: 20,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      pet.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.headingStyle(
                                        fontSize: 20,
                                        color: onSurface,
                                      ),
                                    ),
                                  ),
                                  if (pet.gender == 'male' ||
                                      pet.gender == 'female') ...[
                                    const SizedBox(width: 5),
                                    Icon(
                                      pet.gender == 'male'
                                          ? Icons.male_rounded
                                          : Icons.female_rounded,
                                      size: 18,
                                      color: pet.gender == 'male'
                                          ? AppColors.sexMale
                                          : AppColors.sexFemale,
                                    ),
                                  ],
                                  if (pet.birthDate != null) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      _ageYearsMonths(pet.birthDate!, s),
                                      maxLines: 1,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: subtextColor,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _subtitle(s, pet),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: subtextColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(Icons.chevron_right, color: subtextColor),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _subtitle(AppStrings s, Pet pet) {
    final parts = <String>[s.speciesName(pet.species)];
    final size = pet.sizeClass;
    if (size != null && size.isNotEmpty) {
      parts.add(s.sizeLabel(size));
    }
    final breed = pet.breed;
    if (breed != null && breed.trim().isNotEmpty) {
      parts.add(breedDisplayName(breed, isThai: s.isThai));
    }
    return parts.join(' • ');
  }

  String _ageYearsMonths(DateTime birthDate, AppStrings s) {
    final now = DateTime.now();
    var years = now.year - birthDate.year;
    var months = now.month - birthDate.month;
    if (now.day < birthDate.day) {
      months -= 1;
    }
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
}

class _MemorialPetCard extends ConsumerWidget {
  const _MemorialPetCard({required this.pet});

  static const Color _memorialAccent = Color(0xFF6B6580);

  final Pet pet;

  String _formatDate(DateTime d, AppStrings s) =>
      '${d.day} ${s.shortMonthName(d.month)} ${d.year}';

  String _durationLabel(DateTime start, DateTime end, AppStrings s) {
    var years = end.year - start.year;
    var months = end.month - start.month;
    if (end.day < start.day) months -= 1;
    if (months < 0) {
      years -= 1;
      months += 12;
    }
    if (years <= 0 && months <= 0) {
      final days = end.difference(start).inDays.clamp(0, 30);
      return s.ageDaysOld(days);
    }
    return s.ageYearsMonthsOld(years < 0 ? 0 : years, months < 0 ? 0 : months);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final events =
        ref.watch(timelineStreamProvider(pet.id)).valueOrNull ??
        const <Event>[];
    final passed = pet.passedAwayAt!;
    final startDate = pet.birthDate ?? pet.adoptionDate;
    final spanText = startDate != null
        ? '${_formatDate(startDate, s)} – ${_formatDate(passed, s)}'
        : _formatDate(passed, s);
    final summaryParts = <String>[
      if (startDate != null) _durationLabel(startDate, passed, s),
      s.memoriesCountLabel(events.length),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _memorialAccent.withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _memorialAccent.withValues(alpha: isDark ? 0.30 : 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Opacity(
                opacity: 0.85,
                child: PetAvatarArt(
                  species: pet.species,
                  photoRef: pet.photoRef,
                  size: 64,
                  borderRadius: 32,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.favorite_border_rounded,
                          size: 13,
                          color: _memorialAccent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          s.inLovingMemoryBadge,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _memorialAccent,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pet.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.headingStyle(
                        fontSize: 22,
                        color: onSurface,
                      ),
                    ),
                    Text(
                      spanText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subtextColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            summaryParts.join(' • '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: onSurface.withValues(alpha: 0.82),
              fontWeight: FontWeight.w700,
            ),
          ),
          if (pet.memorialNote != null &&
              pet.memorialNote!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '"${pet.memorialNote!.trim()}"',
              style: theme.textTheme.bodySmall?.copyWith(
                color: subtextColor,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              PressableScale(
                onTap: () => context.push('/pets/${pet.id}'),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _memorialAccent,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    s.viewMemoriesAction,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              PopupMenuButton<String>(
                onSelected: (action) async {
                  if (action == 'edit') {
                    await showEditPetSheet(context, pet: pet);
                  } else if (action == 'restore') {
                    await ref
                        .read(appDatabaseProvider)
                        .restorePetFromMemorial(pet.id);
                    HapticFeedback.mediumImpact();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(s.edit)),
                  PopupMenuItem(
                    value: 'restore',
                    child: Text(s.restoreFromMemorial),
                  ),
                ],
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _memorialAccent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: onSurface,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

double lerpDouble(double a, double b, double t) => a + (b - a) * t;

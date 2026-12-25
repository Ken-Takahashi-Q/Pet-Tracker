import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/pet_avatar_art.dart';
import '../../core/widgets/pet_photo_image.dart';
import '../../core/widgets/photo_viewer.dart';
import '../../data/local/app_database.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../../domain/currency.dart';
import '../../domain/event_display.dart';
import '../../domain/presets.dart';
import '../../domain/weight_insights.dart';
import 'add_event_form_sheet.dart';

enum EventDetailAction { edit, delete, close }

/// Opens the Liquid Glass detail sheet for [event] (resolving grouped pets when
/// `event.groupId != null`) and handles Delete / Edit / Close actions.
Future<void> showEventDetailFlow({
  required BuildContext context,
  required WidgetRef ref,
  required Event event,
  required Map<String, Pet> petById,
  required String weightUnit,
  Pet? fallbackPet,
}) async {
  var groupPets = <Pet>[?fallbackPet];
  if (event.groupId != null) {
    final siblings = await ref
        .read(appDatabaseProvider)
        .eventsInGroup(event.groupId!);
    final resolved = <Pet>[];
    final seen = <String>{};
    for (final e in siblings) {
      if (seen.add(e.petId)) {
        final p = petById[e.petId];
        if (p != null) resolved.add(p);
      }
    }
    if (resolved.isNotEmpty) {
      groupPets = resolved;
    }
  }
  if (!context.mounted) return;

  final action = await showModalBottomSheet<EventDetailAction>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (context) => _EventDetailSheet(
      event: event,
      pets: groupPets,
      weightUnit: weightUnit,
    ),
  );

  if (!context.mounted || action == null || action == EventDetailAction.close) {
    return;
  }

  if (action == EventDetailAction.edit) {
    await showAddEventFormSheet(
      context,
      type: event.type,
      existingEvent: event,
    );
    return;
  }

  final s = ref.read(stringsProvider);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(s.deleteEventConfirmTitle),
      content: Text(s.deleteEventConfirmBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(s.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(
            s.delete,
            style: const TextStyle(color: AppColors.overdue),
          ),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  await ref.read(appDatabaseProvider).softDeleteEventGroup(event);
  HapticFeedback.mediumImpact();
}

class _EventDetailSheet extends ConsumerWidget {
  const _EventDetailSheet({
    required this.event,
    required this.pets,
    required this.weightUnit,
  });

  final Event event;
  final List<Pet> pets;
  final String weightUnit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final subcategoryId = event.subcategoryId?.trim();
    final primaryPet = pets.firstOrNull;
    final petNames = pets.map((p) => p.name).join(', ');

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: 16,
          sigmaY: 16,
          tileMode: ui.TileMode.clamp,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF221F1C).withValues(alpha: 0.72)
                : Colors.white.withValues(alpha: 0.68),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.78),
                width: 1.0,
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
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
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (pets.length <= 1)
                      PetAvatarArt(
                        species: primaryPet?.species ?? 'dog',
                        photoRef: primaryPet?.photoRef,
                        size: 52,
                        borderRadius: 18,
                      )
                    else
                      SizedBox(
                        width: 52 + (pets.take(4).length - 1) * 18.0,
                        height: 52,
                        child: Stack(
                          children: [
                            for (var i = 0; i < pets.take(4).length; i++)
                              Positioned(
                                left: i * 18.0,
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(19),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF221F1C)
                                          : Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: PetAvatarArt(
                                    species: pets[i].species,
                                    photoRef: pets[i].photoRef,
                                    size: 48,
                                    borderRadius: 16,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            localizedEventTitle(
                              event,
                              s,
                              weightUnit: weightUnit,
                            ),
                            style: AppTheme.headingStyle(
                              fontSize: 22,
                              color: onSurface,
                            ),
                          ),
                          Text(
                            '${s.eventTypeLabel(event.type)}${petNames.isNotEmpty ? ' • $petNames' : ''}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: subtextColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (decodeEventMediaRefs(event.mediaRef) case final mediaRefs
                    when mediaRefs.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  if (mediaRefs.length == 1)
                    GestureDetector(
                      onTap: () => showPhotoGalleryViewer(
                        context,
                        mediaRefs,
                        initialIndex: 0,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: buildPetPhotoImage(
                          mediaRefs.first,
                          width: double.infinity,
                          height: 240,
                          eventId: event.id,
                          fallback: Container(
                            height: 120,
                            color: onSurface.withValues(alpha: 0.08),
                            child: Center(
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: subtextColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 190,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: mediaRefs.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, index) => GestureDetector(
                          onTap: () => showPhotoGalleryViewer(
                            context,
                            mediaRefs,
                            initialIndex: index,
                          ),
                          child: Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: buildPetPhotoImage(
                                  mediaRefs[index],
                                  width: 220,
                                  height: 190,
                                  eventId: event.id,
                                  fallback: Container(
                                    width: 220,
                                    height: 190,
                                    color: onSurface.withValues(alpha: 0.08),
                                    child: Center(
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        color: subtextColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${index + 1}/${mediaRefs.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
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
                ],
                const SizedBox(height: 16),
                GlassSurface(
                  borderRadius: 20,
                  enableBlur: false,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _DetailLine(
                        s.eventDetailDate,
                        '${s.shortDate(event.occurredAt)} ${event.occurredAt.year}',
                      ),
                      if (event.value != null && event.type == EventType.weight)
                        _DetailLine(
                          s.eventDetailWeight,
                          formatWeightValue(event.value!, weightUnit),
                        ),
                      if (event.value != null &&
                          event.type == EventType.medication)
                        _DetailLine(
                          s.eventDetailPills,
                          s.pillCountLabel(event.value!.round()),
                        ),
                      if (event.amountMinor != null)
                        _DetailLine(
                          s.eventDetailAmount,
                          formatThb(event.amountMinor!, showCode: true),
                        ),
                      if (subcategoryId != null && subcategoryId.isNotEmpty)
                        _DetailLine(
                          s.eventDetailSubcategory,
                          subcategoryNameForId(subcategoryId, isThai: s.isThai),
                        ),
                      if (localizedEventNote(event.note, s) case final note?
                          when note.isNotEmpty)
                        _DetailLine(s.eventDetailNote, note),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () => Navigator.of(
                          context,
                        ).pop(EventDetailAction.delete),
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 16,
                          color: AppColors.overdue,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            s.delete,
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(color: AppColors.overdue),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(EventDetailAction.edit),
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: onSurface,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            s.edit,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(color: onSurface),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(EventDetailAction.close),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(s.close, maxLines: 1, softWrap: false),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

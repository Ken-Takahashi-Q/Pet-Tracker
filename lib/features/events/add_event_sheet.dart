import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/local/tables.dart';
import '../pets/vet_record_card_sheet.dart';

/// Result returned by [showAddEventSheet]: either a chosen [EventType] or
/// [openMore] when the user taps the 'More' tile.
class AddEventSelection {
  const AddEventSelection._({this.type, this.openMore = false});

  const AddEventSelection.type(EventType type) : this._(type: type);
  const AddEventSelection.more() : this._(openMore: true);

  final EventType? type;
  final bool openMore;
}

/// Matches `AddEvent.dc.html`: Liquid Glass bottom sheet with 3x2 slightly
/// tilted pastel tiles ("What happened?").
Future<AddEventSelection?> showAddEventSheet(BuildContext context) {
  return showModalBottomSheet<AddEventSelection>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (context) => const _AddEventSheet(),
  );
}

class _TileSpec {
  const _TileSpec({
    required this.icon,
    required this.color,
    required this.tiltRadians,
    this.type,
    this.isMore = false,
  });

  final IconData icon;
  final Color color;
  final double tiltRadians;
  final EventType? type;
  final bool isMore;
}

class _AddEventSheet extends ConsumerWidget {
  const _AddEventSheet();

  static const List<_TileSpec> _tiles = [
    _TileSpec(
      icon: Icons.local_hospital_rounded,
      color: AppColors.tileVetVisit,
      tiltRadians: -0.05,
      type: EventType.vetVisit,
    ),
    _TileSpec(
      icon: Icons.vaccines_rounded,
      color: AppColors.tileVaccine,
      tiltRadians: 0.05,
      type: EventType.vaccine,
    ),
    _TileSpec(
      icon: Icons.medication_rounded,
      color: AppColors.tileMedication,
      tiltRadians: -0.07,
      type: EventType.medication,
    ),
    _TileSpec(
      icon: Icons.payments_rounded,
      color: AppColors.tileExpense,
      tiltRadians: 0.05,
      type: EventType.expense,
    ),
    _TileSpec(
      icon: Icons.auto_awesome_rounded,
      color: AppColors.tileMilestone,
      tiltRadians: -0.05,
      type: EventType.milestone,
    ),
    _TileSpec(
      icon: Icons.more_horiz_rounded,
      color: AppColors.tileMore,
      tiltRadians: 0.05,
      isMore: true,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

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
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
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
                Text(
                  s.whatHappened,
                  style: AppTheme.headingStyle(fontSize: 26, color: onSurface),
                ),
                const SizedBox(height: 16),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 3,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.0,
                  children: [
                    for (final tile in _tiles)
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          final result = tile.isMore
                              ? const AddEventSelection.more()
                              : AddEventSelection.type(tile.type!);
                          Navigator.of(context).pop(result);
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Transform.rotate(
                              angle: tile.tiltRadians,
                              child: Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  color: tile.color,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  tile.icon,
                                  size: 28,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              tile.isMore
                                  ? s.more
                                  : s.eventTypeLabel(tile.type!),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    final hostContext = Navigator.of(context).context;
                    Navigator.of(context).pop();
                    showVetRecordCardSheet(hostContext);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondary.withValues(
                        alpha: isDark ? 0.22 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.secondary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppColors.secondary.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.badge_outlined,
                            size: 18,
                            color: AppColors.secondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            s.createVetCard,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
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

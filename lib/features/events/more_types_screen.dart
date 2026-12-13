import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/glass_surface.dart';
import '../../data/local/tables.dart';
import '../../domain/presets.dart';
import '../pets/vet_record_card_sheet.dart';

/// Selection returned from [MoreTypesScreen] so [AppShell] can open the
/// matching [AddEventFormSheet] pre-populated with preset label and subtype.
class MoreEventPick {
  const MoreEventPick({
    required this.type,
    required this.label,
    this.subtype,
  });

  final EventType type;
  final String label;
  final String? subtype;
}

/// Matches `More.dc.html`: searchable preset & type directory ("Add something").
class MoreTypesScreen extends ConsumerStatefulWidget {
  const MoreTypesScreen({super.key});

  @override
  ConsumerState<MoreTypesScreen> createState() => _MoreTypesScreenState();
}

class _MoreTypesScreenState extends ConsumerState<MoreTypesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  static const List<Preset> _popularPresets = [
    Preset(EventType.grooming, 'bath', 'Bath & blow dry', 'อาบน้ำเป่าขน'),
    Preset(EventType.grooming, 'nail_trim', 'Nail trim', 'ตัดเล็บ'),
    Preset(EventType.symptom, 'stomach', 'Vomiting / diarrhea', 'อาเจียน / ท้องเสีย'),
    Preset(EventType.document, 'vaccine_book', 'Vaccine booklet', 'สมุดวัคซีน'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _selectPreset(Preset preset, {required bool isThai}) {
    if (context.canPop()) {
      context.pop(
        MoreEventPick(
          type: preset.type,
          label: preset.displayLabel(isThai: isThai),
          subtype: preset.subtype,
        ),
      );
    }
  }

  void _selectType(EventType type, AppStrings s) {
    if (context.canPop()) {
      context.pop(MoreEventPick(type: type, label: s.eventTypeLabel(type)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final isSearching = _query.trim().isNotEmpty;
    final matchingPresets = searchPresets(_query);

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () {
                      if (context.canPop()) context.pop();
                    },
                    child: GlassSurface(
                      borderRadius: 22,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Icon(
                            Icons.chevron_left,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    s.addSomething,
                    style: AppTheme.headingStyle(
                      fontSize: 22,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: 16),
              GlassSurface(
                borderRadius: 24,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: s.searchMoreHint,
                    prefixIcon: const Icon(Icons.search),
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (isSearching) ...[
                Text(
                  s.results,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 10),
                if (matchingPresets.isEmpty)
                  GlassSurface(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      s.noMatchingTypesFor(_query),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.subtext,
                      ),
                    ),
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in matchingPresets)
                        _CoralChip(
                          label: preset.displayLabel(isThai: s.isThai),
                          onTap: () => _selectPreset(preset, isThai: s.isThai),
                        ),
                    ],
                  ),
              ] else ...[
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => showVetRecordCardSheet(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondary.withValues(
                        alpha: theme.brightness == Brightness.dark ? 0.22 : 0.12,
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
                              color: theme.colorScheme.onSurface,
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
                const SizedBox(height: 16),
                Text(
                  s.popular,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in _popularPresets)
                      _CoralChip(
                        label: preset.displayLabel(isThai: s.isThai),
                        onTap: () => _selectPreset(preset, isThai: s.isThai),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _CategoryGroup(
                  title: s.categoryLabel(EventCategory.health).toUpperCase(),
                  types: const [
                    EventType.grooming,
                    EventType.symptom,
                    EventType.weight,
                  ],
                  labelFor: s.eventTypeLabel,
                  onSelect: (type) => _selectType(type, s),
                ),
                const SizedBox(height: 8),
                _CategoryGroup(
                  title: s.categoryLabel(EventCategory.dailyCare).toUpperCase(),
                  types: const [EventType.walk, EventType.potty],
                  labelFor: s.eventTypeLabel,
                  onSelect: (type) => _selectType(type, s),
                ),
                const SizedBox(height: 8),
                _CategoryGroup(
                  title: s.categoryLabel(EventCategory.records).toUpperCase(),
                  types: const [EventType.document, EventType.renewal],
                  labelFor: s.eventTypeLabel,
                  onSelect: (type) => _selectType(type, s),
                ),
                const SizedBox(height: 8),
                _CategoryGroup(
                  title: s.categoryLabel(EventCategory.memories).toUpperCase(),
                  types: const [EventType.trip, EventType.photo, EventType.note],
                  labelFor: s.eventTypeLabel,
                  onSelect: (type) => _selectType(type, s),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CoralChip extends StatelessWidget {
  const _CoralChip({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.peach,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ),
    );
  }
}

class _CategoryGroup extends StatelessWidget {
  const _CategoryGroup({
    required this.title,
    required this.types,
    required this.labelFor,
    required this.onSelect,
  });

  final String title;
  final List<EventType> types;
  final String Function(EventType) labelFor;
  final ValueChanged<EventType> onSelect;

  static IconData _iconFor(EventType type) => switch (type) {
        EventType.symptom => Icons.healing_rounded,
        EventType.grooming => Icons.content_cut_rounded,
        EventType.weight => Icons.monitor_weight_outlined,
        EventType.walk => Icons.directions_walk_rounded,
        EventType.potty => Icons.grass_rounded,
        EventType.document => Icons.description_rounded,
        EventType.renewal => Icons.autorenew_rounded,
        EventType.photo => Icons.photo_camera_outlined,
        EventType.note => Icons.sticky_note_2_rounded,
        EventType.trip => Icons.luggage_rounded,
        _ => Icons.pets_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final chipBg = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.white.withValues(alpha: 0.62);

    return GlassSurface(
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelSmall?.copyWith(
              color: subtextColor,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final type in types)
                Material(
                  color: chipBg,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: () => onSelect(type),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_iconFor(type), size: 15, color: onSurface),
                          const SizedBox(width: 5),
                          Text(
                            labelFor(type),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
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

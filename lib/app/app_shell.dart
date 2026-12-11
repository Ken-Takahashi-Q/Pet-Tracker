import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/app_strings.dart';
import '../core/widgets/ambient_background.dart';
import '../core/widgets/glass_surface.dart';
import '../core/widgets/liquid_glass_nav_bar.dart';
import '../core/widgets/pet_filter_bar.dart';
import '../data/local/app_database.dart';
import '../data/local/database_providers.dart';
import '../features/costs/costs_screen.dart';
import '../features/events/add_event_form_sheet.dart';
import '../features/events/add_event_sheet.dart';
import '../features/events/more_types_screen.dart';
import '../features/pets/pets_screen.dart';
import '../features/timeline/timeline_screen.dart';
import '../features/today/today_screen.dart';
import 'routes.dart';

/// Root 4-tab shell styled after the `.dc.html` artboards:
/// warm ambient backdrop, glass top bar (`Home ▾` + account badge),
/// per-tab `PetFilterBar`, and floating glass pill bottom nav with centered `+`.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _tabIndex = 0;
  bool _addSheetOpen = false;

  // Per-tab selected pet filter ('null' = All pets).
  final Map<int, String?> _selectedPetByTab = <int, String?>{};

  Future<void> _openAddEvent() async {
    setState(() => _addSheetOpen = true);
    AddEventSelection? selection;
    try {
      selection = await showAddEventSheet(context);
    } finally {
      if (mounted) setState(() => _addSheetOpen = false);
    }
    if (!mounted || selection == null) return;

    if (selection.openMore) {
      final pick = await context.push<MoreEventPick>(AppRoutes.moreEventTypes);
      if (!mounted || pick == null) return;
      await showAddEventFormSheet(
        context,
        type: pick.type,
        initialPetId: _selectedPetByTab[_tabIndex],
        presetTitle: pick.label,
        presetSubtype: pick.subtype,
      );
    } else if (selection.type != null) {
      await showAddEventFormSheet(
        context,
        type: selection.type!,
        initialPetId: _selectedPetByTab[_tabIndex],
      );
    }
  }

  void _openSettings() {
    context.push(AppRoutes.settings);
  }

  void _showHouseholdSwitcher() {
    final s = ref.read(stringsProvider);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.households,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.home_outlined),
                  title: Text(s.myHousehold),
                  subtitle: Text(s.localJournalSubtitle),
                  trailing: const Icon(Icons.check),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _promptAddPet() {
    context.push(AppRoutes.addPet);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final selectedPetId = _selectedPetByTab[_tabIndex];

    return Scaffold(
      extendBody: true,
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: _showHouseholdSwitcher,
                      child: GlassSurface(
                        borderRadius: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: SizedBox(
                          height: 40,
                          child: Center(
                            child: Text(
                              s.homeChip,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: _openSettings,
                      child: GlassSurface(
                        borderRadius: 20,
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Center(
                            child: Text(
                              'K',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_tabIndex == 1 || _tabIndex == 2) ...[
                const SizedBox(height: 6),
                PetFilterBar(
                  pets: pets,
                  allPetsLabel: s.allPets,
                  selectedPetId: selectedPetId,
                  onSelected: (petId) {
                    setState(() {
                      _selectedPetByTab[_tabIndex] = petId;
                    });
                  },
                ),
              ],
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    TodayScreen(
                      selectedPetId: _selectedPetByTab[0],
                      onAddTask: _openAddEvent,
                    ),
                    TimelineScreen(
                      selectedPetId: _selectedPetByTab[1],
                      onAddEvent: _openAddEvent,
                    ),
                    CostsScreen(
                      selectedPetId: _selectedPetByTab[2],
                      onAddExpense: _openAddEvent,
                    ),
                    PetsScreen(onAddPet: _promptAddPet),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: LiquidGlassNavBar(
            selectedIndex: _tabIndex,
            isAddOpen: _addSheetOpen,
            labels: [s.navToday, s.navTimeline, s.navCosts, s.navPets],
            onTabSelected: (index) => setState(() => _tabIndex = index),
            onAddPressed: _openAddEvent,
          ),
        ),
      ),
    );
  }
}

import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_provider.dart';
import '../core/l10n/app_strings.dart';
import '../core/notifications/notification_service.dart';
import '../core/theme/app_theme.dart';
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

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  int _tabIndex = 0;
  bool _addSheetOpen = false;
  bool _animatingToTab = false;
  late final PageController _pageController;

  // Per-tab selected pet filter ('null' = All pets).
  final Map<int, String?> _selectedPetByTab = <int, String?>{};

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _tabIndex);
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_initAndSyncNotifications);
  }

  @override
  void dispose() {
    _pageController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncNotifications();
    }
  }

  Future<void> _initAndSyncNotifications() async {
    await ref.read(notificationServiceProvider).initialize();
    await _syncNotifications();
  }

  Future<void> _syncNotifications() async {
    if (!mounted) return;
    final reminders = ref.read(upcomingRemindersStreamProvider).valueOrNull;
    final pets = ref.read(petsStreamProvider).valueOrNull;
    if (reminders == null || pets == null) return;
    await ref.read(notificationServiceProvider).rescheduleUpcoming(
          reminders: reminders,
          pets: pets,
        );
  }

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
    final auth = ref.watch(authProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blurBaseColor = isDark ? AppColors.darkBackground : AppColors.bgBottom;
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final selectedPetId = _selectedPetByTab[_tabIndex];

    ref.listen<AsyncValue<List<Reminder>>>(
      upcomingRemindersStreamProvider,
      (_, next) {
        final reminders = next.valueOrNull;
        if (reminders != null) {
          ref.read(notificationServiceProvider).rescheduleUpcoming(
                reminders: reminders,
                pets: pets,
              );
        }
      },
    );
    ref.listen<AsyncValue<List<Pet>>>(
      petsStreamProvider,
      (_, next) {
        final updatedPets = next.valueOrNull;
        final reminders = ref.read(upcomingRemindersStreamProvider).valueOrNull;
        if (updatedPets != null && reminders != null) {
          ref.read(notificationServiceProvider).rescheduleUpcoming(
                reminders: reminders,
                pets: updatedPets,
              );
        }
      },
    );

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
                            child: _ShellAccountAvatar(user: auth.user),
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
                child: RepaintBoundary(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (index) {
                      if (!_animatingToTab && _tabIndex != index) {
                        setState(() => _tabIndex = index);
                      }
                    },
                    children: [
                      _KeepAliveTab(
                        child: TodayScreen(
                          selectedPetId: _selectedPetByTab[0],
                          onAddTask: _openAddEvent,
                        ),
                      ),
                      _KeepAliveTab(
                        child: TimelineScreen(
                          selectedPetId: _selectedPetByTab[1],
                          onAddEvent: _openAddEvent,
                        ),
                      ),
                      _KeepAliveTab(
                        child: CostsScreen(
                          selectedPetId: _selectedPetByTab[2],
                          onAddExpense: _openAddEvent,
                        ),
                      ),
                      _KeepAliveTab(
                        child: PetsScreen(onAddPet: _promptAddPet),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 14,
            sigmaY: 14,
            tileMode: TileMode.clamp,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  blurBaseColor.withValues(alpha: 0.08),
                  blurBaseColor.withValues(alpha: isDark ? 0.78 : 0.72),
                  blurBaseColor.withValues(alpha: isDark ? 0.94 : 0.90),
                ],
                stops: const [0.0, 0.35, 1.0],
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: LiquidGlassNavBar(
                  selectedIndex: _tabIndex,
                  isAddOpen: _addSheetOpen,
                  useBackdropFilter: false,
                  labels: [s.navToday, s.navTimeline, s.navCosts, s.navPets],
                  onTabSelected: (index) async {
                    if (_tabIndex == index) return;
                    setState(() {
                      _tabIndex = index;
                      _animatingToTab = true;
                    });
                    try {
                      await _pageController.animateToPage(
                        index,
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      );
                    } finally {
                      if (mounted) _animatingToTab = false;
                    }
                  },
                  onAddPressed: _openAddEvent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeepAliveTab extends StatefulWidget {
  const _KeepAliveTab({required this.child});

  final Widget child;

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _ShellAccountAvatar extends StatelessWidget {
  const _ShellAccountAvatar({required this.user});

  final AuthUser? user;

  @override
  Widget build(BuildContext context) {
    final current = user;
    if (current == null) {
      return Icon(
        Icons.person_outline_rounded,
        size: 20,
        color: Theme.of(context).colorScheme.onSurface,
      );
    }

    final initialWidget = Text(
      current.initial,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
    );

    final url = current.photoUrl?.trim();
    if (url == null || url.isEmpty) return initialWidget;

    return ClipOval(
      child: Image.network(
        url,
        width: 34,
        height: 34,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => initialWidget,
      ),
    );
  }
}

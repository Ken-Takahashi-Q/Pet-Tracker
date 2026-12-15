import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_provider.dart';
import '../core/billing/revenuecat_service.dart';
import '../core/widgets/home_widget_sync_service.dart';
import '../core/widgets/subscription_modal.dart';
import '../core/l10n/app_strings.dart';
import '../core/notifications/notification_service.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_provider.dart';
import '../core/widgets/ambient_background.dart';
import '../core/widgets/app_skeleton.dart';
import '../core/widgets/glass_surface.dart';
import '../core/widgets/liquid_glass_nav_bar.dart';
import '../core/widgets/pet_filter_bar.dart';
import '../data/local/app_database.dart';
import '../data/local/tables.dart';
import '../data/local/database_providers.dart';
import '../data/remote/household_invite_service.dart';
import '../domain/household_sharing.dart';
import '../features/costs/costs_screen.dart';
import '../features/events/add_event_form_sheet.dart';
import '../features/household/create_home_dialog.dart';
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
  // Tab index lives in a notifier so swiping only rebuilds the nav bar,
  // not the whole shell (and all four pages) mid-gesture.
  final ValueNotifier<int> _tab = ValueNotifier<int>(0);
  int get _tabIndex => _tab.value;
  bool _addSheetOpen = false;
  bool _animatingToTab = false;
  late final PageController _pageController;

  // Per-tab selected pet filter ('null' = All pets).
  final Map<int, String?> _selectedPetByTab = <int, String?>{};
  StreamSubscription<Uri?>? _widgetClickSub;
  bool? _lastOsNotificationsEnabled;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _tabIndex);
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_initAndSyncNotifications);
    Future.microtask(_initHomeWidget);
  }

  @override
  void dispose() {
    _widgetClickSub?.cancel();
    _pageController.dispose();
    _tab.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onAppResumed();
    }
  }

  Future<void> _onAppResumed() async {
    final widgetMutated = await consumeHomeWidgetDirtyFlag();
    if (!mounted) return;
    if (widgetMutated) {
      ref
          .read(appDatabaseProvider)
          .refreshFromExternalChanges(triggerRemoteSync: true);
      // Let Drift streams re-emit fresh rows from SQLite before syncing widget.
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
    }
    _syncNotifications(checkOs: true);
    _syncHomeWidget();
    ref.read(householdShareControllerProvider.notifier).refresh();
  }

  Future<void> _initHomeWidget() async {
    if (kIsWeb) return;
    try {
      final widgetMutated = await consumeHomeWidgetDirtyFlag();
      if (widgetMutated && mounted) {
        ref
            .read(appDatabaseProvider)
            .refreshFromExternalChanges(triggerRemoteSync: true);
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
      final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      _handleWidgetUri(initialUri);
      _widgetClickSub = HomeWidget.widgetClicked.listen(_handleWidgetUri);
    } catch (_) {}
    await _syncHomeWidget();
  }

  void _handleWidgetUri(Uri? uri) {
    if (!mounted || uri == null) return;
    if (uri.scheme == 'pettracker' && uri.host == 'upgrade') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showSubscriptionModal(context);
      });
    }
  }

  Future<void> _syncHomeWidget() async {
    if (!mounted || kIsWeb) return;
    final householdId = ref.read(activeHouseholdStreamProvider).valueOrNull?.id;
    final pets = ref.read(petsStreamProvider).valueOrNull;
    final todayEvents = ref.read(todayEventsStreamProvider).valueOrNull;
    final reminders = ref.read(upcomingRemindersStreamProvider).valueOrNull;
    if (pets == null || todayEvents == null || reminders == null) return;
    final activePet = pets.where((p) => p.passedAwayAt == null).firstOrNull;
    final latestWeight = activePet == null
        ? null
        : ref.read(latestWeightProvider(activePet.id)).valueOrNull;
    await syncHomeWidgetData(
      householdId: householdId,
      pets: pets,
      todayEvents: todayEvents,
      upcomingReminders: reminders,
      latestWeight: latestWeight,
      weightUnit: ref.read(weightUnitProvider),
      isPro: ref.read(isProProvider),
    );
  }

  Future<void> _initAndSyncNotifications() async {
    final service = ref.read(notificationServiceProvider);
    await service.initialize();
    if (mounted && ref.read(notificationsEnabledProvider)) {
      await service.ensureBasicPermissions();
    }
    await _syncNotifications(checkOs: true);
  }

  Future<void> _syncNotifications({bool checkOs = false}) async {
    if (!mounted) return;
    final service = ref.read(notificationServiceProvider);
    var enabled = ref.read(notificationsEnabledProvider);
    if (checkOs) {
      final osEnabled = await service.areOsNotificationsEnabled();
      if (!mounted) return;
      final previousOs = _lastOsNotificationsEnabled;
      _lastOsNotificationsEnabled = osEnabled;
      if (!osEnabled && enabled) {
        await ref.read(notificationsEnabledProvider.notifier).syncFromOs(false);
        enabled = false;
      } else if (osEnabled && previousOs == false && !enabled) {
        await ref.read(notificationsEnabledProvider.notifier).syncFromOs(true);
        enabled = true;
      }
    }
    if (!enabled) {
      await service.cancelAll();
      return;
    }
    final reminders = ref.read(upcomingRemindersStreamProvider).valueOrNull;
    final pets = ref.read(petsStreamProvider).valueOrNull;
    if (reminders == null || pets == null) return;
    await service.rescheduleUpcoming(reminders: reminders, pets: pets);
  }

  Future<void> _openAddEvent() async {
    setState(() => _addSheetOpen = true);
    try {
      // One sheet: pick the type, subtype, pets and date inside the form.
      final result = await showAddEventFormSheet(
        context,
        type: EventType.expense,
        initialPetId: _selectedPetByTab[_tabIndex],
      );
      if (result == '_return_home' && mounted && _tabIndex != 0) {
        _tab.value = 0;
        if (_pageController.hasClients) {
          _pageController.jumpToPage(0);
        }
      }
    } finally {
      if (mounted) setState(() => _addSheetOpen = false);
    }
  }

  void _openSettings() {
    context.push(AppRoutes.settings);
  }

  void _showHouseholdSwitcher() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => Consumer(
        builder: (sheetContext, sheetRef, _) {
          final s = sheetRef.watch(stringsProvider);
          final shareState = sheetRef.watch(householdShareControllerProvider);
          final activeHousehold = sheetRef
              .watch(activeHouseholdStreamProvider)
              .valueOrNull;
          final authUser = sheetRef.watch(authProvider).user;
          final isSubscribed = sheetRef.watch(isProProvider);
          final activeId =
              activeHousehold?.id ?? shareState.activeRecord?.householdId;
          final homes = shareState.userHomes;
          final ownedCount = authUser == null
              ? 0
              : homes.where((h) => h.ownerUserId == authUser.id).length;
          final canCreateHome =
              authUser != null &&
              ownedCount < maxOwnedHomesPerUser &&
              (isSubscribed || homes.length < maxHomesPerUser);

          String labelFor(String rawName) {
            final trimmed = rawName.trim();
            if (trimmed.isEmpty || trimmed == 'My household') {
              return s.myHousehold;
            }
            return trimmed;
          }

          String memberNameFor(HouseholdMember m) {
            if (authUser != null &&
                m.userId == authUser.id &&
                authUser.displayName.trim().isNotEmpty) {
              return authUser.displayName.trim();
            }
            final t = m.displayName.trim();
            if (t.isEmpty || t == 'Owner') {
              return m.isOwner ? s.ownerRole : s.memberRole;
            }
            if (t == 'Member') return s.memberRole;
            return t;
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.households,
                        style: Theme.of(sheetContext).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        s.homesLimitNote,
                        style: Theme.of(sheetContext).textTheme.labelMedium
                            ?.copyWith(
                              color: Theme.of(sheetContext)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (homes.isEmpty)
                    ListTile(
                      leading: const Icon(Icons.home_outlined),
                      title: Text(labelFor(activeHousehold?.name ?? '')),
                      trailing: const Icon(Icons.check_rounded),
                      onTap: () => Navigator.of(sheetContext).pop(),
                    )
                  else
                    for (final home in homes)
                      ListTile(
                        leading: Icon(
                          home.householdId == activeId
                              ? Icons.home_rounded
                              : Icons.home_outlined,
                          color: home.householdId == activeId
                              ? AppColors.peach
                              : null,
                        ),
                        title: Text(labelFor(home.householdName)),
                        subtitle: Text(
                          '${(authUser != null && home.ownerUserId == authUser.id) ? s.ownerRole : s.memberRole} • ${home.members.length}/$maxHouseholdMembers · ${home.members.map(memberNameFor).join(', ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: home.householdId == activeId
                            ? const Icon(
                                Icons.check_rounded,
                                color: AppColors.secondary,
                              )
                            : null,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          if (mounted) {
                            setState(() => _selectedPetByTab.clear());
                          }
                          ref
                              .read(householdShareControllerProvider.notifier)
                              .selectHome(home.householdId);
                        },
                      ),
                  if (canCreateHome)
                    ListTile(
                      leading: const Icon(Icons.add_home_outlined),
                      title: Text(s.createHome),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        showCreateHomeDialog(context, ref);
                      },
                    ),
                  const Divider(height: 16),
                  ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: Text(s.manageHomeAndMembers),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push(AppRoutes.household);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _promptAddPet() {
    context.push(AppRoutes.addPet);
  }

  void _showHomeNotificationsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      isScrollControlled: true,
      builder: (sheetContext) => Consumer(
        builder: (sheetContext, sheetRef, _) {
          final theme = Theme.of(sheetContext);
          final s = sheetRef.watch(stringsProvider);
          final shareState = sheetRef.watch(householdShareControllerProvider);
          final isDark = theme.brightness == Brightness.dark;
          final onSurface = theme.colorScheme.onSurface;
          final subtextColor = theme.colorScheme.onSurfaceVariant;
          final notifications = shareState.notifications;
          final unreadCount = shareState.unreadNotificationCount;
          final pendingById = {
            for (final req
                in shareState.activeRecord?.pendingRequests ??
                    const <HouseholdJoinRequest>[])
              req.id: req,
          };

          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: 18,
                sigmaY: 18,
                tileMode: TileMode.clamp,
              ),
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(sheetContext).size.height * 0.72,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF221F1C).withValues(alpha: 0.80)
                      : Colors.white.withValues(alpha: 0.78),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(32),
                  ),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(
                        alpha: isDark ? 0.18 : 0.78,
                      ),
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
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.homeNotificationsTitle,
                              style: AppTheme.headingStyle(
                                fontSize: 22,
                                color: onSurface,
                              ),
                            ),
                          ),
                          if (unreadCount > 0)
                            TextButton(
                              onPressed: () => sheetRef
                                  .read(
                                    householdShareControllerProvider.notifier,
                                  )
                                  .markAllNotificationsRead(),
                              child: Text(s.markAllRead),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (notifications.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.noHomeNotifications,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: subtextColor,
                                ),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(sheetContext).pop();
                                  context.push(AppRoutes.household);
                                },
                                icon: const Icon(Icons.home_outlined, size: 16),
                                label: Text(s.manageHomeAndMembers),
                              ),
                            ],
                          ),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: notifications.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final n = notifications[index];
                              final trimmedHome = n.householdName.trim();
                              final homeLabel =
                                  (trimmedHome.isEmpty ||
                                      trimmedHome == 'My household')
                                  ? s.myHousehold
                                  : trimmedHome;
                              final title = switch (n.type) {
                                HouseholdNotificationType.joinRequestReceived =>
                                  s.notifJoinRequestTitle,
                                HouseholdNotificationType.joinRequestAccepted =>
                                  s.notifJoinAcceptedTitle,
                              };
                              final body = switch (n.type) {
                                HouseholdNotificationType.joinRequestReceived =>
                                  s.notifJoinRequestBody(
                                    n.actorName,
                                    homeLabel,
                                  ),
                                HouseholdNotificationType.joinRequestAccepted =>
                                  s.notifJoinAcceptedBody(homeLabel),
                              };
                              final pendingReq =
                                  n.requestId != null &&
                                      n.type ==
                                          HouseholdNotificationType
                                              .joinRequestReceived
                                  ? pendingById[n.requestId!]
                                  : null;

                              return GestureDetector(
                                onTap: () async {
                                  await sheetRef
                                      .read(
                                        householdShareControllerProvider
                                            .notifier,
                                      )
                                      .markNotificationRead(n.id);
                                  if (!sheetContext.mounted) return;
                                  Navigator.of(sheetContext).pop();
                                  context.push(AppRoutes.household);
                                },
                                child: GlassSurface(
                                  borderRadius: 18,
                                  enableBlur: false,
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            n.type ==
                                                    HouseholdNotificationType
                                                        .joinRequestAccepted
                                                ? Icons.check_circle_outline
                                                : Icons.person_add_outlined,
                                            size: 18,
                                            color:
                                                n.type ==
                                                    HouseholdNotificationType
                                                        .joinRequestAccepted
                                                ? AppColors.secondary
                                                : AppColors.peach,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              title,
                                              style: theme.textTheme.labelLarge
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w800,
                                                    color: onSurface,
                                                  ),
                                            ),
                                          ),
                                          if (!n.isRead)
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: AppColors.peach,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        body,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: subtextColor),
                                      ),
                                      if (pendingReq != null) ...[
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton(
                                                onPressed: () => sheetRef
                                                    .read(
                                                      householdShareControllerProvider
                                                          .notifier,
                                                    )
                                                    .respondToRequest(
                                                      requestId: pendingReq.id,
                                                      accept: false,
                                                    ),
                                                child: Text(s.decline),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: FilledButton(
                                                onPressed: () => sheetRef
                                                    .read(
                                                      householdShareControllerProvider
                                                          .notifier,
                                                    )
                                                    .respondToRequest(
                                                      requestId: pendingReq.id,
                                                      accept: true,
                                                    ),
                                                style: FilledButton.styleFrom(
                                                  backgroundColor:
                                                      AppColors.peach,
                                                  foregroundColor:
                                                      AppColors.ink,
                                                ),
                                                child: Text(s.accept),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final auth = ref.watch(authProvider);
    ref.watch(subscriptionControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blurBaseColor = isDark
        ? AppColors.darkBackground
        : AppColors.bgBottom;
    final pets = ref.watch(petsStreamProvider).valueOrNull ?? const <Pet>[];
    final activeHouseholdAsync = ref.watch(activeHouseholdStreamProvider);
    final activeHousehold = activeHouseholdAsync.valueOrNull;
    final isHomeLoading =
        activeHouseholdAsync.isLoading && !activeHouseholdAsync.hasValue;
    final shareState = ref.watch(householdShareControllerProvider);
    final unreadNotifications = shareState.unreadNotificationCount;
    final rawHomeName = activeHousehold?.name.trim() ?? '';
    final homeChipLabel = (rawHomeName.isEmpty || rawHomeName == 'My household')
        ? s.homeChip
        : '$rawHomeName ▾';

    ref.listen<AsyncValue<List<Reminder>>>(upcomingRemindersStreamProvider, (
      _,
      _,
    ) {
      _syncNotifications();
    });
    ref.listen<AsyncValue<List<Pet>>>(petsStreamProvider, (_, _) {
      _syncNotifications();
    });
    ref.listen<bool>(notificationsEnabledProvider, (_, _) {
      _syncNotifications();
    });
    ref.listen<AsyncValue<List<Event>>>(todayEventsStreamProvider, (_, _) {
      _syncHomeWidget();
    });
    ref.listen<AsyncValue<List<Pet>>>(petsStreamProvider, (_, _) {
      _syncHomeWidget();
    });
    ref.listen<AsyncValue<List<Reminder>>>(upcomingRemindersStreamProvider, (_, _) {
      _syncHomeWidget();
    });
    ref.listen<bool>(isProProvider, (_, _) {
      _syncHomeWidget();
    });
    ref.listen<String>(weightUnitProvider, (_, _) {
      _syncHomeWidget();
    });
    ref.listen<AppLanguage>(languageProvider, (_, _) {
      _syncHomeWidget();
    });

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
                            child: isHomeLoading
                                ? const HomeChipSkeleton()
                                : Text(
                                    homeChipLabel,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: s.homeNotificationsTitle,
                          child: GestureDetector(
                            onTap: _showHomeNotificationsSheet,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                GlassSurface(
                                  borderRadius: 20,
                                  child: SizedBox(
                                    width: 40,
                                    height: 40,
                                    child: Center(
                                      child: Icon(
                                        unreadNotifications > 0
                                            ? Icons.notifications_active_rounded
                                            : Icons.notifications_outlined,
                                        size: 20,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                                if (unreadNotifications > 0)
                                  Positioned(
                                    top: -3,
                                    right: -3,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      constraints: const BoxConstraints(
                                        minWidth: 18,
                                        minHeight: 18,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.overdue,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 1.5,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        unreadNotifications > 9
                                            ? '9+'
                                            : '$unreadNotifications',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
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
                  ],
                ),
              ),
              Expanded(
                child: BackdropGroup(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (index) {
                      if (!_animatingToTab) _tab.value = index;
                    },
                    children: [
                      _KeepAliveTab(
                        child: TodayScreen(
                          selectedPetId: _selectedPetByTab[0],
                          onAddTask: _openAddEvent,
                        ),
                      ),
                      _KeepAliveTab(
                        // Filter bar lives inside the page so it slides with
                        // the content instead of popping in mid-swipe (which
                        // resized the PageView and caused a flicker).
                        child: Column(
                          children: [
                            const SizedBox(height: 6),
                            PetFilterBar(
                              pets: pets,
                              allPetsLabel: s.allPets,
                              selectedPetId: _selectedPetByTab[1],
                              onSelected: (petId) {
                                setState(() => _selectedPetByTab[1] = petId);
                              },
                            ),
                            Expanded(
                              child: TimelineScreen(
                                selectedPetId: _selectedPetByTab[1],
                                onAddEvent: _openAddEvent,
                                onSelectPet: (petId) {
                                  setState(() => _selectedPetByTab[1] = petId);
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      _KeepAliveTab(
                        child: Column(
                          children: [
                            const SizedBox(height: 6),
                            PetFilterBar(
                              pets: pets,
                              allPetsLabel: s.allPets,
                              selectedPetId: _selectedPetByTab[2],
                              onSelected: (petId) {
                                setState(() => _selectedPetByTab[2] = petId);
                              },
                            ),
                            Expanded(
                              child: CostsScreen(
                                selectedPetId: _selectedPetByTab[2],
                                onAddExpense: _openAddEvent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _KeepAliveTab(child: PetsScreen(onAddPet: _promptAddPet)),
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
                child: ValueListenableBuilder<int>(
                  valueListenable: _tab,
                  builder: (context, tabIndex, _) => LiquidGlassNavBar(
                    selectedIndex: tabIndex,
                    isAddOpen: _addSheetOpen,
                    useBackdropFilter: false,
                    labels: [s.navToday, s.navTimeline, s.navCosts, s.navPets],
                    onTabSelected: (index) async {
                      if (_tabIndex == index) return;
                      _tab.value = index;
                      _animatingToTab = true;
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
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(fontWeight: FontWeight.w800),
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

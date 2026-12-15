import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/auth/auth_provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/subscription_modal.dart';
import '../../data/local/database_providers.dart';
import '../../data/remote/household_invite_service.dart';
import '../auth/delete_account_flow.dart';



/// Screen 17 & 19: Settings, Language (EN/TH), Appearance (System / Light / Dark),
/// Units, notifications, households, and data export.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  bool? _osNotificationsEnabled;
  bool _pendingEnableAfterOsSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() => _refreshOsNotifications(fromResume: false));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshOsNotifications(fromResume: true);
    }
  }

  Future<void> _refreshOsNotifications({required bool fromResume}) async {
    final service = ref.read(notificationServiceProvider);
    final osEnabled = await service.areOsNotificationsEnabled();
    if (!mounted) return;
    final previousOs = _osNotificationsEnabled;
    setState(() => _osNotificationsEnabled = osEnabled);

    final appEnabled = ref.read(notificationsEnabledProvider);
    if (!osEnabled && appEnabled) {
      await ref.read(notificationsEnabledProvider.notifier).syncFromOs(false);
      await service.cancelAll();
    } else if (osEnabled &&
        fromResume &&
        (_pendingEnableAfterOsSettings || previousOs == false)) {
      _pendingEnableAfterOsSettings = false;
      await ref.read(notificationsEnabledProvider.notifier).syncFromOs(true);
      await _rescheduleNotifications(ref);
    }
    if (fromResume && !osEnabled) {
      _pendingEnableAfterOsSettings = false;
    }
  }

  Future<void> _rescheduleNotifications(WidgetRef targetRef) async {
    final service = targetRef.read(notificationServiceProvider);
    final reminders =
        targetRef.read(upcomingRemindersStreamProvider).valueOrNull ?? const [];
    final pets = targetRef.read(petsStreamProvider).valueOrNull ?? const [];
    await service.rescheduleUpcoming(reminders: reminders, pets: pets);
  }

  Future<void> _showEditDisplayNameDialog(
    BuildContext context,
    AuthUser user,
  ) async {
    final s = ref.read(stringsProvider);
    final messenger = ScaffoldMessenger.of(context);
    final updatedName = await showDialog<String>(
      context: context,
      builder: (_) => _EditDisplayNameDialog(
        s: s,
        initialName: user.displayName,
      ),
    );
    if (updatedName == null || !mounted) return;
    final trimmed = updatedName.trim();
    if (trimmed.isEmpty || trimmed == user.displayName) return;

    final ok = await ref.read(authProvider.notifier).updateDisplayName(trimmed);
    if (!ok || !mounted) return;
    await ref
        .read(householdShareControllerProvider.notifier)
        .updateCurrentUserDisplayName(trimmed);
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(s.displayNameSaved)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final language = ref.watch(languageProvider);
    final themeMode = ref.watch(themeModeProvider);
    final weightUnit = ref.watch(weightUnitProvider);
    final weekStart = ref.watch(weekStartProvider);
    final use24Hour = ref.watch(use24HourFormatProvider);
    final notificationsEnabled = ref.watch(notificationsEnabledProvider);
    final effectiveNotificationsEnabled =
        notificationsEnabled && (_osNotificationsEnabled ?? true);
    final auth = ref.watch(authProvider);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(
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
                          child: Icon(Icons.chevron_left, color: onSurface),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    s.settings,
                    style: AppTheme.headingStyle(
                      fontSize: 22,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: 18),
              PressableScale(
                onTap: () => context.push('${AppRoutes.signIn}?manage=1'),
                child: GlassSurface(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      _AccountBadge(user: auth.user),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              auth.user?.displayName ?? s.signInPromptTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              auth.user?.email ?? s.signInPromptSubtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: subtextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (auth.user != null)
                        IconButton(
                          tooltip: s.editDisplayName,
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              _showEditDisplayNameDialog(context, auth.user!),
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 19,
                            color: subtextColor,
                          ),
                        )
                      else
                        const SizedBox(width: 8),
                      Icon(Icons.chevron_right, color: subtextColor),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GlassSurface(
                borderRadius: 24,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    _CompactSettingRow(
                      icon: Icons.translate_rounded,
                      label: s.language,
                      onSurface: onSurface,
                      controlWidth: 118,
                      control: GlassSegmentedControl<AppLanguage>(
                        height: 32,
                        borderRadius: 16,
                        padding: const EdgeInsets.all(3),
                        fontSize: 12,
                        enableBlur: false,
                        options: AppLanguage.values,
                        selected: language,
                        labelBuilder: (lang) =>
                            lang == AppLanguage.en ? 'EN' : 'ไทย',
                        onChanged: (lang) {
                          ref.read(languageProvider.notifier).setLanguage(lang);
                        },
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      color: onSurface.withValues(alpha: 0.08),
                    ),
                    _CompactSettingRow(
                      icon: Icons.palette_outlined,
                      label: s.appearance,
                      onSurface: onSurface,
                      controlWidth: 126,
                      control: GlassSegmentedControl<ThemeMode>(
                        height: 32,
                        borderRadius: 16,
                        padding: const EdgeInsets.all(3),
                        enableBlur: false,
                        options: const [
                          ThemeMode.system,
                          ThemeMode.light,
                          ThemeMode.dark,
                        ],
                        selected: themeMode,
                        itemBuilder: (mode, _, color) => Tooltip(
                          message: switch (mode) {
                            ThemeMode.system => s.themeSystem,
                            ThemeMode.light => s.themeLight,
                            ThemeMode.dark => s.themeDark,
                          },
                          child: Icon(
                            switch (mode) {
                              ThemeMode.system => Icons.brightness_auto_rounded,
                              ThemeMode.light => Icons.wb_sunny_rounded,
                              ThemeMode.dark => Icons.nightlight_round,
                            },
                            size: 18,
                            color: color,
                          ),
                        ),
                        onChanged: (mode) {
                          ref
                              .read(themeModeProvider.notifier)
                              .setThemeMode(mode);
                        },
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      color: onSurface.withValues(alpha: 0.08),
                    ),
                    _CompactSettingRow(
                      icon: Icons.straighten_outlined,
                      label: s.units,
                      onSurface: onSurface,
                      controlWidth: 108,
                      control: GlassSegmentedControl<String>(
                        height: 32,
                        borderRadius: 16,
                        padding: const EdgeInsets.all(3),
                        fontSize: 12,
                        enableBlur: false,
                        options: const ['kg', 'lb'],
                        selected: weightUnit,
                        labelBuilder: (u) => u,
                        onChanged: (unit) {
                          ref.read(weightUnitProvider.notifier).setUnit(unit);
                        },
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      color: onSurface.withValues(alpha: 0.08),
                    ),
                    _CompactSettingRow(
                      icon: Icons.calendar_view_week_outlined,
                      label: s.weekStartsOn,
                      onSurface: onSurface,
                      controlWidth: 118,
                      control: GlassSegmentedControl<CalendarWeekStart>(
                        height: 32,
                        borderRadius: 16,
                        padding: const EdgeInsets.all(3),
                        fontSize: 12,
                        enableBlur: false,
                        options: const [
                          CalendarWeekStart.sunday,
                          CalendarWeekStart.monday,
                        ],
                        selected: weekStart,
                        labelBuilder: (w) => w == CalendarWeekStart.sunday
                            ? s.weekStartSun
                            : s.weekStartMon,
                        onChanged: (w) {
                          ref.read(weekStartProvider.notifier).setWeekStart(w);
                        },
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      color: onSurface.withValues(alpha: 0.08),
                    ),
                    _CompactSettingRow(
                      icon: Icons.schedule_outlined,
                      label: s.timeFormatLabel,
                      onSurface: onSurface,
                      controlWidth: 118,
                      control: GlassSegmentedControl<bool>(
                        height: 32,
                        borderRadius: 16,
                        padding: const EdgeInsets.all(3),
                        fontSize: 12,
                        enableBlur: false,
                        options: const [false, true],
                        selected: use24Hour,
                        labelBuilder: (is24) =>
                            is24 ? s.timeFormat24h : s.timeFormat12h,
                        onChanged: (is24) {
                          ref
                              .read(use24HourFormatProvider.notifier)
                              .setUse24Hour(is24);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              GlassSurface(
                borderRadius: 24,
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    _SettingsTile(
                      icon: effectiveNotificationsEnabled
                          ? Icons.notifications_outlined
                          : Icons.notifications_off_outlined,
                      title: s.notifications,
                      subtitle: effectiveNotificationsEnabled
                          ? s.allowNotifications
                          : (_osNotificationsEnabled == false
                              ? '${s.disallowNotifications} · ${s.osNotificationsDisabledHint}'
                              : s.disallowNotifications),
                      onSurface: onSurface,
                      subtextColor: subtextColor,
                      onTap: () => _showNotificationsSheet(context),
                    ),
                    _SettingsTile(
                      icon: Icons.home_outlined,
                      title: s.households,
                      subtitle: s.manageHomeAndMembers,
                      onSurface: onSurface,
                      subtextColor: subtextColor,
                      onTap: () => context.push(AppRoutes.household),
                    ),
                    _SettingsTile(
                      icon: Icons.category_outlined,
                      title: s.isThai ? 'หมวดย่อยกิจกรรม' : 'Activity subcategories',
                      subtitle: s.isThai
                          ? 'เพิ่มและแก้ไขหมวดบันทึกของคุณ'
                          : 'Create and rename your activity categories',
                      onSurface: onSurface,
                      subtextColor: subtextColor,
                      onTap: () => context.push(AppRoutes.subcategories),
                    ),
                    _SettingsTile(
                      icon: Icons.workspace_premium_outlined,
                      title: s.subscription,
                      subtitle: s.subscriptionSubtitle,
                      onSurface: onSurface,
                      subtextColor: subtextColor,
                      onTap: () => showSubscriptionModal(context),
                    ),
                  ],
                ),
              ),
              if (auth.isSignedIn) ...[
                const SizedBox(height: 48),
                Center(
                  child: TextButton(
                    onPressed: auth.isLoading
                        ? null
                        : () => confirmDeleteAccount(context, ref),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.overdue,
                    ),
                    child: Text(s.deleteAccount),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showNotificationsSheet(BuildContext context) async {
    await _refreshOsNotifications(fromResume: false);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      builder: (sheetContext) => Consumer(
        builder: (sheetContext, sheetRef, _) {
          final theme = Theme.of(sheetContext);
          final s = sheetRef.watch(stringsProvider);
          final appEnabled = sheetRef.watch(notificationsEnabledProvider);
          final osEnabled = _osNotificationsEnabled ?? true;
          final enabled = appEnabled && osEnabled;
          final onSurface = theme.colorScheme.onSurface;
          final subtextColor = theme.colorScheme.onSurfaceVariant;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: GlassSurface(
              borderRadius: 28,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.notifications,
                    style: AppTheme.headingStyle(
                      fontSize: 22,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.notificationsOpenSettingsNote,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: subtextColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.notifications_active_outlined,
                      color: onSurface,
                    ),
                    title: Text(
                      s.allowNotifications,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    subtitle: !osEnabled
                        ? Text(
                            s.osNotificationsDisabledHint,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.overdue,
                            ),
                          )
                        : null,
                    trailing: enabled
                        ? const Icon(
                            Icons.check_rounded,
                            color: AppColors.secondary,
                          )
                        : null,
                    onTap: () async {
                      final service = sheetRef.read(
                        notificationServiceProvider,
                      );
                      await service.requestPermissions();
                      final grantedNow =
                          await service.areOsNotificationsEnabled();
                      if (mounted) {
                        setState(() => _osNotificationsEnabled = grantedNow);
                      }
                      if (grantedNow) {
                        _pendingEnableAfterOsSettings = false;
                        await sheetRef
                            .read(notificationsEnabledProvider.notifier)
                            .setEnabled(true);
                        await _rescheduleNotifications(sheetRef);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      } else {
                        _pendingEnableAfterOsSettings = true;
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                        await service.openSystemNotificationSettings();
                      }
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.notifications_off_outlined,
                      color: onSurface,
                    ),
                    title: Text(
                      s.disallowNotifications,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    trailing: !enabled
                        ? const Icon(
                            Icons.check_rounded,
                            color: AppColors.secondary,
                          )
                        : null,
                    onTap: () async {
                      _pendingEnableAfterOsSettings = false;
                      await sheetRef
                          .read(notificationsEnabledProvider.notifier)
                          .setEnabled(false);
                      await sheetRef
                          .read(notificationServiceProvider)
                          .cancelAll();
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                  ),
                  Divider(
                    height: 12,
                    thickness: 0.6,
                    color: onSurface.withValues(alpha: 0.10),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.settings_outlined, color: onSurface),
                    title: Text(
                      s.openDeviceNotificationSettings,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    subtitle: Text(
                      osEnabled
                          ? s.osNotificationsEnabledHint
                          : s.osNotificationsDisabledHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subtextColor,
                      ),
                    ),
                    trailing: Icon(
                      Icons.open_in_new_rounded,
                      size: 18,
                      color: subtextColor,
                    ),
                    onTap: () async {
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                      await sheetRef
                          .read(notificationServiceProvider)
                          .openSystemNotificationSettings();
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
}

class _EditDisplayNameDialog extends StatefulWidget {
  const _EditDisplayNameDialog({
    required this.s,
    required this.initialName,
  });

  final AppStrings s;
  final String initialName;

  @override
  State<_EditDisplayNameDialog> createState() => _EditDisplayNameDialogState();
}

class _EditDisplayNameDialogState extends State<_EditDisplayNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = widget.s.enterDisplayNameWarning);
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return AlertDialog(
      title: Text(s.editDisplayName),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: s.displayNameLabel,
          hintText: s.displayNameHint,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(s.save),
        ),
      ],
    );
  }
}

class _AccountBadge extends StatelessWidget {
  const _AccountBadge({required this.user});

  final AuthUser? user;

  @override
  Widget build(BuildContext context) {
    final current = user;
    if (current == null) {
      return Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.peach.withValues(alpha: 0.25),
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.person_outline_rounded,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      );
    }

    final fallback = Container(
      width: 46,
      height: 46,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.peach,
      ),
      alignment: Alignment.center,
      child: Text(
        current.initial,
        style: AppTheme.headingStyle(fontSize: 20, color: AppColors.ink),
      ),
    );

    final url = current.photoUrl?.trim();
    if (url == null || url.isEmpty) return fallback;

    return ClipOval(
      child: Image.network(
        url,
        width: 46,
        height: 46,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onSurface,
    required this.subtextColor,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color onSurface;
  final Color subtextColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: onSurface),
      title: Text(
        title,
        style: textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: textTheme.bodyMedium?.copyWith(color: subtextColor),
      ),
      trailing: onTap != null
          ? Icon(Icons.chevron_right, color: subtextColor)
          : null,
    );
  }
}

class _CompactSettingRow extends StatelessWidget {
  const _CompactSettingRow({
    required this.icon,
    required this.label,
    required this.onSurface,
    required this.controlWidth,
    required this.control,
  });

  final IconData icon;
  final String label;
  final Color onSurface;
  final double controlWidth;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: onSurface),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: controlWidth, child: control),
        ],
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';

/// Screen 17 & 19: Settings, Language (EN/TH), Appearance (System / Light / Dark),
/// Units, notifications, households, and data export.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final language = ref.watch(languageProvider);
    final themeMode = ref.watch(themeModeProvider);
    final weightUnit = ref.watch(weightUnitProvider);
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
              GlassSurface(
                borderRadius: 24,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.translate_rounded, color: onSurface),
                        const SizedBox(width: 10),
                        Text(
                          s.language,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.languageSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subtextColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassSegmentedControl<AppLanguage>(
                      options: AppLanguage.values,
                      selected: language,
                      labelBuilder: (lang) => lang.nativeName,
                      onChanged: (lang) {
                        ref.read(languageProvider.notifier).setLanguage(lang);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              GlassSurface(
                borderRadius: 24,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.palette_outlined, color: onSurface),
                        const SizedBox(width: 10),
                        Text(
                          s.appearance,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.appearanceSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subtextColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassSegmentedControl<ThemeMode>(
                      options: const [
                        ThemeMode.system,
                        ThemeMode.light,
                        ThemeMode.dark,
                      ],
                      selected: themeMode,
                      labelBuilder: (mode) => switch (mode) {
                        ThemeMode.system => s.themeSystem,
                        ThemeMode.light => s.themeLight,
                        ThemeMode.dark => s.themeDark,
                      },
                      onChanged: (mode) {
                        ref
                            .read(themeModeProvider.notifier)
                            .setThemeMode(mode);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              GlassSurface(
                borderRadius: 24,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.straighten_outlined, color: onSurface),
                        const SizedBox(width: 10),
                        Text(
                          s.units,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.unitsSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subtextColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassSegmentedControl<String>(
                      options: const ['kg', 'lb'],
                      selected: weightUnit,
                      labelBuilder: (u) => u == 'kg' ? s.unitKg : s.unitLb,
                      onChanged: (unit) {
                        ref.read(weightUnitProvider.notifier).setUnit(unit);
                      },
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
                      icon: Icons.notifications_outlined,
                      title: s.notifications,
                      subtitle: s.notificationsSubtitle,
                      onSurface: onSurface,
                      subtextColor: subtextColor,
                    ),
                    _SettingsTile(
                      icon: Icons.home_outlined,
                      title: s.households,
                      subtitle: s.householdsSubtitle,
                      onSurface: onSurface,
                      subtextColor: subtextColor,
                    ),
                    _SettingsTile(
                      icon: Icons.download_outlined,
                      title: s.dataExport,
                      subtitle: s.dataExportSubtitle,
                      onSurface: onSurface,
                      subtextColor: subtextColor,
                    ),
                    _SettingsTile(
                      icon: Icons.workspace_premium_outlined,
                      title: s.subscription,
                      subtitle: s.subscriptionSubtitle,
                      onSurface: onSurface,
                      subtextColor: subtextColor,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color onSurface;
  final Color subtextColor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: onSurface),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w700, color: onSurface),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: subtextColor),
      ),
    );
  }
}

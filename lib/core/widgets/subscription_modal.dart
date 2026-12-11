import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'glass_surface.dart';

/// Opens the Liquid Glass Subscription modal highlighting Pro features
/// (more than 1 photo per activity, and being in 2+ homes).
Future<void> showSubscriptionModal(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (sheetContext) => Consumer(
      builder: (sheetContext, sheetRef, _) {
        final theme = Theme.of(sheetContext);
        final s = sheetRef.watch(stringsProvider);
        final onSurface = theme.colorScheme.onSurface;
        final subtextColor = theme.colorScheme.onSurfaceVariant;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: GlassSurface(
            borderRadius: 28,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.butter,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.workspace_premium_outlined,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.subscription,
                          style: AppTheme.headingStyle(
                            fontSize: 22,
                            color: onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.subscriptionModalSubtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: subtextColor,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _ProFeatureRow(
                    icon: Icons.collections_outlined,
                    title: s.proFeatureMultiPhotoTitle,
                    subtitle: s.proFeatureMultiPhotoDesc,
                    onSurface: onSurface,
                    subtextColor: subtextColor,
                  ),
                  const SizedBox(height: 10),
                  _ProFeatureRow(
                    icon: Icons.home_work_outlined,
                    title: s.proFeatureMultiHomeTitle,
                    subtitle: s.proFeatureMultiHomeDesc,
                    onSurface: onSurface,
                    subtextColor: subtextColor,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.subscriptionComingSoon,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: subtextColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: FilledButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.peach,
                        foregroundColor: AppColors.ink,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        s.close,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ProFeatureRow extends StatelessWidget {
  const _ProFeatureRow({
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
    final textTheme = Theme.of(context).textTheme;
    return GlassSurface(
      borderRadius: 18,
      enableBlur: false,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.peach.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: onSurface),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: textTheme.bodySmall?.copyWith(color: subtextColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

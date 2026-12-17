import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../billing/revenuecat_service.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'glass_surface.dart';

enum _PlanChoice { monthly, yearly, lifetime }

/// Opens the compact Liquid Glass Subscription modal with Monthly / Yearly /
/// Lifetime in a single row and direct RevenueCat checkout on Upgrade.
Future<void> showSubscriptionModal(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.ink.withValues(alpha: 0.35),
    isScrollControlled: true,
    builder: (sheetContext) => const _SubscriptionModalSheet(),
  );
}

class _SubscriptionModalSheet extends ConsumerStatefulWidget {
  const _SubscriptionModalSheet();

  @override
  ConsumerState<_SubscriptionModalSheet> createState() =>
      _SubscriptionModalSheetState();
}

class _SubscriptionModalSheetState
    extends ConsumerState<_SubscriptionModalSheet> {
  _PlanChoice _selected = _PlanChoice.yearly;

  @override
  void initState() {
    super.initState();
    if (kBillingPurchaseEnabled) {
      Future.microtask(
        () => ref.read(subscriptionControllerProvider.notifier).refresh(),
      );
    }
  }

  Package? _resolvePackage(SubscriptionState sub, _PlanChoice choice) {
    final direct = switch (choice) {
      _PlanChoice.monthly => sub.monthlyPackage,
      _PlanChoice.yearly => sub.yearlyPackage,
      _PlanChoice.lifetime => sub.lifetimePackage,
    };
    if (direct != null) return direct;

    for (final pkg in sub.availablePackages) {
      final id = pkg.identifier.toLowerCase();
      final prodId = pkg.storeProduct.identifier.toLowerCase();
      final matches = switch (choice) {
        _PlanChoice.monthly =>
          pkg.packageType == PackageType.monthly ||
              id.contains('month') ||
              prodId.contains('month'),
        _PlanChoice.yearly =>
          pkg.packageType == PackageType.annual ||
              id.contains('year') ||
              id.contains('annual') ||
              prodId.contains('year') ||
              prodId.contains('annual'),
        _PlanChoice.lifetime =>
          pkg.packageType == PackageType.lifetime ||
              id.contains('life') ||
              prodId.contains('life'),
      };
      if (matches) return pkg;
    }
    return null;
  }

  String _priceFor(SubscriptionState sub, _PlanChoice choice, AppStrings s) {
    final pkg = _resolvePackage(sub, choice);
    if (pkg != null) return pkg.storeProduct.priceString;
    return switch (choice) {
      _PlanChoice.monthly => s.isThai ? '฿29' : '\$0.99',
      _PlanChoice.yearly => s.isThai ? '฿299' : '\$9.99',
      _PlanChoice.lifetime => s.isThai ? '฿599' : '\$19.99',
    };
  }

  Future<void> _handlePurchase() async {
    final controller = ref.read(subscriptionControllerProvider.notifier);
    var sub = ref.read(subscriptionControllerProvider);
    var pkg = _resolvePackage(sub, _selected);

    if (pkg == null) {
      await controller.refresh();
      if (!mounted) return;
      sub = ref.read(subscriptionControllerProvider);
      pkg = _resolvePackage(sub, _selected);
    }

    if (pkg == null) {
      if (!mounted) return;
      final s = ref.read(stringsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(sub.errorMessage ?? s.proPlanUnavailable)),
      );
      return;
    }

    final unlocked = await controller.purchasePackage(pkg);
    if (!mounted) return;
    if (unlocked) {
      final s = ref.read(stringsProvider);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.proPurchaseSuccess)));
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleRestore() async {
    final restored = await ref
        .read(subscriptionControllerProvider.notifier)
        .restorePurchases();
    if (!mounted) return;
    final s = ref.read(stringsProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(restored ? s.proRestoreSuccess : s.proRestoreNoneFound),
      ),
    );
    if (restored) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final sub = ref.watch(subscriptionControllerProvider);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: GlassSurface(
        borderRadius: 28,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.butter,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.workspace_premium_outlined,
                      size: 20,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.subscription,
                      style: AppTheme.headingStyle(
                        fontSize: 20,
                        color: onSurface,
                      ),
                    ),
                  ),
                  if (sub.isPro)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.secondary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        s.proActiveBadge,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.secondary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  else if (!kBillingPurchaseEnabled)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.peach.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        s.comingSoonBadge,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: onSurface,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              if (!kBillingPurchaseEnabled) ...[
                const SizedBox(height: 8),
                Text(
                  s.subscriptionModalSubtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: subtextColor,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              _CompactProPerksCard(
                perks: [
                  (Icons.collections_outlined, s.proFeatureMultiPhotoTitle),
                  (Icons.home_work_outlined, s.proFeatureMultiHomeTitle),
                  (Icons.widgets_outlined, s.proFeatureWidgetTitle),
                ],
                onSurface: onSurface,
                subtextColor: subtextColor,
              ),
              const SizedBox(height: 12),
              if (sub.isPro) ...[
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: sub.isLoading
                        ? null
                        : () => ref
                              .read(subscriptionControllerProvider.notifier)
                              .presentCustomerCenter(),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.peach,
                      foregroundColor: AppColors.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.manage_accounts_outlined, size: 18),
                    label: Text(
                      s.proManageSubscription,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ] else if (!kBillingPurchaseEnabled) ...[
                Text(
                  s.subscriptionComingSoon,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: subtextColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: null,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text(
                      s.comingSoonBadge,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: _CompactPlanTile(
                        selected: _selected == _PlanChoice.monthly,
                        title: s.proPlanMonthlyTitle,
                        price: _priceFor(sub, _PlanChoice.monthly, s),
                        period: s.proPeriodMonthly,
                        onTap: () =>
                            setState(() => _selected = _PlanChoice.monthly),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CompactPlanTile(
                        selected: _selected == _PlanChoice.yearly,
                        title: s.proPlanYearlyTitle,
                        price: _priceFor(sub, _PlanChoice.yearly, s),
                        period: s.proPeriodYearly,
                        onTap: () =>
                            setState(() => _selected = _PlanChoice.yearly),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CompactPlanTile(
                        selected: _selected == _PlanChoice.lifetime,
                        title: s.proPlanLifetimeTitle,
                        price: _priceFor(sub, _PlanChoice.lifetime, s),
                        period: s.proPeriodLifetime,
                        onTap: () =>
                            setState(() => _selected = _PlanChoice.lifetime),
                      ),
                    ),
                  ],
                ),
                if (sub.errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    sub.errorMessage!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.overdue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton(
                    onPressed: sub.isLoading ? null : _handlePurchase,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.peach,
                      foregroundColor: AppColors.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: sub.isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: AppColors.ink,
                            ),
                          )
                        : Text(
                            s.proUpgradeCta,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                  ),
                ),
              ],
              if (kBillingPurchaseEnabled) ...[
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      onPressed: sub.isLoading ? null : _handleRestore,
                      child: Text(
                        s.proRestorePurchases,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: subtextColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactProPerksCard extends StatelessWidget {
  const _CompactProPerksCard({
    required this.perks,
    required this.onSurface,
    required this.subtextColor,
  });

  final List<(IconData, String)> perks;
  final Color onSurface;
  final Color subtextColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassSurface(
      borderRadius: 16,
      enableBlur: false,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < perks.length; i++) ...[
            if (i > 0) const SizedBox(height: 5),
            Row(
              children: [
                Icon(perks[i].$1, size: 15, color: AppColors.ctaEnd),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    perks[i].$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactPlanTile extends StatelessWidget {
  const _CompactPlanTile({
    required this.selected,
    required this.title,
    required this.price,
    required this.period,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String price;
  final String period;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.peach.withValues(alpha: 0.24)
              : theme.colorScheme.surface.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? AppColors.peach
                : onSurface.withValues(alpha: 0.12),
            width: selected ? 2.0 : 1.0,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                maxLines: 1,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                price,
                maxLines: 1,
                style: AppTheme.headingStyle(fontSize: 17, color: onSurface),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                period,
                maxLines: 1,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: subtextColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

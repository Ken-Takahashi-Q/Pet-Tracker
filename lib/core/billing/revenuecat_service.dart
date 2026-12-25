import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';

import '../auth/auth_provider.dart';

/// Whether live subscription checkout & plan pricing are enabled in the UI.
/// Defaults to `true`; pass `--dart-define=ENABLE_BILLING=false` to disable checkout.
const bool kBillingPurchaseEnabled = bool.fromEnvironment(
  'ENABLE_BILLING',
  defaultValue: false,
);

/// Whether Premium / subscription UI is visible on the current platform.
/// Hidden on Apple devices (iOS & macOS) for the initial v1 App Store release
/// until billing launches in v2 (`ENABLE_BILLING=true`).
bool get isPremiumUiEnabled {
  if (kBillingPurchaseEnabled) return true;
  final isApple =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);
  return !isApple;
}

/// RevenueCat entitlement identifier configured in the dashboard.
const String kPetTrackerPremiumEntitlement = 'pet_tracker_premium';

/// RevenueCat product / package identifiers.
const String kProductMonthly = 'monthly';
const String kProductYearly = 'yearly';
const String kProductLifetime = 'lifetime';

/// RevenueCat SDK configuration & initialization helper.
class RevenueCatConfig {
  /// RevenueCat Test Store API key for development & sandbox testing.
  /// Override in release builds via:
  ///   --dart-define=RC_ANDROID_KEY=goog_xxx --dart-define=RC_IOS_KEY=appl_xxx
  static const String _testStoreKey = 'test_lwyQOliqNvQIrVBwkmWKORILMbq';
  static const String _androidProdKey = String.fromEnvironment(
    'RC_ANDROID_KEY',
  );
  static const String _iosProdKey = String.fromEnvironment('RC_IOS_KEY');

  static bool _initialized = false;

  static String get _apiKey {
    if (kIsWeb) return '';
    if (defaultTargetPlatform == TargetPlatform.android &&
        _androidProdKey.isNotEmpty) {
      return _androidProdKey;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS && _iosProdKey.isNotEmpty) {
      return _iosProdKey;
    }
    // Never ship the Test Store key in release builds.
    return kReleaseMode ? '' : _testStoreKey;
  }

  /// Initializes RevenueCat once at startup after `Firebase.initializeApp()`.
  static Future<void> initialize({String? initialUserId}) async {
    if (_initialized ||
        kIsWeb ||
        !kBillingPurchaseEnabled ||
        !isPremiumUiEnabled) {
      return;
    }
    final key = _apiKey;
    if (key.isEmpty || (!kDebugMode && key.startsWith('test_'))) {
      debugPrint(
        'RevenueCat initialization skipped: missing production API key for non-debug build.',
      );
      return;
    }

    try {
      await Purchases.setLogLevel(kDebugMode ? LogLevel.debug : LogLevel.warn);
      final configuration = PurchasesConfiguration(key);
      if (initialUserId != null && initialUserId.isNotEmpty) {
        configuration.appUserID = initialUserId;
      }
      await Purchases.configure(configuration);
      _initialized = true;
    } catch (e) {
      debugPrint('RevenueCat initialization skipped: $e');
    }
  }

  static bool get isInitialized => _initialized;
}

/// Reactive subscription state for Pet-Tracker.
class SubscriptionState {
  const SubscriptionState({
    this.customerInfo,
    this.currentOffering,
    this.isLoading = false,
    this.errorMessage,
  });

  final CustomerInfo? customerInfo;
  final Offering? currentOffering;
  final bool isLoading;
  final String? errorMessage;

  /// Returns `true` when the `pet_tracker_premium` entitlement is active.
  bool get isPro =>
      customerInfo?.entitlements.active.containsKey(
        kPetTrackerPremiumEntitlement,
      ) ??
      false;

  /// Active or historical entitlement metadata for `pet_tracker_premium`.
  EntitlementInfo? get proEntitlement =>
      customerInfo?.entitlements.all[kPetTrackerPremiumEntitlement];

  List<Package> get availablePackages =>
      currentOffering?.availablePackages ?? const <Package>[];

  Package? get monthlyPackage =>
      currentOffering?.monthly ?? _findById(kProductMonthly);

  Package? get yearlyPackage =>
      currentOffering?.annual ?? _findById(kProductYearly);

  Package? get lifetimePackage =>
      currentOffering?.lifetime ?? _findById(kProductLifetime);

  Package? _findById(String id) {
    for (final pkg in availablePackages) {
      if (pkg.identifier == id || pkg.storeProduct.identifier == id) {
        return pkg;
      }
    }
    return null;
  }

  SubscriptionState copyWith({
    CustomerInfo? customerInfo,
    Offering? currentOffering,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SubscriptionState(
      customerInfo: customerInfo ?? this.customerInfo,
      currentOffering: currentOffering ?? this.currentOffering,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final subscriptionControllerProvider =
    StateNotifierProvider<SubscriptionController, SubscriptionState>((ref) {
      final controller = SubscriptionController();

      ref.listen<String?>(authProvider.select((s) => s.user?.id), (
        previous,
        next,
      ) {
        controller.syncUserIdentity(next);
      }, fireImmediately: true);

      return controller;
    });

/// Convenience selector checking whether `pet_tracker_premium` is active.
final isProProvider = Provider<bool>((ref) {
  return ref.watch(subscriptionControllerProvider.select((s) => s.isPro));
});

/// Exposes the latest [CustomerInfo] snapshot.
final customerInfoProvider = Provider<CustomerInfo?>((ref) {
  return ref.watch(
    subscriptionControllerProvider.select((s) => s.customerInfo),
  );
});

class SubscriptionController extends StateNotifier<SubscriptionState> {
  SubscriptionController() : super(const SubscriptionState()) {
    _bootstrap();
  }

  bool _listenerAttached = false;

  Future<void> _bootstrap() async {
    if (kIsWeb || !RevenueCatConfig.isInitialized) return;

    if (!_listenerAttached) {
      Purchases.addCustomerInfoUpdateListener(_onCustomerInfoUpdated);
      _listenerAttached = true;
    }

    await refresh();
  }

  void _onCustomerInfoUpdated(CustomerInfo info) {
    if (!mounted) return;
    state = state.copyWith(customerInfo: info, clearError: true);
  }

  /// Syncs the RevenueCat App User ID with Firebase Auth UID.
  Future<void> syncUserIdentity(String? userId) async {
    if (kIsWeb || !RevenueCatConfig.isInitialized) return;
    try {
      if (userId != null && userId.isNotEmpty) {
        final result = await Purchases.logIn(userId);
        if (mounted) {
          state = state.copyWith(
            customerInfo: result.customerInfo,
            clearError: true,
          );
        }
      } else {
        final isAnonymous = await Purchases.isAnonymous;
        if (!isAnonymous) {
          final info = await Purchases.logOut();
          if (mounted) {
            state = state.copyWith(customerInfo: info, clearError: true);
          }
        }
      }
    } catch (e) {
      debugPrint('RevenueCat identity sync failed: $e');
    }
  }

  /// Retrieves fresh [CustomerInfo] and current [Offerings] from RevenueCat.
  Future<void> refresh() async {
    if (kIsWeb || !RevenueCatConfig.isInitialized) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        Purchases.getCustomerInfo(),
        Purchases.getOfferings(),
      ]);
      final info = results[0] as CustomerInfo;
      final offerings = results[1] as Offerings;
      if (!mounted) return;
      state = state.copyWith(
        customerInfo: info,
        currentOffering: offerings.current,
        isLoading: false,
        clearError: true,
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: _mapError(e));
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  /// Purchases [package] using the modern `Purchases.purchase(PurchaseParams.package(...))` API.
  Future<bool> purchasePackage(Package package) async {
    if (kIsWeb || !RevenueCatConfig.isInitialized) return false;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final PurchaseResult result = await Purchases.purchase(
        PurchaseParams.package(package),
      );
      final info = result.customerInfo;
      if (!mounted) return false;
      state = state.copyWith(
        customerInfo: info,
        isLoading: false,
        clearError: true,
      );
      return info.entitlements.active.containsKey(
        kPetTrackerPremiumEntitlement,
      );
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) {
        if (mounted) state = state.copyWith(isLoading: false, clearError: true);
        return false;
      }
      if (mounted) {
        state = state.copyWith(isLoading: false, errorMessage: _mapError(e));
      }
      return false;
    } catch (e) {
      if (mounted) {
        state = state.copyWith(isLoading: false, errorMessage: e.toString());
      }
      return false;
    }
  }

  /// Restores previous store purchases and updates `pet_tracker_premium` status.
  Future<bool> restorePurchases() async {
    if (kIsWeb || !RevenueCatConfig.isInitialized) return false;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final info = await Purchases.restorePurchases();
      if (!mounted) return false;
      state = state.copyWith(
        customerInfo: info,
        isLoading: false,
        clearError: true,
      );
      return info.entitlements.active.containsKey(
        kPetTrackerPremiumEntitlement,
      );
    } on PlatformException catch (e) {
      if (mounted) {
        state = state.copyWith(isLoading: false, errorMessage: _mapError(e));
      }
      return false;
    } catch (e) {
      if (mounted) {
        state = state.copyWith(isLoading: false, errorMessage: e.toString());
      }
      return false;
    }
  }

  /// Presents the RevenueCat Paywall only if `pet_tracker_premium` is not active.
  Future<bool> presentPaywallIfNeeded() async {
    if (kIsWeb || !RevenueCatConfig.isInitialized) return false;
    try {
      final PaywallResult result = await RevenueCatUI.presentPaywallIfNeeded(
        kPetTrackerPremiumEntitlement,
        offering: state.currentOffering,
      );
      if (result == PaywallResult.purchased ||
          result == PaywallResult.restored) {
        await refresh();
        return state.isPro;
      }
      return result == PaywallResult.notPresented && state.isPro;
    } catch (e) {
      debugPrint('presentPaywallIfNeeded failed: $e');
      return false;
    }
  }

  /// Presents the configured RevenueCat Paywall for the current offering.
  Future<PaywallResult> presentPaywall() async {
    if (kIsWeb || !RevenueCatConfig.isInitialized) {
      return PaywallResult.notPresented;
    }
    try {
      final PaywallResult result = await RevenueCatUI.presentPaywall(
        offering: state.currentOffering,
      );
      if (result == PaywallResult.purchased ||
          result == PaywallResult.restored) {
        await refresh();
      }
      return result;
    } catch (e) {
      debugPrint('presentPaywall failed: $e');
      return PaywallResult.error;
    }
  }

  /// Opens RevenueCat Customer Center so Premium subscribers can manage plans,
  /// restore purchases, or request support/refunds.
  Future<void> presentCustomerCenter() async {
    if (kIsWeb || !RevenueCatConfig.isInitialized) return;
    try {
      await RevenueCatUI.presentCustomerCenter();
      await refresh();
    } catch (e) {
      debugPrint('presentCustomerCenter failed: $e');
    }
  }

  String _mapError(PlatformException e) {
    final code = PurchasesErrorHelper.getErrorCode(e);
    return switch (code) {
      PurchasesErrorCode.networkError ||
      PurchasesErrorCode.offlineConnectionError =>
        'No internet connection. Please check your network and try again.',
      PurchasesErrorCode.purchaseNotAllowedError =>
        'Purchases are disabled on this device.',
      PurchasesErrorCode.paymentPendingError => 'Payment is pending approval. Premium access will unlock once confirmed.',
      PurchasesErrorCode.productAlreadyPurchasedError =>
        'You already own this plan. Try tapping Restore Purchases.',
      PurchasesErrorCode.storeProblemError =>
        'The store is temporarily unavailable. Please try again shortly.',
      _ => e.message ?? 'Something went wrong while processing your request.',
    };
  }

  @override
  void dispose() {
    if (_listenerAttached) {
      Purchases.removeCustomerInfoUpdateListener(_onCustomerInfoUpdated);
    }
    super.dispose();
  }
}

import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:trip_pulse_ai/core/constants/app_constants.dart';

// ─────────────────────────────────────────────────────────────────────────────
// State model
// ─────────────────────────────────────────────────────────────────────────────

enum RCStatus {
  loading,
  free,
  premium,
  error,

  /// Google Play Billing accepted the purchase but it's awaiting external
  /// confirmation (e.g. a bank transfer, carrier billing, or cash-balance
  /// payment method that needs extra verification time) — not a failure.
  /// Access is granted automatically via the customer-info listener once
  /// it clears.
  pending,
}

class RevenueCatState {
  final RCStatus status;
  final String? activeProductId;
  final DateTime? expiresAt;

  /// Live offerings fetched from RevenueCat dashboard
  final Offerings? offerings;

  /// Human-readable error if status == error
  final String? errorMessage;

  const RevenueCatState({
    this.status = RCStatus.loading,
    this.activeProductId,
    this.expiresAt,
    this.offerings,
    this.errorMessage,
  });

  bool get isPremium => status == RCStatus.premium;
  bool get isLoading => status == RCStatus.loading;

  RevenueCatState copyWith({
    RCStatus? status,
    String? activeProductId,
    DateTime? expiresAt,
    bool clearEntitlement = false,
    Offerings? offerings,
    String? errorMessage,
  }) {
    return RevenueCatState(
      status: status ?? this.status,
      activeProductId: clearEntitlement
          ? null
          : activeProductId ?? this.activeProductId,
      expiresAt: clearEntitlement ? null : expiresAt ?? this.expiresAt,
      offerings: offerings ?? this.offerings,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// RevenueCat Service — StateNotifier
// ─────────────────────────────────────────────────────────────────────────────

class RevenueCatService extends StateNotifier<RevenueCatState> {
  RevenueCatService() : super(const RevenueCatState()) {
    _initialization = _initialize();
  }

  late final Future<void> _initialization;
  Future<void> _identityOperations = Future.value();
  int _identityVersion = 0;
  bool _switchingIdentity = false;
  String? _boundUid;
  String? get _currentUid {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  bool get supportsPurchases =>
      (Platform.isAndroid
              ? AppConstants.revenueCatAndroidApiKey
              : AppConstants.revenueCatIosApiKey)
          .isNotEmpty;

  /// Optional onboarding offer: never block app entry on store failure.
  Future<bool> prepareOnboardingOffer() async {
    if (!supportsPurchases) return false;
    try {
      await _initialization.timeout(const Duration(seconds: 8));
      await _identityOperations.timeout(const Duration(seconds: 8));
      if (!mounted ||
          _boundUid != _currentUid ||
          state.status != RCStatus.free) {
        return false;
      }
      await _fetchOfferings().timeout(const Duration(seconds: 8));
      return mounted &&
          state.status == RCStatus.free &&
          (state.offerings?.current?.availablePackages.isNotEmpty ?? false);
    } catch (_) {
      return false;
    }
  }

  // ── Init ─────────────────────────────────────────────────────

  Future<void> _initialize() async {
    try {
      if (!supportsPurchases) {
        state = state.copyWith(status: RCStatus.free);
        return;
      }
      await Purchases.setLogLevel(kDebugMode ? LogLevel.debug : LogLevel.error);
      if (!mounted) return;

      // Use the RevenueCat public SDK key for the active storefront.
      final apiKey = Platform.isAndroid
          ? AppConstants.revenueCatAndroidApiKey
          : AppConstants.revenueCatIosApiKey;

      if (apiKey.isEmpty) {
        debugPrint(
          'RevenueCatService: purchases are unavailable on this platform.',
        );
        state = state.copyWith(status: RCStatus.free);
        return;
      }

      final config = PurchasesConfiguration(apiKey);

      await Purchases.configure(config);
      if (!mounted) return;

      // Attach Firebase UID so purchases are linked to the user account
      final uid = _currentUid;
      if (uid != null) {
        await Purchases.logIn(uid);
      }

      if (!mounted || _currentUid != uid) return;
      _boundUid = uid;

      // Listen to real-time customer info updates
      Purchases.addCustomerInfoUpdateListener(_onCustomerInfoUpdated);

      // Fetch current entitlement status
      final info = await Purchases.getCustomerInfo();
      _onCustomerInfoUpdated(info);

      // Prefetch offerings so paywall shows instantly
      _fetchOfferings();
    } catch (e) {
      debugPrint('RevenueCatService init error: $e');
      if (!mounted) return;
      state = state.copyWith(
        status: RCStatus.error,
        errorMessage: e.toString(),
      );
    }
  }

  void _onCustomerInfoUpdated(CustomerInfo info) {
    if (!mounted || _switchingIdentity || _boundUid != _currentUid) return;
    // Only the configured Pro entitlement unlocks paid features.
    final entitlement =
        info.entitlements.active[AppConstants.revenueCatEntitlement];
    state = RevenueCatState(
      status: entitlement?.isActive == true ? RCStatus.premium : RCStatus.free,
      activeProductId: entitlement?.isActive == true
          ? entitlement?.productIdentifier
          : null,
      expiresAt: entitlement?.expirationDate != null
          ? DateTime.tryParse(entitlement!.expirationDate!)
          : null,
      offerings: state.offerings,
    );
    if (_boundUid != null) {
      TrustedBackend().call('syncStoreAccess', {}).catchError((Object error) {
        debugPrint('Store badge verification deferred: $error');
        return <String, dynamic>{};
      });
    }
  }

  Future<void> _fetchOfferings() async {
    try {
      if (!await Purchases.isConfigured) return;
      final offerings = await Purchases.getOfferings();
      if (mounted) state = state.copyWith(offerings: offerings);
    } catch (e) {
      debugPrint('RevenueCatService: failed to fetch offerings: $e');
    }
  }

  // ── Public API ───────────────────────────────────────────────

  Future<void> retryAccessCheck() async {
    if (!mounted) return;
    final version = _identityVersion;
    state = state.copyWith(status: RCStatus.loading);
    try {
      if (!await Purchases.isConfigured) {
        await _initialize();
        return;
      }
      final info = await Purchases.getCustomerInfo();
      if (mounted && version == _identityVersion) _onCustomerInfoUpdated(info);
    } catch (e) {
      if (mounted && version == _identityVersion) {
        state = state.copyWith(
          status: RCStatus.error,
          errorMessage: e.toString(),
        );
      }
    }
  }

  /// Reload offerings on demand (e.g. when opening paywall or retrying connection).
  Future<void> reloadOfferings() async {
    await _fetchOfferings();
  }

  /// Whether the native in-app purchase SDK has been configured with an API key.
  Future<bool> get isConfigured => Purchases.isConfigured;

  /// Call this after the user signs in / changes accounts.
  Future<void> logIn(String uid) {
    final version = ++_identityVersion;
    _switchingIdentity = true;
    state = RevenueCatState(
      status: RCStatus.loading,
      offerings: state.offerings,
    );
    return _identityOperations = _identityOperations.then((_) async {
      try {
        await _initialization;
        if (!mounted || version != _identityVersion || _currentUid != uid) {
          return;
        }
        if (!supportsPurchases || !await Purchases.isConfigured) {
          state = RevenueCatState(
            status: supportsPurchases ? RCStatus.error : RCStatus.free,
            errorMessage: supportsPurchases
                ? 'Store billing is unavailable.'
                : null,
          );
          return;
        }
        final result = await Purchases.logIn(uid);
        if (!mounted || version != _identityVersion || _currentUid != uid) {
          return;
        }
        _boundUid = uid;
        _switchingIdentity = false;
        _onCustomerInfoUpdated(result.customerInfo);
        await _fetchOfferings();
      } catch (e) {
        if (mounted && version == _identityVersion) {
          state = RevenueCatState(
            status: RCStatus.error,
            errorMessage: 'Could not check this account’s subscription.',
          );
        }
      } finally {
        if (version == _identityVersion) _switchingIdentity = false;
      }
    });
  }

  Future<void> logOut() {
    final version = ++_identityVersion;
    _switchingIdentity = true;
    _boundUid = null;
    state = RevenueCatState(status: RCStatus.free, offerings: state.offerings);
    return _identityOperations = _identityOperations.then((_) async {
      try {
        await _initialization;
        if (await Purchases.isConfigured) await Purchases.logOut();
      } catch (e) {
        debugPrint('RevenueCatService.logOut error: $e');
      } finally {
        if (version == _identityVersion) _switchingIdentity = false;
      }
    });
  }

  /// Purchase a specific package from the current offering.
  ///
  /// Returns `true` on success, `false` if cancelled or failed.
  Future<bool> purchasePackage(Package package) async {
    final previous = state;
    final version = _identityVersion;
    try {
      if (!await Purchases.isConfigured) {
        state = state.copyWith(
          status: RCStatus.error,
          errorMessage: 'Store is not configured on this device.',
        );
        return false;
      }
      state = state.copyWith(status: RCStatus.loading);
      try {
        await FirebaseAnalytics.instance.logBeginCheckout(
          value: package.storeProduct.price,
          currency: package.storeProduct.currencyCode,
          items: [
            AnalyticsEventItem(
              itemId: package.storeProduct.identifier,
              itemName: package.packageType.name,
              price: package.storeProduct.price,
            ),
          ],
        );
      } catch (_) {}

      final result = await Purchases.purchase(PurchaseParams.package(package));
      if (!mounted || version != _identityVersion) return false;
      _onCustomerInfoUpdated(result.customerInfo);

      if (state.isPremium) {
        try {
          await FirebaseAnalytics.instance.logPurchase(
            value: package.storeProduct.price,
            currency: package.storeProduct.currencyCode,
            items: [
              AnalyticsEventItem(
                itemId: package.storeProduct.identifier,
                itemName: package.packageType.name,
                price: package.storeProduct.price,
              ),
            ],
          );
        } catch (_) {}
      }

      return state.isPremium;
    } on PlatformException catch (e) {
      if (!mounted || version != _identityVersion) return false;
      final errorCode = PurchasesErrorHelper.getErrorCode(e);
      if (errorCode == PurchasesErrorCode.purchaseCancelledError) {
        try {
          await FirebaseAnalytics.instance.logEvent(
            name: 'purchase_cancelled',
            parameters: {'item_id': package.storeProduct.identifier},
          );
        } catch (_) {}
        // User dismissed — restore previous status without noise
        if (mounted && version == _identityVersion) state = previous;
        return false;
      }
      if (errorCode == PurchasesErrorCode.paymentPendingError) {
        // Google Play accepted the purchase but it hasn't cleared yet (slow
        // payment method, bank/carrier verification, etc). This is NOT a
        // failure — retrying here just creates another pending charge.
        // Access arrives automatically via the customer-info listener once
        // the payment actually clears.
        try {
          await FirebaseAnalytics.instance.logEvent(
            name: 'purchase_pending',
            parameters: {'item_id': package.storeProduct.identifier},
          );
        } catch (_) {}
        if (mounted && version == _identityVersion) {
          state = state.copyWith(
            status: RCStatus.pending,
            errorMessage:
                'Your payment is processing — Pro unlocks automatically once it clears.',
          );
        }
        return false;
      }
      try {
        await FirebaseAnalytics.instance.logEvent(
          name: 'purchase_failed',
          parameters: {
            'item_id': package.storeProduct.identifier,
            'error': e.message ?? e.toString(),
          },
        );
      } catch (_) {}
      state = state.copyWith(
        status: RCStatus.error,
        errorMessage: 'Purchase failed: ${e.message ?? e.toString()}',
      );
      return false;
    } catch (e) {
      if (!mounted || version != _identityVersion) return false;
      try {
        await FirebaseAnalytics.instance.logEvent(
          name: 'purchase_failed',
          parameters: {
            'item_id': package.storeProduct.identifier,
            'error': e.toString(),
          },
        );
      } catch (_) {}
      state = state.copyWith(
        status: RCStatus.error,
        errorMessage: 'Purchase could not be completed',
      );
      return false;
    }
  }

  /// Restore previous purchases (required by app store guidelines).
  Future<bool> restorePurchases() async {
    final version = _identityVersion;
    try {
      if (!await Purchases.isConfigured) {
        state = state.copyWith(
          status: RCStatus.error,
          errorMessage: 'Store is unavailable on this device.',
        );
        return false;
      }
      state = state.copyWith(status: RCStatus.loading);
      final info = await Purchases.restorePurchases();
      if (!mounted || version != _identityVersion) return false;
      _onCustomerInfoUpdated(info);
      return state.isPremium;
    } catch (e) {
      debugPrint('RevenueCatService.restorePurchases error: $e');
      if (!mounted || version != _identityVersion) return false;
      state = state.copyWith(
        status: RCStatus.error,
        errorMessage: 'Could not restore purchases. Please try again.',
      );
      return false;
    }
  }

  /// Returns the monthly, yearly, and lifetime [Package]s from the current offering,
  /// or null if offerings haven't loaded yet.
  ({Package? monthly, Package? yearly, Package? lifetime})? get packages {
    final current = state.offerings?.current;
    if (current == null) return null;
    return (
      monthly: current.monthly,
      yearly: current.annual,
      lifetime:
          current.lifetime ??
          current.availablePackages
              .where(
                (p) =>
                    p.packageType == PackageType.lifetime ||
                    p.identifier.toLowerCase().contains('lifetime') ||
                    p.storeProduct.identifier.toLowerCase().contains(
                      'lifetime',
                    ) ||
                    p.storeProduct.identifier.contains(
                      'trippulse_premium_lifetime',
                    ) ||
                    p.storeProduct.identifier.contains(
                      'trippulse_pro_lifetime',
                    ),
              )
              .firstOrNull,
    );
  }

  @override
  void dispose() {
    try {
      Purchases.removeCustomerInfoUpdateListener(_onCustomerInfoUpdated);
    } catch (_) {}
    super.dispose();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Providers
// ─────────────────────────────────────────────────────────────────────────────

final revenueCatServiceProvider =
    StateNotifierProvider<RevenueCatService, RevenueCatState>((ref) {
      return RevenueCatService();
    });

/// Convenience provider — true if user has an active entitlement.
final isRevenueCatPremiumProvider = Provider<bool>((ref) {
  return ref.watch(revenueCatServiceProvider).isPremium;
});

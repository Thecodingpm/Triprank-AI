import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';

/// Temporary QA switch. Must stay false in any real release build.
const bool kUnlockAllFeaturesForTesting = false;

class PremiumState {
  final bool isPremium;
  final Set<PremiumFeature> unlockedFeatures;
  final bool isLoading;

  const PremiumState({
    this.isPremium = false,
    this.unlockedFeatures = const {},
    this.isLoading = false,
  });

  bool hasFeature(PremiumFeature feature) => isPremium;

  PremiumState copyWith({
    bool? isPremium,
    Set<PremiumFeature>? unlockedFeatures,
    bool? isLoading,
  }) {
    return PremiumState(
      isPremium: isPremium ?? this.isPremium,
      unlockedFeatures: unlockedFeatures ?? this.unlockedFeatures,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class PremiumService extends StateNotifier<PremiumState>
    with WidgetsBindingObserver {
  final Ref _ref;
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _grantSubscription;
  Timer? _expiryTimer;
  DateTime? _grantExpiresAt;
  bool? _debugOverride;
  String? _uid;

  PremiumService(this._ref)
    : super(
        PremiumState(
          isPremium: kUnlockAllFeaturesForTesting,
          unlockedFeatures: kUnlockAllFeaturesForTesting
              ? PremiumFeature.values.toSet()
              : const {},
        ),
      ) {
    WidgetsBinding.instance.addObserver(this);
    _ref.listen<RevenueCatState>(
      revenueCatServiceProvider,
      (_, next) => _recompute(),
    );
    _recompute();
    try {
      _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
        _onUser,
      );
    } catch (_) {
      // Firebase is unavailable in isolated widget tests.
    }
  }

  Future<void> _onUser(User? user) async {
    if (_uid == user?.uid) return;
    _uid = user?.uid;
    reset();
    await _grantSubscription?.cancel();
    _grantSubscription = null;
    final rc = _ref.read(revenueCatServiceProvider.notifier);
    if (user == null) {
      await rc.logOut();
      return;
    }
    final uid = user.uid;
    await rc.logIn(uid);
    if (!mounted || _uid != uid) return;
    _grantSubscription = FirebaseFirestore.instance
        .collection('premium_grants')
        .doc(uid)
        .snapshots()
        .listen(
          (doc) {
            if (!mounted || _uid != uid) return;
            final expiry = doc.data()?['expiresAt'];
            _grantExpiresAt = expiry is Timestamp ? expiry.toDate() : null;
            _recompute();
          },
          onError: (_) {
            if (!mounted || _uid != uid) return;
            _grantExpiresAt = null;
            _recompute();
          },
        );
  }

  void _recompute() {
    if (!mounted) return;
    _expiryTimer?.cancel();
    final rc = _ref.read(revenueCatServiceProvider);
    final now = DateTime.now();
    final grantActive =
        _grantExpiresAt != null && now.isBefore(_grantExpiresAt!);
    final storeActive =
        rc.isPremium && (rc.expiresAt == null || now.isBefore(rc.expiresAt!));
    final premium =
        kUnlockAllFeaturesForTesting ||
        (kDebugMode && _debugOverride != null
            ? _debugOverride!
            : storeActive || grantActive);
    state = PremiumState(
      isPremium: premium,
      unlockedFeatures: premium ? PremiumFeature.values.toSet() : const {},
      isLoading: !kUnlockAllFeaturesForTesting && rc.isLoading && !grantActive,
    );
    final expiries = [
      if (grantActive) _grantExpiresAt!,
      if (storeActive && rc.expiresAt != null) rc.expiresAt!,
    ]..sort();
    if (expiries.isNotEmpty) {
      _expiryTimer = Timer(expiries.first.difference(now), _recompute);
    }
  }

  void reset() {
    _expiryTimer?.cancel();
    _grantExpiresAt = null;
    _debugOverride = null;
    if (mounted) {
      state = PremiumState(
        isPremium: kUnlockAllFeaturesForTesting,
        unlockedFeatures: kUnlockAllFeaturesForTesting
            ? PremiumFeature.values.toSet()
            : const {},
      );
    }
  }

  Future<void> restoreFromFirestore() async {
    final uid = _uid;
    if (uid == null) {
      _recompute();
      return;
    }
    try {
      // Old client-written users.isPremium / expiry fields are deliberately ignored.
      final doc = await FirebaseFirestore.instance
          .collection('premium_grants')
          .doc(uid)
          .get();
      if (!mounted || _uid != uid) return;
      final expiry = doc.data()?['expiresAt'];
      _grantExpiresAt = expiry is Timestamp ? expiry.toDate() : null;
    } catch (_) {
      if (!mounted || _uid != uid) return;
      _grantExpiresAt = null;
    }
    _recompute();
  }

  void togglePremium() {
    if (!kDebugMode) return;
    _debugOverride = !state.isPremium;
    _recompute();
  }

  Future<void> setDeveloperPremium(bool enable) async {
    if (!kDebugMode) return;
    // In-memory debug access never writes server grants or persistent overrides.
    _debugOverride = enable;
    _recompute();
  }

  Future<int> redeemCodeFromFirestore(String code) async {
    if (code.trim().isEmpty) return 0;
    try {
      final result = await _ref.read(trustedBackendProvider).call(
        'redeemPromo',
        {'code': code},
      );
      await restoreFromFirestore();
      return (result['days'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Applies a creator referral code. Unlike [redeemCodeFromFirestore] this
  /// rethrows on failure (invalid code, already applied, self-referral,
  /// applied too late) so the caller can show the server's exact reason —
  /// a silent failure here would just look like the code "didn't work" with
  /// no explanation.
  Future<void> applyCreatorCode(String code) async {
    await _ref.read(trustedBackendProvider).call('applyCreatorCode', {
      'code': code,
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _recompute();
      unawaited(
        _ref.read(revenueCatServiceProvider.notifier).retryAccessCheck(),
      );
      unawaited(restoreFromFirestore());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _grantSubscription?.cancel();
    _expiryTimer?.cancel();
    super.dispose();
  }
}

final premiumServiceProvider =
    StateNotifierProvider<PremiumService, PremiumState>(
      (ref) => PremiumService(ref),
    );

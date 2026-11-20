import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/premium/play_subscription_snapshot.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';
import 'package:trip_pulse_ai/services/google_play/play_purchase_token_bridge.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';

/// Temporary QA switch. Never flip the literal here — enable only via
/// `--dart-define=UNLOCK_ALL_FEATURES_FOR_TESTING=true` on a local test
/// build, so the real App Store/Play Store build (built without that flag)
/// can never ship with it on by accident.
const bool kUnlockAllFeaturesForTesting = bool.fromEnvironment(
  'UNLOCK_ALL_FEATURES_FOR_TESTING',
);

/// Lets the hard paywalls be dismissed in a standalone release/profile build
/// built specifically for local testing (so it can launch untethered from
/// the home screen, unlike a debug build). False unless explicitly passed
/// at build time via `--dart-define=ALLOW_PAYWALL_TEST_DISMISS=true` — the
/// real App Store/Play Store build is never built with that flag, so this
/// is false in every shipped build.
const bool kPaywallTestDismissBuild = bool.fromEnvironment(
  'ALLOW_PAYWALL_TEST_DISMISS',
);

class PremiumState {
  final bool isPremium;
  final Set<PremiumFeature> unlockedFeatures;
  final bool isLoading;

  /// True when the server-verified Google Play record reports
  /// IN_GRACE_PERIOD or ON_HOLD — a real payment problem the user needs to
  /// fix in Google Play, not an app error.
  final bool billingIssue;

  /// The product id to deep-link into when [billingIssue] is true.
  final String? billingIssueProductId;

  const PremiumState({
    this.isPremium = false,
    this.unlockedFeatures = const {},
    this.isLoading = false,
    this.billingIssue = false,
    this.billingIssueProductId,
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
      billingIssue: billingIssue,
      billingIssueProductId: billingIssueProductId,
    );
  }
}

class PremiumService extends StateNotifier<PremiumState>
    with WidgetsBindingObserver {
  final Ref _ref;
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _grantSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _playSubscriptionListener;
  Timer? _expiryTimer;
  DateTime? _grantExpiresAt;
  PlaySubscriptionSnapshot? _playSnapshot;
  bool _verifyingPlaySubscription = false;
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
    _ref.listen<RevenueCatState>(revenueCatServiceProvider, (prev, next) {
      _recompute();
      if (next.isPremium && prev?.isPremium != true) {
        unawaited(_verifyPlaySubscriptionIfNeeded());
      }
    });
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
    await _playSubscriptionListener?.cancel();
    _playSubscriptionListener = null;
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
    // Server-verified Google Play state — see verifyAndPersistPlaySubscription
    // in functions/index.js. This is what _recompute trusts over the local
    // RevenueCat SDK cache once a record exists (Android only; absent on iOS).
    _playSubscriptionListener = FirebaseFirestore.instance
        .collection('play_subscriptions')
        .doc(uid)
        .snapshots()
        .listen(
          (doc) {
            if (!mounted || _uid != uid) return;
            _playSnapshot = PlaySubscriptionSnapshot.fromDoc(doc.data());
            _recompute();
          },
          onError: (_) {
            if (!mounted || _uid != uid) return;
            _playSnapshot = null;
            _recompute();
          },
        );
    unawaited(_verifyPlaySubscriptionIfNeeded());
  }

  /// Reads the current Play purchase token straight from Android's Billing
  /// Library (RevenueCat's SDK never exposes it — see
  /// PlayPurchaseTokenBridge) and asks the backend to verify it against
  /// Google directly. Called on sign-in, app resume, and whenever the local
  /// RevenueCat entitlement changes, so play_subscriptions/{uid} stays fresh
  /// without the user doing anything. A no-op on iOS and a harmless no-op if
  /// there's currently no active Android subscription purchase to report.
  Future<void> _verifyPlaySubscriptionIfNeeded() async {
    if (_verifyingPlaySubscription) return;
    _verifyingPlaySubscription = true;
    try {
      final tokens =
          await PlayPurchaseTokenBridge.activeSubscriptionPurchaseTokens();
      for (final token in tokens) {
        try {
          await _ref.read(trustedBackendProvider).call(
            'verifyPlaySubscription',
            {'purchaseToken': token},
          );
        } catch (e) {
          debugPrint(
            'PremiumService: Play subscription verification deferred: $e',
          );
        }
      }
    } finally {
      _verifyingPlaySubscription = false;
    }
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
    // Once a server-verified Play record exists it is authoritative over the
    // local RevenueCat SDK cache — checked directly against Google, not
    // cached on-device. Before the first verification completes (e.g. right
    // after install, or on iOS where this collection never gets written)
    // there's no record yet, so this falls back to the local SDK state
    // rather than wrongly locking out a real subscriber.
    final play = _playSnapshot;
    final playVerifiedActive =
        play != null && play.state != PlaySubscriptionState.unknown
        ? play.hasAccess
        : null;
    final storeOrPlayActive = playVerifiedActive ?? storeActive;
    final premium =
        kUnlockAllFeaturesForTesting ||
        (kDebugMode && _debugOverride != null
            ? _debugOverride!
            : storeOrPlayActive || grantActive);
    state = PremiumState(
      isPremium: premium,
      unlockedFeatures: premium ? PremiumFeature.values.toSet() : const {},
      isLoading: !kUnlockAllFeaturesForTesting && rc.isLoading && !grantActive,
      billingIssue: play?.billingIssue ?? false,
      billingIssueProductId: play?.billingIssue == true
          ? play?.productId
          : null,
    );
    final expiries = [
      if (grantActive) _grantExpiresAt!,
      if (storeActive && rc.expiresAt != null) rc.expiresAt!,
      if (play?.expiresAt != null) play!.expiresAt!,
    ]..sort();
    if (expiries.isNotEmpty) {
      _expiryTimer = Timer(expiries.first.difference(now), _recompute);
    }
  }

  void reset() {
    _expiryTimer?.cancel();
    _grantExpiresAt = null;
    _playSnapshot = null;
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

  /// Test-only seam for exercising the Play-subscription merge logic in
  /// [_recompute] without a Firestore listener or the native bridge — see
  /// test/premium_play_subscription_test.dart.
  @visibleForTesting
  void applyPlaySubscriptionSnapshotForTesting(
    PlaySubscriptionSnapshot? snapshot,
  ) {
    _playSnapshot = snapshot;
    _recompute();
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
      unawaited(_verifyPlaySubscriptionIfNeeded());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _grantSubscription?.cancel();
    _playSubscriptionListener?.cancel();
    _expiryTimer?.cancel();
    super.dispose();
  }
}

final premiumServiceProvider =
    StateNotifierProvider<PremiumService, PremiumState>(
      (ref) => PremiumService(ref),
    );

import 'dart:async';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/features/driver_battle/models/driver_battle.dart';
import 'package:trip_pulse_ai/features/driver_battle/repository/driver_battle_repository.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

class DriverBattleState {
  final bool isLoading;
  final bool isCreating;
  final bool isJoining;
  final String? errorMessage;
  final List<DriverBattle> userBattles;
  final DriverBattle? activeBattle;
  final bool requiresProUpgrade;

  const DriverBattleState({
    this.isLoading = false,
    this.isCreating = false,
    this.isJoining = false,
    this.errorMessage,
    this.userBattles = const [],
    this.activeBattle,
    this.requiresProUpgrade = false,
  });

  DriverBattleState copyWith({
    bool? isLoading,
    bool? isCreating,
    bool? isJoining,
    String? errorMessage,
    List<DriverBattle>? userBattles,
    DriverBattle? activeBattle,
    bool? requiresProUpgrade,
  }) {
    return DriverBattleState(
      isLoading: isLoading ?? this.isLoading,
      isCreating: isCreating ?? this.isCreating,
      isJoining: isJoining ?? this.isJoining,
      errorMessage: errorMessage,
      userBattles: userBattles ?? this.userBattles,
      activeBattle: activeBattle ?? this.activeBattle,
      requiresProUpgrade: requiresProUpgrade ?? this.requiresProUpgrade,
    );
  }
}

class DriverBattleViewModel extends StateNotifier<DriverBattleState> {
  final DriverBattleRepository _repository;
  final UserProfileService _userProfileService;
  final Ref _ref;
  StreamSubscription<List<DriverBattle>>? _battlesSubscription;

  DriverBattleViewModel({
    required DriverBattleRepository repository,
    required UserProfileService userProfileService,
    required Ref ref,
  }) : _repository = repository,
       _userProfileService = userProfileService,
       _ref = ref,
       super(const DriverBattleState()) {
    _initUserBattles();
  }

  Future<void> _initUserBattles() async {
    try {
      final uid = await _userProfileService.ensureAuthenticated();
      if (!mounted) return;
      _battlesSubscription = _repository
          .streamUserBattles(uid)
          .listen(
            (battles) {
              if (!mounted) return;
              state = state.copyWith(userBattles: battles);
            },
            onError: (e) {
              // Stream errors should not disrupt UI state
            },
          );
    } catch (_) {}
  }

  @override
  void dispose() {
    _battlesSubscription?.cancel();
    super.dispose();
  }

  String _cleanErrorMessage(dynamic e) {
    final str = e.toString();
    if (str.contains('permission-denied')) {
      return 'Permission error connecting to battle server. Please try again.';
    }
    return str
        .replaceAll('Exception: ', '')
        .replaceAll('FirebaseException: ', '');
  }

  BattleParticipant _buildParticipantFromTrip({
    required String uid,
    required String displayName,
    String? avatarId,
    required Trip trip,
  }) {
    final a = trip.analytics;
    final score = a?.overallScore ?? 75.0;
    final smoothness = a?.smoothnessScore ?? 80.0;
    final topSpeed = a?.maxSpeedKmh ?? 65.0;
    final distance = a?.totalDistanceKm ?? 5.0;
    final braking = a?.harshBrakingCount ?? 0;
    final accel = a?.harshAccelerationCount ?? 0;
    final grade = a?.grade ?? 'B';

    return BattleParticipant(
      userId: uid,
      displayName: displayName,
      avatarId: avatarId,
      driverScore: score,
      smoothness: smoothness,
      topSpeedKmh: topSpeed,
      distanceKm: distance,
      harshBrakingCount: braking,
      harshAccelCount: accel,
      grade: grade,
      tripDate: trip.startTime,
    );
  }

  /// Create a new 1v1 battle challenge from a trip
  Future<DriverBattle?> createBattle(Trip trip) async {
    final uid = await _userProfileService.ensureAuthenticated();
    if (!mounted) return null;
    final isPro = _ref.read(premiumServiceProvider).isPremium;

    // Free users can create 1 battle for free; additional battles require Pro
    if (!isPro && state.userBattles.isNotEmpty) {
      if (!mounted) return null;
      state = state.copyWith(requiresProUpgrade: true);
      return null;
    }

    if (!mounted) return null;

    state = state.copyWith(
      isCreating: true,
      errorMessage: null,
      requiresProUpgrade: false,
    );

    try {
      final name = await _userProfileService.getDisplayName();
      final avatar = await _userProfileService.getAvatarId();

      final participant = _buildParticipantFromTrip(
        uid: uid,
        displayName: name,
        avatarId: avatar,
        trip: trip,
      );

      final battle = await _repository.createBattle(creator: participant);
      if (!mounted) return null;
      state = state.copyWith(isCreating: false, activeBattle: battle);
      return battle;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isCreating: false,
        errorMessage: _cleanErrorMessage(e),
      );
      return null;
    }
  }

  /// Join a battle using a 6-digit room code
  Future<DriverBattle?> joinBattle({
    required String code,
    required Trip trip,
  }) async {
    final uid = await _userProfileService.ensureAuthenticated();
    if (!mounted) return null;
    if (!mounted) return null;
    state = state.copyWith(isJoining: true, errorMessage: null);

    try {
      final name = await _userProfileService.getDisplayName();
      final avatar = await _userProfileService.getAvatarId();

      final participant = _buildParticipantFromTrip(
        uid: uid,
        displayName: name,
        avatarId: avatar,
        trip: trip,
      );

      final battle = await _repository.joinBattleByCode(
        code: code,
        opponent: participant,
      );

      if (!mounted) return null;

      state = state.copyWith(isJoining: false, activeBattle: battle);
      return battle;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isJoining: false,
        errorMessage: _cleanErrorMessage(e),
      );
      return null;
    }
  }

  void selectBattle(DriverBattle battle) {
    state = state.copyWith(activeBattle: battle);
  }

  void clearError() {
    state = state.copyWith(errorMessage: null, requiresProUpgrade: false);
  }
}

final driverBattleViewModelProvider =
    StateNotifierProvider<DriverBattleViewModel, DriverBattleState>((ref) {
      final repository = ref.watch(driverBattleRepositoryProvider);
      final userProfile = ref.watch(userProfileServiceProvider);

      ref.watch(tripRepositoryProvider);
      return DriverBattleViewModel(
        repository: repository,
        userProfileService: userProfile,
        ref: ref,
      );
    });

import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/features/driver_battle/models/live_battle_session.dart';
import 'package:trip_pulse_ai/features/driver_battle/repository/live_battle_repository.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

class LiveBattleState {
  final bool isLoading;
  final String? errorMessage;
  final LiveBattleSession? session;
  final int countdownRemaining; // 3, 2, 1, 0 (0 = Active GO)
  final bool isRacing;
  final double
  distanceLeadMeters; // positive if ahead of opponent, negative if behind
  final double speedDeltaKmh;
  final bool requiresProUpgrade;
  final int botMatchmakingCountdown; // e.g. 30s countdown
  final bool isMatchingWithBot;

  const LiveBattleState({
    this.isLoading = false,
    this.errorMessage,
    this.session,
    this.countdownRemaining = -1,
    this.isRacing = false,
    this.distanceLeadMeters = 0.0,
    this.speedDeltaKmh = 0.0,
    this.requiresProUpgrade = false,
    this.botMatchmakingCountdown = -1,
    this.isMatchingWithBot = false,
  });

  LiveBattleState copyWith({
    bool? isLoading,
    String? errorMessage,
    LiveBattleSession? session,
    int? countdownRemaining,
    bool? isRacing,
    double? distanceLeadMeters,
    double? speedDeltaKmh,
    bool? requiresProUpgrade,
    int? botMatchmakingCountdown,
    bool? isMatchingWithBot,
  }) {
    return LiveBattleState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      session: session ?? this.session,
      countdownRemaining: countdownRemaining ?? this.countdownRemaining,
      isRacing: isRacing ?? this.isRacing,
      distanceLeadMeters: distanceLeadMeters ?? this.distanceLeadMeters,
      speedDeltaKmh: speedDeltaKmh ?? this.speedDeltaKmh,
      requiresProUpgrade: requiresProUpgrade ?? this.requiresProUpgrade,
      botMatchmakingCountdown:
          botMatchmakingCountdown ?? this.botMatchmakingCountdown,
      isMatchingWithBot: isMatchingWithBot ?? this.isMatchingWithBot,
    );
  }
}

class LiveBattleViewModel extends StateNotifier<LiveBattleState> {
  final LiveBattleRepository _repository;
  final UserProfileService _userProfileService;
  final Ref _ref;

  StreamSubscription<LiveBattleSession?>? _sessionSubscription;
  Timer? _countdownTimer;
  Timer? _botMatchmakingTimer;
  Timer? _botSimTimer;
  DateTime? _raceStartTime;

  LiveBattleViewModel({
    required LiveBattleRepository repository,
    required UserProfileService userProfileService,
    required Ref ref,
  }) : _repository = repository,
       _userProfileService = userProfileService,
       _ref = ref,
       super(const LiveBattleState());

  @override
  void dispose() {
    _sessionSubscription?.cancel();
    _countdownTimer?.cancel();
    _botMatchmakingTimer?.cancel();
    _botSimTimer?.cancel();
    super.dispose();
  }

  String _cleanErrorMessage(dynamic e) {
    final str = e.toString();
    if (str.contains('permission-denied')) {
      return 'Permission error connecting to live server. Please try again.';
    }
    return str
        .replaceAll('Exception: ', '')
        .replaceAll('FirebaseException: ', '');
  }

  Future<LiveBattleSession?> createLiveRoom({
    required double targetDistanceMeters,
    bool isPrivate = false,
  }) async {
    final uid = await _userProfileService.ensureAuthenticated();
    if (!mounted) return null;
    final isPro = _ref.read(premiumServiceProvider).isPremium;

    if (!isPro) {
      // Pro/free status check
    }

    if (!mounted) return null;

    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final name = await _userProfileService.getDisplayName();
      final avatar = await _userProfileService.getAvatarId();

      final host = LiveDriverState(
        userId: uid,
        displayName: name,
        avatarId: avatar,
        isReady: false,
      );

      final session = await _repository.createLiveBattle(
        host: host,
        targetDistanceMeters: targetDistanceMeters,
        isPrivate: isPrivate,
      );

      if (!mounted) return null;

      state = state.copyWith(
        isLoading: false,
        session: session,
        botMatchmakingCountdown: isPrivate ? -1 : 30,
      );
      _listenToSession(session.id);

      if (!isPrivate) {
        _startBotMatchmakingTimer(session.id);

        // Broadcast invitation notification for public matches
        _ref
            .read(notificationServiceProvider)
            .showLiveRaceInvitation(
              hostName: name,
              roomCode: session.code,
              distanceMeters: targetDistanceMeters,
            );
      }

      return session;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isLoading: false,
        errorMessage: _cleanErrorMessage(e),
      );
      return null;
    }
  }

  Future<LiveBattleSession?> joinLiveRoom(String code) async {
    final uid = await _userProfileService.ensureAuthenticated();
    if (!mounted) return null;
    if (!mounted) return null;
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final name = await _userProfileService.getDisplayName();
      final avatar = await _userProfileService.getAvatarId();

      final opponent = LiveDriverState(
        userId: uid,
        displayName: name,
        avatarId: avatar,
        isReady: false,
      );

      final session = await _repository.joinLiveBattle(
        code: code,
        opponent: opponent,
      );

      if (!mounted) return null;

      state = state.copyWith(isLoading: false, session: session);
      _listenToSession(session.id);
      return session;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isLoading: false,
        errorMessage: _cleanErrorMessage(e),
      );
      return null;
    }
  }

  void _startBotMatchmakingTimer(String battleId) {
    _botMatchmakingTimer?.cancel();
    int secondsLeft = 30;
    _botMatchmakingTimer = Timer.periodic(const Duration(seconds: 1), (
      timer,
    ) async {
      secondsLeft--;
      if (state.session?.opponent != null ||
          state.session?.status != LiveBattleStatus.waiting) {
        timer.cancel();
        if (!mounted) return;
        state = state.copyWith(botMatchmakingCountdown: -1);
        return;
      }

      if (secondsLeft <= 0) {
        timer.cancel();
        if (!mounted) return;
        state = state.copyWith(botMatchmakingCountdown: 0);
        await matchWithBot();
      } else {
        if (!mounted) return;
        state = state.copyWith(botMatchmakingCountdown: secondsLeft);
      }
    });
  }

  /// Instantly match with an AI Rival bot
  Future<void> matchWithBot() async {
    final s = state.session;
    if (s == null || s.opponent != null) return;

    _botMatchmakingTimer?.cancel();
    if (!mounted) return;
    state = state.copyWith(
      isMatchingWithBot: true,
      botMatchmakingCountdown: -1,
    );

    try {
      final updated = await _repository.joinBotToBattle(battleId: s.id);
      if (!mounted) return;
      state = state.copyWith(session: updated, isMatchingWithBot: false);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isMatchingWithBot: false,
        errorMessage: _cleanErrorMessage(e),
      );
    }
  }

  void _listenToSession(String battleId) {
    _sessionSubscription?.cancel();
    _sessionSubscription = _repository.streamLiveBattle(battleId).listen((
      session,
    ) {
      if (session == null) return;

      final currentUid = _userProfileService.currentUserId;
      final isHost = session.host.userId == currentUid;
      final myDriver = isHost ? session.host : session.opponent;
      final otherDriver = isHost ? session.opponent : session.host;

      double lead = 0.0;
      double speedDelta = 0.0;
      if (myDriver != null && otherDriver != null) {
        lead = myDriver.distanceMeters - otherDriver.distanceMeters;
        speedDelta = myDriver.currentSpeedKmh - otherDriver.currentSpeedKmh;
      }

      if (session.opponent != null) {
        _botMatchmakingTimer?.cancel();
      }

      if (!mounted) return;

      state = state.copyWith(
        session: session,
        distanceLeadMeters: lead,
        speedDeltaKmh: speedDelta,
        botMatchmakingCountdown: session.opponent != null
            ? -1
            : state.botMatchmakingCountdown,
      );

      // Handle synchronized countdown
      if (session.status == LiveBattleStatus.countdown &&
          session.countdownStartTime != null) {
        _startCountdownClock(session.countdownStartTime!);
      }
    });
  }

  void _startCountdownClock(DateTime targetTime) {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(milliseconds: 100), (
      timer,
    ) {
      final now = DateTime.now();
      final diff = targetTime.difference(now).inMilliseconds;

      if (diff <= 0) {
        timer.cancel();
        _raceStartTime = DateTime.now();
        if (!mounted) return;
        state = state.copyWith(countdownRemaining: 0, isRacing: true);

        // If opponent is an AI bot, start simulated live driving telemetry!
        final s = state.session;
        if (s != null &&
            s.opponent != null &&
            s.opponent!.userId.startsWith('ai_bot_')) {
          _startBotTelemetrySimulation(s.id, s.targetDistanceMeters);
        }
      } else {
        final sec = (diff / 1000).ceil();
        if (!mounted) return;
        state = state.copyWith(countdownRemaining: sec, isRacing: false);
      }
    });
  }

  void _startBotTelemetrySimulation(String battleId, double targetDistance) {
    // The backend advances the ghost on each human telemetry packet.
    _botSimTimer?.cancel();
  }

  Future<void> toggleReady(bool isReady) async {
    final s = state.session;
    final uid = _userProfileService.currentUserId;
    if (s == null || uid == null) return;

    final isHost = s.host.userId == uid;
    await _repository.toggleReady(
      battleId: s.id,
      isHost: isHost,
      isReady: isReady,
    );
  }

  Future<void> sendTelemetry({
    required double speedKmh,
    required double distanceMeters,
    required double score,
    double? lat,
    double? lng,
  }) async {
    final s = state.session;
    final uid = _userProfileService.currentUserId;
    if (s == null || uid == null || !state.isRacing) return;

    final isHost = s.host.userId == uid;
    await _repository.pushTelemetry(
      battleId: s.id,
      isHost: isHost,
      speed: speedKmh,
      distance: distanceMeters,
      score: score,
      lat: lat,
      lng: lng,
    );

    // Auto-finish if sprint distance reached!
    if (s.targetDistanceMeters > 0 &&
        distanceMeters >= s.targetDistanceMeters &&
        !s.isCompleted) {
      final elapsed = _raceStartTime != null
          ? DateTime.now().difference(_raceStartTime!).inMilliseconds
          : 10000;
      await finishRace(elapsed);
    }
  }

  Future<void> finishRace(int elapsedMs) async {
    final s = state.session;
    final uid = _userProfileService.currentUserId;
    if (s == null || uid == null) return;

    final isHost = s.host.userId == uid;
    await _repository.finishBattle(
      battleId: s.id,
      isHost: isHost,
      finishTimeMs: elapsedMs,
    );
    _botSimTimer?.cancel();
    if (!mounted) return;
    state = state.copyWith(isRacing: false);
  }

  Future<void> forfeitRace() async {
    final s = state.session;
    final uid = _userProfileService.currentUserId;
    if (s == null || uid == null) return;

    final isHost = s.host.userId == uid;
    await _repository.forfeitBattle(battleId: s.id, isHost: isHost);
    _botSimTimer?.cancel();
    if (!mounted) return;
    state = state.copyWith(isRacing: false);
  }

  Future<void> requestRematch() async {
    final s = state.session;
    if (s == null) return;

    _botSimTimer?.cancel();
    if (!mounted) return;
    state = state.copyWith(
      isRacing: false,
      countdownRemaining: 4,
      distanceLeadMeters: 0,
      speedDeltaKmh: 0,
    );

    await _repository.rematchBattle(s.id);
  }

  Future<void> cancelSession() async {
    final s = state.session;
    if (s != null) {
      await _repository.cancelBattle(s.id);
    }
    _sessionSubscription?.cancel();
    _countdownTimer?.cancel();
    _botMatchmakingTimer?.cancel();
    _botSimTimer?.cancel();
    if (!mounted) return;
    state = const LiveBattleState();
  }

  void clearError() {
    if (!mounted) return;
    state = state.copyWith(errorMessage: null, requiresProUpgrade: false);
  }
}

final liveBattleViewModelProvider =
    StateNotifierProvider<LiveBattleViewModel, LiveBattleState>((ref) {
      final repo = ref.watch(liveBattleRepositoryProvider);
      final userProfile = ref.watch(userProfileServiceProvider);

      ref.watch(tripRepositoryProvider);
      return LiveBattleViewModel(
        repository: repo,
        userProfileService: userProfile,
        ref: ref,
      );
    });

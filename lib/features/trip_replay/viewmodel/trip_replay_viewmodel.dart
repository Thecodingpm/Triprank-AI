import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/replay/trip_replay_engine.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

class TripReplayState {
  final bool isLoading;
  final Trip? trip;
  final ReplayFrame? currentFrame;
  final bool isPlaying;
  final bool isFinished;
  final ReplaySpeed speed;
  final List<DrivingEvent> activeEvents;
  final DrivingEvent? latestEvent; // most recently triggered
  final String? errorMessage;

  const TripReplayState({
    this.isLoading = true,
    this.trip,
    this.currentFrame,
    this.isPlaying = false,
    this.isFinished = false,
    this.speed = ReplaySpeed.x1,
    this.activeEvents = const [],
    this.latestEvent,
    this.errorMessage,
  });

  TripReplayState copyWith({
    bool? isLoading,
    Trip? trip,
    ReplayFrame? currentFrame,
    bool? isPlaying,
    bool? isFinished,
    ReplaySpeed? speed,
    List<DrivingEvent>? activeEvents,
    DrivingEvent? latestEvent,
    String? errorMessage,
  }) {
    return TripReplayState(
      isLoading: isLoading ?? this.isLoading,
      trip: trip ?? this.trip,
      currentFrame: currentFrame ?? this.currentFrame,
      isPlaying: isPlaying ?? this.isPlaying,
      isFinished: isFinished ?? this.isFinished,
      speed: speed ?? this.speed,
      activeEvents: activeEvents ?? this.activeEvents,
      latestEvent: latestEvent ?? this.latestEvent,
      errorMessage: errorMessage,
    );
  }
}

class TripReplayViewModel extends StateNotifier<TripReplayState> {
  final Ref _ref;
  TripReplayEngine? _engine;
  final List<StreamSubscription> _subs = [];

  TripReplayViewModel(this._ref) : super(const TripReplayState());

  TripReplayEngine? get engine => _engine;

  Future<void> loadTrip(String tripId) async {
    state = state.copyWith(isLoading: true);
    try {
      final repo = _ref.read(tripRepositoryProvider);
      final trip = await repo.getTripById(tripId);
      if (!mounted) return;
      if (trip == null || trip.route.length < 2) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: trip == null
              ? 'Trip not found'
              : 'Trip has insufficient GPS data for replay',
        );
        return;
      }

      _engine?.dispose();
      _engine = TripReplayEngine(trip);

      // Subscribe to engine streams
      for (var s in _subs) {
        s.cancel();
      }
      _subs.clear();

      _subs.add(
        _engine!.onFrame.listen((frame) {
          if (!mounted) return;
          state = state.copyWith(
            currentFrame: frame,
            isPlaying: _engine!.isPlaying,
            speed: _engine!.speed,
            activeEvents: _engine!.activeEvents,
          );
        }),
      );

      _subs.add(
        _engine!.onEventTriggered.listen((event) {
          if (!mounted) return;
          state = state.copyWith(latestEvent: event);
        }),
      );

      _subs.add(
        _engine!.onPlayStateChanged.listen((playing) {
          if (!mounted) return;
          state = state.copyWith(isPlaying: playing);
        }),
      );

      _subs.add(
        _engine!.onReplayFinished.listen((_) {
          if (!mounted) return;
          state = state.copyWith(isFinished: true);
        }),
      );

      // Emit initial frame
      final initialFrame = _engine!.frameAt(0);
      state = state.copyWith(
        isLoading: false,
        trip: trip,
        currentFrame: initialFrame,
        isPlaying: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  bool _wasPlayingBeforeScrub = false;

  void play() => _engine?.play();
  void pause() => _engine?.pause();
  void togglePlayPause() => _engine?.togglePlayPause();
  void startScrubbing() {
    if (_engine?.isPlaying == true) {
      _wasPlayingBeforeScrub = true;
      _engine?.pause();
    }
  }

  void endScrubbing() {
    if (_wasPlayingBeforeScrub) {
      _wasPlayingBeforeScrub = false;
      _engine?.play();
    }
  }

  void seekTo(double progress) {
    state = state.copyWith(isFinished: false);
    _engine?.seekTo(progress);
  }

  void setSpeed(ReplaySpeed speed) => _engine?.setSpeed(speed);
  void cycleSpeed() => _engine?.cycleSpeed();
  void reset() {
    state = state.copyWith(isFinished: false);
    _engine?.reset();
  }

  void skipToNextEvent() => _engine?.skipToNextEvent();
  void skipToPreviousEvent() => _engine?.skipToPreviousEvent();
  void dismissSummary() => state = state.copyWith(isFinished: false);

  @override
  void dispose() {
    for (var s in _subs) {
      s.cancel();
    }
    _engine?.dispose();
    super.dispose();
  }
}

final tripReplayProvider =
    StateNotifierProvider.autoDispose<TripReplayViewModel, TripReplayState>(
      (ref) => TripReplayViewModel(ref),
    );

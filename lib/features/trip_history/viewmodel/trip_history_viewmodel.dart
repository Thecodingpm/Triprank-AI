import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/ui/demo_trip/demo_trip_screen.dart';

class TripHistoryState {
  final List<Trip> trips;
  final bool isLoading;
  final bool hasMore;
  final String? error;

  const TripHistoryState({
    this.trips = const [],
    this.isLoading = false,
    this.hasMore = true,
    this.error,
  });

  TripHistoryState copyWith({
    List<Trip>? trips,
    bool? isLoading,
    bool? hasMore,
    String? error,
  }) {
    return TripHistoryState(
      trips: trips ?? this.trips,
      isLoading: isLoading ?? this.isLoading,
      hasMore: hasMore ?? this.hasMore,
      error: error,
    );
  }
}

class TripHistoryViewModel extends StateNotifier<TripHistoryState> {
  final Ref _ref;
  static const _pageSize = 20;
  int _offset = 0;

  TripHistoryViewModel(this._ref) : super(const TripHistoryState()) {
    loadTrips();
  }

  Future<void> loadTrips() async {
    if (!mounted) return;
    state = state.copyWith(isLoading: true);
    _offset = 0;

    if (_ref.read(demoTripEnabledProvider)) {
      final trips = createDemoTrips();
      if (!mounted) return;
      state = state.copyWith(trips: trips, isLoading: false, hasMore: false);
      _offset = trips.length;
      return;
    }

    try {
      final repo = _ref.read(tripRepositoryProvider);
      var trips = await repo.getAllTrips(
        limit: _pageSize,
        offset: 0,
        includeRoute: false,
      );

      // If local DB is empty but user might have cloud trips (e.g., app reinstalled)
      if (trips.isEmpty) {
        await repo.restoreTripsFromCloud();
        trips = await repo.getAllTrips(
          limit: _pageSize,
          offset: 0,
          includeRoute: false,
        );
      }

      if (!mounted) return;

      state = state.copyWith(
        trips: trips,
        isLoading: false,
        hasMore: trips.length >= _pageSize,
      );
      _offset = trips.length;
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore) return;
    if (!mounted) return;
    state = state.copyWith(isLoading: true);

    try {
      final repo = _ref.read(tripRepositoryProvider);
      final newTrips = await repo.getAllTrips(
        limit: _pageSize,
        offset: _offset,
        includeRoute: false,
      );
      if (!mounted) return;
      state = state.copyWith(
        trips: [...state.trips, ...newTrips],
        isLoading: false,
        hasMore: newTrips.length >= _pageSize,
      );
      _offset += newTrips.length;
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> deleteTrip(String tripId) async {
    if (!_ref.read(demoTripEnabledProvider)) {
      final repo = _ref.read(tripRepositoryProvider);
      await repo.deleteTrip(tripId);
    }
    if (!mounted) return;
    state = state.copyWith(
      trips: state.trips.where((t) => t.id != tripId).toList(),
    );
  }

  Future<void> refresh() => loadTrips();
}

final tripHistoryProvider =
    StateNotifierProvider<TripHistoryViewModel, TripHistoryState>((ref) {
      ref.watch(tripRepositoryProvider);
      ref.watch(demoTripEnabledProvider);
      return TripHistoryViewModel(ref);
    });

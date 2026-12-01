import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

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
        error: null,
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
    // Set loading immediately before any await to prevent concurrent calls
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
        error: null,
      );
      _offset += newTrips.length;
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> deleteTrip(String tripId) async {
    try {
      final repo = _ref.read(tripRepositoryProvider);
      await repo.deleteTrip(tripId);
    } catch (e) {
      if (mounted) {
        state = state.copyWith(error: 'Failed to delete trip: $e');
      }
      return;
    }
    if (!mounted) return;
    state = state.copyWith(
      trips: state.trips.where((t) => t.id != tripId).toList(),
      error: null,
    );
  }

  Future<void> refresh() => loadTrips();
}

final tripHistoryProvider =
    StateNotifierProvider<TripHistoryViewModel, TripHistoryState>((ref) {
      // Deliberately watched: the repository provider is rebuilt when the
      // signed-in account changes. Re-creating the view model here disposes
      // the old one, which is what stops a delayed response for account A
      // from writing its trips into account B's history.
      ref.watch(tripRepositoryProvider);
      final notifier = TripHistoryViewModel(ref);
      // Refresh history whenever a recording session ends (goes back to idle).
      // This ensures a newly saved trip appears immediately without pull-to-refresh.
      ref.listen(tripRecordingProvider.select((s) => s.status), (
        previous,
        next,
      ) {
        if (previous != RecordingState.idle && next == RecordingState.idle) {
          notifier.refresh();
        }
      });
      return notifier;
    });

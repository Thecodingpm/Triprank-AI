import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/ai/ai_driving_coach.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

class TripDetailsState {
  final Trip? trip;
  final List<CoachInsight> insights;
  final bool isLoading;

  const TripDetailsState({
    this.trip,
    this.insights = const [],
    this.isLoading = false,
  });
}

class TripDetailsViewModel extends StateNotifier<TripDetailsState> {
  final Ref _ref;
  final AiDrivingCoach _coach = AiDrivingCoach();

  TripDetailsViewModel(this._ref) : super(const TripDetailsState());

  Future<void> loadTrip(String tripId) async {
    if (!mounted) return;
    state = const TripDetailsState(isLoading: true);

    final repo = _ref.read(tripRepositoryProvider);
    final trip = await repo.getTripById(tripId);

    if (trip != null) {
      var updatedTrip = trip;

      // Fix legacy trips saved with overallScore == 0 while sub-scores were 100
      if (updatedTrip.analytics != null) {
        final a = updatedTrip.analytics!;
        if (a.overallScore == 0 && a.brakingScore == 100) {
          final computed =
              (a.brakingScore * 0.18 +
                      a.accelerationScore * 0.14 +
                      a.corneringScore * 0.14 +
                      a.smoothnessScore * 0.14 +
                      a.stabilityScore * 0.10 +
                      a.speedScore * 0.15 +
                      a.focusScore * 0.15)
                  .clamp(0.0, 100.0);
          final fixedAnalytics = a.copyWith(
            overallScore: computed > 0 ? computed : 100.0,
            grade: computed >= 95 ? 'A+' : 'A',
          );
          updatedTrip = updatedTrip.copyWith(analytics: fixedAnalytics);
        }
      }

      final insights = updatedTrip.analytics != null
          ? _coach.generateInsights(updatedTrip.analytics!, updatedTrip.events)
          : const <CoachInsight>[];

      if (!mounted) return;

      state = TripDetailsState(
        trip: updatedTrip,
        insights: insights,
        isLoading: false,
      );

      // Lazy geocode addresses if missing
      if (updatedTrip.startAddress == null && updatedTrip.route.isNotEmpty) {
        _geocodeAddresses(updatedTrip, repo);
      }
    } else {
      if (!mounted) return;
      state = const TripDetailsState(trip: null, isLoading: false);
    }
  }

  Future<void> _geocodeAddresses(Trip trip, dynamic repo) async {
    try {
      final start = trip.route.first;
      String? startAddr;
      String? endAddr;
      final startPlaces = await geocoding
          .placemarkFromCoordinates(start.latitude, start.longitude)
          .timeout(const Duration(seconds: 2));
      if (startPlaces.isNotEmpty) {
        final p = startPlaces.first;
        final parts = [
          p.street,
          p.subLocality ?? p.locality,
        ].where((s) => s != null && s.isNotEmpty).toList();
        startAddr = parts.isNotEmpty ? parts.join(', ') : p.name;
      }
      if (trip.route.length > 1) {
        final end = trip.route.last;
        final endPlaces = await geocoding
            .placemarkFromCoordinates(end.latitude, end.longitude)
            .timeout(const Duration(seconds: 2));
        if (endPlaces.isNotEmpty) {
          final p = endPlaces.first;
          final parts = [
            p.street,
            p.subLocality ?? p.locality,
          ].where((s) => s != null && s.isNotEmpty).toList();
          endAddr = parts.isNotEmpty ? parts.join(', ') : p.name;
        }
      }
      if (startAddr != null || endAddr != null) {
        final refreshed = trip.copyWith(
          startAddress: startAddr ?? trip.startAddress,
          endAddress: endAddr ?? trip.endAddress,
        );
        await repo.updateTrip(refreshed);
        if (state.trip?.id == trip.id) {
          if (!mounted) return;
          state = TripDetailsState(
            trip: refreshed,
            insights: state.insights,
            isLoading: false,
          );
        }
      }
    } catch (_) {}
  }

  Future<void> updateTripCategory(String category, [String? purpose]) async {
    final current = state.trip;
    if (current == null) return;

    final repo = _ref.read(tripRepositoryProvider);
    await repo.updateTripCategory(current.id, category, purpose);

    final updated = current.copyWith(category: category, purpose: purpose);

    if (!mounted) return;

    state = TripDetailsState(
      trip: updated,
      insights: state.insights,
      isLoading: false,
    );
  }
}

final tripDetailsProvider =
    StateNotifierProvider<TripDetailsViewModel, TripDetailsState>((ref) {
      ref.watch(tripRepositoryProvider);
      return TripDetailsViewModel(ref);
    });

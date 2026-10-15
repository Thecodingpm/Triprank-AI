import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/services/tax_mileage/tax_mileage_service.dart';

enum TaxCategoryFilter { all, business, personal }

class TaxMileageState {
  final List<Trip> trips;
  final List<Trip> filteredTrips;
  final TaxCategoryFilter filter;
  final int? selectedYear;
  final double ratePerMile;
  final String currencySymbol;
  final TaxSummary? summary;
  final bool isLoading;
  final String? error;

  const TaxMileageState({
    this.trips = const [],
    this.filteredTrips = const [],
    this.filter = TaxCategoryFilter.all,
    this.selectedYear,
    this.ratePerMile = 0.67,
    this.currencySymbol = '\$',
    this.summary,
    this.isLoading = false,
    this.error,
  });

  TaxMileageState copyWith({
    List<Trip>? trips,
    List<Trip>? filteredTrips,
    TaxCategoryFilter? filter,
    int? selectedYear,
    double? ratePerMile,
    String? currencySymbol,
    TaxSummary? summary,
    bool? isLoading,
    String? error,
  }) {
    return TaxMileageState(
      trips: trips ?? this.trips,
      filteredTrips: filteredTrips ?? this.filteredTrips,
      filter: filter ?? this.filter,
      selectedYear: selectedYear ?? this.selectedYear,
      ratePerMile: ratePerMile ?? this.ratePerMile,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      summary: summary ?? this.summary,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class TaxMileageViewModel extends StateNotifier<TaxMileageState> {
  final Ref _ref;

  TaxMileageViewModel(this._ref)
    : super(TaxMileageState(selectedYear: DateTime.now().year)) {
    loadData();
  }

  Future<void> loadData() async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final repo = _ref.read(tripRepositoryProvider);
      final rate = await TaxMileageService.getActiveRatePerMile();
      final currency = await TaxMileageService.getActiveCurrency();

      final allTrips = await repo.getAllTrips();

      // Filter by selected year if set
      final yearTrips = state.selectedYear != null
          ? allTrips
                .where((t) => t.startTime.year == state.selectedYear)
                .toList()
          : allTrips;

      final summary = TaxMileageService.computeSummary(
        yearTrips,
        ratePerMile: rate,
      );

      final filtered = _applyFilter(yearTrips, state.filter);

      state = state.copyWith(
        trips: yearTrips,
        filteredTrips: filtered,
        ratePerMile: rate,
        currencySymbol: currency,
        summary: summary,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'Failed to load tax mileage data: $e',
      );
    }
  }

  void setFilter(TaxCategoryFilter filter) {
    final filtered = _applyFilter(state.trips, filter);
    state = state.copyWith(filter: filter, filteredTrips: filtered);
  }

  void setYear(int? year) {
    state = state.copyWith(selectedYear: year);
    loadData();
  }

  Future<void> toggleCategory(Trip trip) async {
    final newCategory = trip.isBusiness ? 'personal' : 'business';
    final repo = _ref.read(tripRepositoryProvider);
    await repo.updateTripCategory(trip.id, newCategory, trip.purpose);

    // Refresh current list in place
    final updatedTrips = state.trips.map((t) {
      if (t.id == trip.id) {
        return t.copyWith(category: newCategory);
      }
      return t;
    }).toList();

    final summary = TaxMileageService.computeSummary(
      updatedTrips,
      ratePerMile: state.ratePerMile,
    );
    final filtered = _applyFilter(updatedTrips, state.filter);

    state = state.copyWith(
      trips: updatedTrips,
      filteredTrips: filtered,
      summary: summary,
    );
  }

  Future<void> updatePurpose(Trip trip, String purpose) async {
    final repo = _ref.read(tripRepositoryProvider);
    await repo.updateTripCategory(trip.id, 'business', purpose);

    final updatedTrips = state.trips.map((t) {
      if (t.id == trip.id) {
        return t.copyWith(category: 'business', purpose: purpose);
      }
      return t;
    }).toList();

    final summary = TaxMileageService.computeSummary(
      updatedTrips,
      ratePerMile: state.ratePerMile,
    );
    final filtered = _applyFilter(updatedTrips, state.filter);

    state = state.copyWith(
      trips: updatedTrips,
      filteredTrips: filtered,
      summary: summary,
    );
  }

  Future<void> updateRate(double newRate, String currency) async {
    await TaxMileageService.saveTaxSettings(
      ratePerMile: newRate,
      currency: currency,
    );
    state = state.copyWith(ratePerMile: newRate, currencySymbol: currency);
    loadData();
  }

  List<Trip> _applyFilter(List<Trip> list, TaxCategoryFilter filter) {
    switch (filter) {
      case TaxCategoryFilter.all:
        return list;
      case TaxCategoryFilter.business:
        return list.where((t) => t.isBusiness).toList();
      case TaxCategoryFilter.personal:
        return list.where((t) => !t.isBusiness).toList();
    }
  }
}

final taxMileageProvider =
    StateNotifierProvider<TaxMileageViewModel, TaxMileageState>((ref) {
      ref.watch(tripRepositoryProvider);
      return TaxMileageViewModel(ref);
    });

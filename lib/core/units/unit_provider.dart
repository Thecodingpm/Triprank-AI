import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum UnitSystem { metric, imperial }

class UnitState {
  final UnitSystem system;

  const UnitState({this.system = UnitSystem.metric});

  bool get isImperial => system == UnitSystem.imperial;
  bool get isMetric => system == UnitSystem.metric;

  /// Speed label in uppercase: 'MPH' or 'KM/H'
  String get speedLabel => isImperial ? 'MPH' : 'KM/H';

  /// Speed label in lowercase: 'mph' or 'km/h'
  String get speedLabelLower => isImperial ? 'mph' : 'km/h';

  /// Distance label in uppercase: 'MI' or 'KM'
  String get distanceLabel => isImperial ? 'MI' : 'KM';

  /// Distance label in lowercase: 'mi' or 'km'
  String get distanceLabelLower => isImperial ? 'mi' : 'km';

  /// Converts km/h to current unit (mph if imperial, km/h if metric)
  double speed(double speedKmh) {
    if (isImperial) return speedKmh * 0.621371;
    return speedKmh;
  }

  /// Converts km to current unit (miles if imperial, km if metric)
  double distance(double distanceKm) {
    if (isImperial) return distanceKm * 0.621371;
    return distanceKm;
  }

  /// Returns e.g. "65 MPH" or "105 KM/H"
  String formatSpeed(double speedKmh, {int decimals = 0}) {
    final val = speed(speedKmh);
    return '${val.toStringAsFixed(decimals)} $speedLabel';
  }

  /// Returns e.g. "65" or "105"
  String formatSpeedValue(double speedKmh, {int decimals = 0}) {
    return speed(speedKmh).toStringAsFixed(decimals);
  }

  /// Returns e.g. "12.4 mi" or "20.0 km"
  String formatDistance(double distanceKm, {int decimals = 1}) {
    final val = distance(distanceKm);
    return '${val.toStringAsFixed(decimals)} $distanceLabelLower';
  }

  /// Returns e.g. "12.4" or "20.0"
  String formatDistanceValue(double distanceKm, {int decimals = 1}) {
    return distance(distanceKm).toStringAsFixed(decimals);
  }

  UnitState copyWith({UnitSystem? system}) {
    return UnitState(system: system ?? this.system);
  }
}

class UnitNotifier extends StateNotifier<UnitState> {
  static const prefKey = 'settings_units';

  UnitNotifier() : super(const UnitState()) {
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getString(prefKey);
      if (val != null) {
        final isImp = val.toLowerCase() == 'imperial';
        state = UnitState(
          system: isImp ? UnitSystem.imperial : UnitSystem.metric,
        );
      }
    } catch (_) {}
  }

  Future<void> setUnit(UnitSystem system) async {
    state = UnitState(system: system);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefKey,
        system == UnitSystem.imperial ? 'Imperial' : 'Metric',
      );
    } catch (_) {}
  }

  Future<void> toggle() async {
    final newSys = state.isImperial ? UnitSystem.metric : UnitSystem.imperial;
    await setUnit(newSys);
  }
}

final unitProvider = StateNotifierProvider<UnitNotifier, UnitState>((ref) {
  return UnitNotifier();
});

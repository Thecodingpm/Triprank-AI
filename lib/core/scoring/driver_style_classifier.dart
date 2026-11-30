library;

/// Speed brackets and driver persona classifier for driving telemetry analysis.

enum DriverSpeedBracket {
  slow, // 0 - 25 mph (0 - 40.2 km/h)
  moderate, // 25 - 45 mph (40.2 - 72.4 km/h)
  fast, // 45 - 70 mph (72.4 - 112.7 km/h)
  veryFast, // 70+ mph (112.7+ km/h)
}

enum DriverStyle {
  speedDemon,
  nightOwl,
  earlyBird,
  weekendWarrior,
  roadTripper,
  commuter,
  dailyDriver,
  cruiser,
}

class DriverStyleClassifier {
  const DriverStyleClassifier._();

  static DriverSpeedBracket speedBucketForKmh(double speedKmh) {
    final mph = speedKmh / 1.60934;
    if (mph < 25.0) return DriverSpeedBracket.slow;
    if (mph < 45.0) return DriverSpeedBracket.moderate;
    if (mph < 70.0) return DriverSpeedBracket.fast;
    return DriverSpeedBracket.veryFast;
  }

  /// Classifies a single trip or aggregated driving profile into a [DriverStyle].
  static DriverStyle classifyTrip({
    required DateTime startTime,
    required double distanceKm,
    required double maxSpeedKmh,
    required double averageSpeedKmh,
  }) {
    final maxMph = maxSpeedKmh / 1.60934;
    final distanceMiles = distanceKm / 1.60934;
    final hour = startTime.hour;
    final isWeekend =
        startTime.weekday == DateTime.saturday ||
        startTime.weekday == DateTime.sunday;

    if (maxMph >= 85.0) return DriverStyle.speedDemon;
    if (distanceMiles >= 60.0) return DriverStyle.roadTripper;
    if (hour >= 22 || hour < 4) return DriverStyle.nightOwl;
    if (hour >= 4 && hour < 7) return DriverStyle.earlyBird;
    if (isWeekend && distanceMiles >= 15.0) return DriverStyle.weekendWarrior;
    if (!isWeekend &&
        ((hour >= 7 && hour <= 9) || (hour >= 16 && hour <= 19))) {
      return DriverStyle.commuter;
    }
    if (averageSpeedKmh >= 45.0) return DriverStyle.dailyDriver;
    return DriverStyle.cruiser;
  }
}

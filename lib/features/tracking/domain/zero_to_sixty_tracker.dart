/// Precision 0–60 MPH (and 0–100 km/h) launch timer.
///
/// Arms when the vehicle comes to a standstill (< 1 mph / 1.61 km/h), starts
/// timing as soon as it launches above 1 mph, and records the best run if it
/// reaches 60 mph (96.56 km/h) within the 25-second launch window.
class ZeroToSixtyRecord {
  const ZeroToSixtyRecord({required this.seconds, required this.recordedAt});

  final double seconds;
  final DateTime recordedAt;
}

class ZeroToSixtyTracker {
  static const double _armSpeedKmh = 1.61; // 1.0 mph
  static const double _target60MphKmh = 96.56; // 60.0 mph
  static const Duration _maxLaunchWindow = Duration(seconds: 25);

  DateTime? _launchStartTime;
  bool _isArmed = false;
  bool _isLaunchInProgress = false;
  ZeroToSixtyRecord? _bestRecord;

  ZeroToSixtyRecord? get bestRecord => _bestRecord;
  double? get bestSeconds => _bestRecord?.seconds;
  bool get isLaunchInProgress => _isLaunchInProgress;

  void reset() {
    _launchStartTime = null;
    _isArmed = false;
    _isLaunchInProgress = false;
    _bestRecord = null;
  }

  /// Evaluates a live GPS speed sample (in km/h) and timestamp.
  /// Returns the newly beaten [ZeroToSixtyRecord] if a new session best was set.
  ZeroToSixtyRecord? evaluate({
    required double speedKmh,
    required DateTime timestamp,
  }) {
    if (!speedKmh.isFinite || speedKmh < 0) return null;

    if (speedKmh < _armSpeedKmh) {
      // Standstill: armed and ready for launch.
      _isArmed = true;
      _isLaunchInProgress = false;
      _launchStartTime = timestamp;
      return null;
    }

    if (_isArmed && !_isLaunchInProgress) {
      // Vehicle just crossed above 1 mph from standstill -> launch starts!
      _isArmed = false;
      _isLaunchInProgress = true;
      _launchStartTime ??= timestamp;
    }

    if (_isLaunchInProgress && _launchStartTime != null) {
      final elapsed = timestamp.difference(_launchStartTime!);
      if (elapsed > _maxLaunchWindow || elapsed.isNegative) {
        _isLaunchInProgress = false;
        return null;
      }

      if (speedKmh >= _target60MphKmh) {
        _isLaunchInProgress = false;
        final seconds = elapsed.inMilliseconds / 1000.0;
        if (seconds > 0.5 &&
            (_bestRecord == null || seconds < _bestRecord!.seconds)) {
          _bestRecord = ZeroToSixtyRecord(
            seconds: seconds,
            recordedAt: timestamp,
          );
          return _bestRecord;
        }
      }
    }

    return null;
  }
}

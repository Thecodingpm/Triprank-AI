import 'package:equatable/equatable.dart';

/// Computed metrics for a completed or in-progress trip.
class TripMetrics extends Equatable {
  /// Total distance traveled in meters.
  final double tripDistanceMeters;

  /// Total trip duration.
  final Duration tripDuration;

  /// Average speed in m/s (excludes stationary time).
  final double averageSpeedMs;

  /// Maximum speed recorded in m/s.
  final double maxSpeedMs;

  /// Total altitude gained in meters.
  final double elevationGain;

  /// Total altitude lost in meters.
  final double elevationLoss;

  /// Number of recorded GPS points.
  final int pointCount;

  const TripMetrics({
    required this.tripDistanceMeters,
    required this.tripDuration,
    required this.averageSpeedMs,
    required this.maxSpeedMs,
    required this.elevationGain,
    required this.elevationLoss,
    required this.pointCount,
  });

  static const empty = TripMetrics(
    tripDistanceMeters: 0,
    tripDuration: Duration.zero,
    averageSpeedMs: 0,
    maxSpeedMs: 0,
    elevationGain: 0,
    elevationLoss: 0,
    pointCount: 0,
  );

  /// Distance in kilometers.
  double get tripDistanceKm => tripDistanceMeters / 1000;

  /// Average speed in km/h.
  double get averageSpeedKmh => averageSpeedMs * 3.6;

  /// Maximum speed in km/h.
  double get maxSpeedKmh => maxSpeedMs * 3.6;

  /// Duration formatted as "Xh Ym" or "Ym Zs".
  String get formattedDuration {
    final h = tripDuration.inHours;
    final m = tripDuration.inMinutes % 60;
    final s = tripDuration.inSeconds % 60;
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }

  TripMetrics copyWith({
    double? tripDistanceMeters,
    Duration? tripDuration,
    double? averageSpeedMs,
    double? maxSpeedMs,
    double? elevationGain,
    double? elevationLoss,
    int? pointCount,
  }) {
    return TripMetrics(
      tripDistanceMeters: tripDistanceMeters ?? this.tripDistanceMeters,
      tripDuration: tripDuration ?? this.tripDuration,
      averageSpeedMs: averageSpeedMs ?? this.averageSpeedMs,
      maxSpeedMs: maxSpeedMs ?? this.maxSpeedMs,
      elevationGain: elevationGain ?? this.elevationGain,
      elevationLoss: elevationLoss ?? this.elevationLoss,
      pointCount: pointCount ?? this.pointCount,
    );
  }

  Map<String, dynamic> toMap() => {
    'tripDistanceMeters': tripDistanceMeters,
    'tripDurationMs': tripDuration.inMilliseconds,
    'averageSpeedMs': averageSpeedMs,
    'maxSpeedMs': maxSpeedMs,
    'elevationGain': elevationGain,
    'elevationLoss': elevationLoss,
    'pointCount': pointCount,
  };

  factory TripMetrics.fromMap(Map<String, dynamic> map) => TripMetrics(
    tripDistanceMeters: (map['tripDistanceMeters'] as num).toDouble(),
    tripDuration: Duration(milliseconds: map['tripDurationMs'] as int),
    averageSpeedMs: (map['averageSpeedMs'] as num).toDouble(),
    maxSpeedMs: (map['maxSpeedMs'] as num).toDouble(),
    elevationGain: (map['elevationGain'] as num).toDouble(),
    elevationLoss: (map['elevationLoss'] as num).toDouble(),
    pointCount: map['pointCount'] as int,
  );

  @override
  List<Object?> get props => [
    tripDistanceMeters,
    tripDuration,
    averageSpeedMs,
    maxSpeedMs,
    elevationGain,
    elevationLoss,
    pointCount,
  ];
}

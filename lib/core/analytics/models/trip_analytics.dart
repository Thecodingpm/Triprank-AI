import 'package:equatable/equatable.dart';

class TripAnalytics extends Equatable {
  final double overallScore; // 0 - 100
  final double brakingScore;
  final double accelerationScore;
  final double corneringScore;
  final double speedScore;
  final double focusScore; // phone usage
  final double smoothnessScore;
  final double stabilityScore; // gyroscope-derived body stability

  final int harshBrakingCount;
  final int harshAccelerationCount;
  final int sharpTurnCount;
  final int suddenStopCount;
  final int highGForceCount;
  final int speedingCount;
  final int phoneUsageCount;

  final double maxSpeedKmh;
  final double avgSpeedKmh;
  final double totalDistanceKm;
  final Duration totalDuration;
  final double fuelEfficiencyEstimate; // L/100km estimate

  final String grade; // A+, A, B+, B, C, D, F

  const TripAnalytics({
    required this.overallScore,
    required this.brakingScore,
    required this.accelerationScore,
    required this.corneringScore,
    required this.speedScore,
    required this.focusScore,
    required this.smoothnessScore,
    required this.stabilityScore,
    required this.harshBrakingCount,
    required this.harshAccelerationCount,
    required this.sharpTurnCount,
    required this.suddenStopCount,
    required this.highGForceCount,
    required this.speedingCount,
    required this.phoneUsageCount,
    required this.maxSpeedKmh,
    required this.avgSpeedKmh,
    required this.totalDistanceKm,
    required this.totalDuration,
    required this.fuelEfficiencyEstimate,
    required this.grade,
  });

  static const empty = TripAnalytics(
    overallScore: 100,
    brakingScore: 100,
    accelerationScore: 100,
    corneringScore: 100,
    speedScore: 100,
    focusScore: 100,
    smoothnessScore: 100,
    stabilityScore: 100,
    harshBrakingCount: 0,
    harshAccelerationCount: 0,
    sharpTurnCount: 0,
    suddenStopCount: 0,
    highGForceCount: 0,
    speedingCount: 0,
    phoneUsageCount: 0,
    maxSpeedKmh: 0,
    avgSpeedKmh: 0,
    totalDistanceKm: 0,
    totalDuration: Duration.zero,
    fuelEfficiencyEstimate: 0,
    grade: 'A+',
  );

  Map<String, dynamic> toMap() => {
    'overallScore': overallScore,
    'brakingScore': brakingScore,
    'accelerationScore': accelerationScore,
    'corneringScore': corneringScore,
    'speedScore': speedScore,
    'focusScore': focusScore,
    'smoothnessScore': smoothnessScore,
    'stabilityScore': stabilityScore,
    'harshBrakingCount': harshBrakingCount,
    'harshAccelerationCount': harshAccelerationCount,
    'sharpTurnCount': sharpTurnCount,
    'suddenStopCount': suddenStopCount,
    'highGForceCount': highGForceCount,
    'speedingCount': speedingCount,
    'phoneUsageCount': phoneUsageCount,
    'maxSpeedKmh': maxSpeedKmh,
    'avgSpeedKmh': avgSpeedKmh,
    'totalDistanceKm': totalDistanceKm,
    'totalDurationMs': totalDuration.inMilliseconds,
    'fuelEfficiencyEstimate': fuelEfficiencyEstimate,
    'grade': grade,
  };

  factory TripAnalytics.fromMap(Map<String, dynamic> map) => TripAnalytics(
    overallScore: (map['overallScore'] as num).toDouble(),
    brakingScore: (map['brakingScore'] as num).toDouble(),
    accelerationScore: (map['accelerationScore'] as num).toDouble(),
    corneringScore: (map['corneringScore'] as num).toDouble(),
    speedScore: (map['speedScore'] as num).toDouble(),
    focusScore: (map['focusScore'] as num).toDouble(),
    smoothnessScore: (map['smoothnessScore'] as num).toDouble(),
    stabilityScore: (map['stabilityScore'] as num?)?.toDouble() ?? 100.0,
    harshBrakingCount: map['harshBrakingCount'] as int,
    harshAccelerationCount: map['harshAccelerationCount'] as int,
    sharpTurnCount: map['sharpTurnCount'] as int,
    suddenStopCount: (map['suddenStopCount'] as int?) ?? 0,
    highGForceCount: (map['highGForceCount'] as int?) ?? 0,
    speedingCount: map['speedingCount'] as int,
    phoneUsageCount: map['phoneUsageCount'] as int,
    maxSpeedKmh: (map['maxSpeedKmh'] as num).toDouble(),
    avgSpeedKmh: (map['avgSpeedKmh'] as num).toDouble(),
    totalDistanceKm: (map['totalDistanceKm'] as num).toDouble(),
    totalDuration: Duration(milliseconds: map['totalDurationMs'] as int),
    fuelEfficiencyEstimate: (map['fuelEfficiencyEstimate'] as num).toDouble(),
    grade: map['grade'] as String,
  );

  TripAnalytics copyWith({
    double? overallScore,
    double? brakingScore,
    double? accelerationScore,
    double? corneringScore,
    double? speedScore,
    double? focusScore,
    double? smoothnessScore,
    double? stabilityScore,
    int? harshBrakingCount,
    int? harshAccelerationCount,
    int? sharpTurnCount,
    int? suddenStopCount,
    int? highGForceCount,
    int? speedingCount,
    int? phoneUsageCount,
    double? maxSpeedKmh,
    double? avgSpeedKmh,
    double? totalDistanceKm,
    Duration? totalDuration,
    double? fuelEfficiencyEstimate,
    String? grade,
  }) {
    return TripAnalytics(
      overallScore: overallScore ?? this.overallScore,
      brakingScore: brakingScore ?? this.brakingScore,
      accelerationScore: accelerationScore ?? this.accelerationScore,
      corneringScore: corneringScore ?? this.corneringScore,
      speedScore: speedScore ?? this.speedScore,
      focusScore: focusScore ?? this.focusScore,
      smoothnessScore: smoothnessScore ?? this.smoothnessScore,
      stabilityScore: stabilityScore ?? this.stabilityScore,
      harshBrakingCount: harshBrakingCount ?? this.harshBrakingCount,
      harshAccelerationCount:
          harshAccelerationCount ?? this.harshAccelerationCount,
      sharpTurnCount: sharpTurnCount ?? this.sharpTurnCount,
      suddenStopCount: suddenStopCount ?? this.suddenStopCount,
      highGForceCount: highGForceCount ?? this.highGForceCount,
      speedingCount: speedingCount ?? this.speedingCount,
      phoneUsageCount: phoneUsageCount ?? this.phoneUsageCount,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      avgSpeedKmh: avgSpeedKmh ?? this.avgSpeedKmh,
      totalDistanceKm: totalDistanceKm ?? this.totalDistanceKm,
      totalDuration: totalDuration ?? this.totalDuration,
      fuelEfficiencyEstimate:
          fuelEfficiencyEstimate ?? this.fuelEfficiencyEstimate,
      grade: grade ?? this.grade,
    );
  }

  @override
  List<Object?> get props => [
    overallScore,
    brakingScore,
    accelerationScore,
    corneringScore,
    speedScore,
    focusScore,
    smoothnessScore,
    stabilityScore,
    harshBrakingCount,
    harshAccelerationCount,
    sharpTurnCount,
    suddenStopCount,
    highGForceCount,
    speedingCount,
    phoneUsageCount,
    maxSpeedKmh,
    avgSpeedKmh,
    totalDistanceKm,
    totalDuration,
    fuelEfficiencyEstimate,
    grade,
  ];
}

import 'package:equatable/equatable.dart';

class SensorData extends Equatable {
  final double accelerometerX;
  final double accelerometerY;
  final double accelerometerZ;
  final double gyroscopeX;
  final double gyroscopeY;
  final double gyroscopeZ;
  final DateTime timestamp;

  const SensorData({
    required this.accelerometerX,
    required this.accelerometerY,
    required this.accelerometerZ,
    required this.gyroscopeX,
    required this.gyroscopeY,
    required this.gyroscopeZ,
    required this.timestamp,
  });

  double get accelerometerMagnitude {
    final x = accelerometerX;
    final y = accelerometerY;
    final z = accelerometerZ;
    return _sqrt(x * x + y * y + z * z);
  }

  double get gyroscopeMagnitude {
    final x = gyroscopeX;
    final y = gyroscopeY;
    final z = gyroscopeZ;
    return _sqrt(x * x + y * y + z * z);
  }

  /// Orientation-adaptive forward/longitudinal acceleration (m/s²).
  /// Works whether phone is lying flat on seat/console (Y-axis) or
  /// mounted upright in a vent/windshield holder (Z-axis).
  double get forwardAcceleration {
    if (accelerometerZ.abs() > accelerometerY.abs() &&
        accelerometerZ.abs() > accelerometerX.abs()) {
      return -accelerometerZ;
    }
    return accelerometerY;
  }

  /// Orientation-adaptive lateral/turning acceleration (m/s²).
  double get lateralAcceleration {
    if (accelerometerX.abs() >= accelerometerZ.abs()) {
      return accelerometerX;
    }
    return accelerometerZ;
  }

  static double _sqrt(double value) {
    if (value < 0) return 0;
    double x = value;
    double y = 1;
    const e = 0.000001;
    while (x - y > e) {
      x = (x + y) / 2;
      y = value / x;
    }
    return x;
  }

  Map<String, dynamic> toMap() => {
    'accelerometerX': accelerometerX,
    'accelerometerY': accelerometerY,
    'accelerometerZ': accelerometerZ,
    'gyroscopeX': gyroscopeX,
    'gyroscopeY': gyroscopeY,
    'gyroscopeZ': gyroscopeZ,
    'timestamp': timestamp.millisecondsSinceEpoch,
  };

  factory SensorData.fromMap(Map<String, dynamic> map) => SensorData(
    accelerometerX: (map['accelerometerX'] as num).toDouble(),
    accelerometerY: (map['accelerometerY'] as num).toDouble(),
    accelerometerZ: (map['accelerometerZ'] as num).toDouble(),
    gyroscopeX: (map['gyroscopeX'] as num).toDouble(),
    gyroscopeY: (map['gyroscopeY'] as num).toDouble(),
    gyroscopeZ: (map['gyroscopeZ'] as num).toDouble(),
    timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
  );

  @override
  List<Object?> get props => [
    accelerometerX,
    accelerometerY,
    accelerometerZ,
    gyroscopeX,
    gyroscopeY,
    gyroscopeZ,
    timestamp,
  ];
}

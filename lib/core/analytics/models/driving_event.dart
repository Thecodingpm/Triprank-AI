import 'package:equatable/equatable.dart';

enum DrivingEventType {
  harshBraking,
  harshAcceleration,
  sharpTurn,
  suddenStop,
  highGForce,
  speeding,
  phoneUsage,
  smoothDriving,
  efficientRoute,
}

class DrivingEvent extends Equatable {
  final String id;
  final DrivingEventType type;
  final double latitude;
  final double longitude;
  final double intensity; // 0.0 - 1.0
  final DateTime timestamp;
  final String? description;

  const DrivingEvent({
    required this.id,
    required this.type,
    required this.latitude,
    required this.longitude,
    required this.intensity,
    required this.timestamp,
    this.description,
  });

  bool get isNegative =>
      type != DrivingEventType.smoothDriving &&
      type != DrivingEventType.efficientRoute;

  Map<String, dynamic> toMap() => {
    'id': id,
    'type': type.index,
    'latitude': latitude,
    'longitude': longitude,
    'intensity': intensity,
    'timestamp': timestamp.millisecondsSinceEpoch,
    'description': description,
  };

  factory DrivingEvent.fromMap(Map<String, dynamic> map) => DrivingEvent(
    id: map['id'] as String,
    type: DrivingEventType.values[map['type'] as int],
    latitude: (map['latitude'] as num).toDouble(),
    longitude: (map['longitude'] as num).toDouble(),
    intensity: (map['intensity'] as num).toDouble(),
    timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
    description: map['description'] as String?,
  );

  @override
  List<Object?> get props => [
    id,
    type,
    latitude,
    longitude,
    intensity,
    timestamp,
  ];
}

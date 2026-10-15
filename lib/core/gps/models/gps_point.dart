import 'package:equatable/equatable.dart';

class GpsPoint extends Equatable {
  final double latitude;
  final double longitude;
  final double altitude;
  final double speed; // m/s
  final double heading;
  final double accuracy;
  final DateTime timestamp;
  final bool persistToRoute;

  const GpsPoint({
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.speed,
    required this.heading,
    required this.accuracy,
    required this.timestamp,
    this.persistToRoute = true,
  });

  double get speedKmh => speed * 3.6;

  Map<String, dynamic> toMap() => {
    'latitude': latitude,
    'longitude': longitude,
    'altitude': altitude,
    'speed': speed,
    'heading': heading,
    'accuracy': accuracy,
    'timestamp': timestamp.millisecondsSinceEpoch,
    'persistToRoute': persistToRoute,
  };

  factory GpsPoint.fromMap(Map<String, dynamic> map) => GpsPoint(
    latitude: (map['latitude'] as num).toDouble(),
    longitude: (map['longitude'] as num).toDouble(),
    altitude: (map['altitude'] as num).toDouble(),
    speed: (map['speed'] as num).toDouble(),
    heading: (map['heading'] as num).toDouble(),
    accuracy: (map['accuracy'] as num).toDouble(),
    timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
    persistToRoute: (map['persistToRoute'] as bool?) ?? true,
  );

  @override
  List<Object?> get props => [
    latitude,
    longitude,
    altitude,
    speed,
    heading,
    accuracy,
    timestamp,
    persistToRoute,
  ];
}

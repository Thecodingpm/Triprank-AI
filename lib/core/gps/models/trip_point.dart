import 'package:equatable/equatable.dart';

/// A single recorded GPS point during a trip.
class TripPoint extends Equatable {
  final double latitude;
  final double longitude;
  final DateTime timestamp;
  final double speed; // m/s
  final double heading; // degrees 0-360
  final double altitude; // meters

  const TripPoint({
    required this.latitude,
    required this.longitude,
    required this.timestamp,
    required this.speed,
    required this.heading,
    required this.altitude,
  });

  double get speedKmh => speed * 3.6;

  Map<String, dynamic> toMap() => {
    'latitude': latitude,
    'longitude': longitude,
    'timestamp': timestamp.millisecondsSinceEpoch,
    'speed': speed,
    'heading': heading,
    'altitude': altitude,
  };

  factory TripPoint.fromMap(Map<String, dynamic> map) => TripPoint(
    latitude: (map['latitude'] as num).toDouble(),
    longitude: (map['longitude'] as num).toDouble(),
    timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
    speed: (map['speed'] as num).toDouble(),
    heading: (map['heading'] as num).toDouble(),
    altitude: (map['altitude'] as num).toDouble(),
  );

  @override
  List<Object?> get props => [
    latitude,
    longitude,
    timestamp,
    speed,
    heading,
    altitude,
  ];
}

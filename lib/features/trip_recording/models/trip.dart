import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/trips/data/route_codec.dart';

enum TripStatus { recording, paused, completed, discarded }

class Trip extends Equatable {
  final String id;
  final String? name;
  final DateTime startTime;
  final DateTime? endTime;
  final TripStatus status;
  final List<GpsPoint> route;
  final List<DrivingEvent> events;
  final TripAnalytics? analytics;
  final String? startAddress;
  final String? endAddress;
  final String category; // 'personal' or 'business'
  final String? purpose; // e.g. 'Client Meeting', 'Deliveries', 'Commute'
  final int routeCompressionVersion; // 1 = legacy JSON, 2 = compressed polyline
  final String? vehicleId; // Nullable future garage vehicle tag
  final String syncStatus; // 'LOCAL_SAVED', 'PENDING_SYNC', 'SYNCED', 'FAILED'
  final int schemaVersion; // 1 = legacy, 2 = V2 storage model
  final String startSource; // 'manual' | 'autoDetected'
  final String? driveTogetherSessionId;
  final String? notes;

  const Trip({
    required this.id,
    this.name,
    required this.startTime,
    this.endTime,
    required this.status,
    required this.route,
    required this.events,
    this.analytics,
    this.startAddress,
    this.endAddress,
    this.category = 'personal',
    this.purpose,
    this.routeCompressionVersion = 2,
    this.vehicleId,
    this.syncStatus = 'LOCAL_SAVED',
    this.schemaVersion = 2,
    this.startSource = 'manual',
    this.driveTogetherSessionId,
    this.notes,
  });

  bool get isBusiness => category.toLowerCase() == 'business';

  Trip copyWith({
    String? id,
    String? name,
    DateTime? startTime,
    DateTime? endTime,
    TripStatus? status,
    List<GpsPoint>? route,
    List<DrivingEvent>? events,
    TripAnalytics? analytics,
    String? startAddress,
    String? endAddress,
    String? category,
    String? purpose,
    int? routeCompressionVersion,
    String? vehicleId,
    String? syncStatus,
    int? schemaVersion,
    String? startSource,
    String? driveTogetherSessionId,
    String? notes,
  }) {
    return Trip(
      id: id ?? this.id,
      name: name ?? this.name,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      status: status ?? this.status,
      route: route ?? this.route,
      events: events ?? this.events,
      analytics: analytics ?? this.analytics,
      startAddress: startAddress ?? this.startAddress,
      endAddress: endAddress ?? this.endAddress,
      category: category ?? this.category,
      purpose: purpose ?? this.purpose,
      routeCompressionVersion:
          routeCompressionVersion ?? this.routeCompressionVersion,
      vehicleId: vehicleId ?? this.vehicleId,
      syncStatus: syncStatus ?? this.syncStatus,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      startSource: startSource ?? this.startSource,
      driveTogetherSessionId:
          driveTogetherSessionId ?? this.driveTogetherSessionId,
      notes: notes ?? this.notes,
    );
  }

  Duration get duration {
    final end = endTime ?? DateTime.now();
    return end.difference(startTime);
  }

  double get distanceKm => analytics?.totalDistanceKm ?? 0.0;

  /// Default map serialization for local SQLite persistence.
  Map<String, dynamic> toMap() => toLocalMap();

  /// SQLite representation: uses versioned compressed route encoding.
  Map<String, dynamic> toLocalMap() => {
    'id': id,
    'name': name,
    'startTime': startTime.millisecondsSinceEpoch,
    'endTime': endTime?.millisecondsSinceEpoch,
    'status': status.index,
    'route': RouteCodecRegistry.encode(route, version: routeCompressionVersion),
    'events': jsonEncode(events.map((e) => e.toMap()).toList()),
    'analytics': analytics != null ? jsonEncode(analytics!.toMap()) : null,
    'startAddress': startAddress,
    'endAddress': endAddress,
    'category': category,
    'purpose': purpose,
    'routeCompressionVersion': routeCompressionVersion,
    'vehicleId': vehicleId,
    'syncStatus': syncStatus,
    'schemaVersion': schemaVersion,
    'startSource': startSource,
    'driveTogetherSessionId': driveTogetherSessionId,
    'notes': notes,
  };

  /// Cloud representation: maintains 100% backward-compatibility with Firestore
  /// by encoding raw route points JSON until the cloud chunk is executed.
  Map<String, dynamic> toCloudMap() => {
    'id': id,
    'name': name,
    'startTime': startTime.millisecondsSinceEpoch,
    'endTime': endTime?.millisecondsSinceEpoch,
    'status': status.index,
    'route': jsonEncode(route.map((p) => p.toMap()).toList()),
    'events': jsonEncode(events.map((e) => e.toMap()).toList()),
    'analytics': analytics != null ? jsonEncode(analytics!.toMap()) : null,
    'startAddress': startAddress,
    'endAddress': endAddress,
    'category': category,
    'purpose': purpose,
    'routeCompressionVersion': routeCompressionVersion,
    'vehicleId': vehicleId,
    'syncStatus': syncStatus,
    'schemaVersion': schemaVersion,
    'startSource': startSource,
    'driveTogetherSessionId': driveTogetherSessionId,
  };

  factory Trip.fromMap(Map<String, dynamic> map, {bool includeRoute = true}) {
    final routeString = map['route'] as String? ?? '';
    final compressionVersion = map['routeCompressionVersion'] as int?;
    final eventsJson = map['events'] as String? ?? '[]';
    final analyticsJson = map['analytics'] as String?;

    return Trip(
      id: map['id'] as String,
      name: map['name'] as String?,
      startTime: DateTime.fromMillisecondsSinceEpoch(map['startTime'] as int),
      endTime: map['endTime'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['endTime'] as int)
          : null,
      status: TripStatus.values[map['status'] as int],
      route: includeRoute
          ? RouteCodecRegistry.decode(routeString, version: compressionVersion)
          : const [],
      events: (jsonDecode(eventsJson) as List)
          .map((e) => DrivingEvent.fromMap(e as Map<String, dynamic>))
          .toList(),
      analytics: analyticsJson != null
          ? TripAnalytics.fromMap(
              jsonDecode(analyticsJson) as Map<String, dynamic>,
            )
          : null,
      startAddress: map['startAddress'] as String?,
      endAddress: map['endAddress'] as String?,
      category: map['category'] as String? ?? 'personal',
      purpose: map['purpose'] as String?,
      routeCompressionVersion: compressionVersion ?? 1,
      vehicleId: map['vehicleId'] as String?,
      syncStatus: map['syncStatus'] as String? ?? 'LOCAL_SAVED',
      schemaVersion: map['schemaVersion'] as int? ?? 1,
      startSource: map['startSource'] as String? ?? 'manual',
      driveTogetherSessionId: map['driveTogetherSessionId'] as String?,
      notes: map['notes'] as String?,
    );
  }

  @override
  List<Object?> get props => [
    id,
    startTime,
    endTime,
    status,
    name,
    startAddress,
    endAddress,
    analytics,
    category,
    purpose,
    routeCompressionVersion,
    vehicleId,
    syncStatus,
    schemaVersion,
    startSource,
    driveTogetherSessionId,
    notes,
  ];
}

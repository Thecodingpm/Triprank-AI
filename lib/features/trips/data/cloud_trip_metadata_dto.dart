import 'dart:convert';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

/// Data Transfer Object representing lightweight trip metadata stored in Cloud Firestore.
///
/// Designed to decouple Firestore document sizes from route lengths.
/// Route coordinates are stored separately in Firebase Storage referenced by [routeStoragePath].
class CloudTripMetadataDto {
  final String id;
  final String userId;
  final String? vehicleId;
  final String? driveTogetherSessionId;
  final String? name;
  final DateTime startTime;
  final DateTime? endTime;
  final String status;
  final double distanceMeters;
  final int durationSeconds;
  final double averageSpeedKmh;
  final double topSpeedKmh;
  final double score;
  final int eventCount;
  final String category;
  final String? purpose;
  final String? startAddress;
  final String? endAddress;
  final String? routeStoragePath;
  final int routeFormatVersion;
  final int schemaVersion;
  final int syncVersion;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? eventsJson;
  final String? analyticsJson;

  /// Holds embedded route data only when reading a legacy V1 Firestore document.
  final String? legacyRoutePayload;

  const CloudTripMetadataDto({
    required this.id,
    required this.userId,
    this.vehicleId,
    this.driveTogetherSessionId,
    this.name,
    required this.startTime,
    this.endTime,
    this.status = 'completed',
    this.distanceMeters = 0.0,
    this.durationSeconds = 0,
    this.averageSpeedKmh = 0.0,
    this.topSpeedKmh = 0.0,
    this.score = 100.0,
    this.eventCount = 0,
    this.category = 'personal',
    this.purpose,
    this.startAddress,
    this.endAddress,
    this.routeStoragePath,
    this.routeFormatVersion = 2,
    this.schemaVersion = 2,
    this.syncVersion = 2,
    required this.createdAt,
    required this.updatedAt,
    this.eventsJson,
    this.analyticsJson,
    this.legacyRoutePayload,
  });

  /// Creates a [CloudTripMetadataDto] from a domain [Trip] and user ID.
  factory CloudTripMetadataDto.fromTrip({
    required Trip trip,
    required String userId,
    String? routeStoragePath,
    int syncVersion = 2,
  }) {
    final now = DateTime.now();
    final analytics = trip.analytics;
    final duration = trip.endTime != null
        ? trip.endTime!.difference(trip.startTime).inSeconds
        : (analytics?.totalDuration.inSeconds ?? 0);

    final distance = (analytics != null)
        ? (analytics.totalDistanceKm * 1000.0)
        : 0.0;

    return CloudTripMetadataDto(
      id: trip.id,
      userId: userId,
      vehicleId: trip.vehicleId,
      driveTogetherSessionId: trip.driveTogetherSessionId,
      name: trip.name,
      startTime: trip.startTime,
      endTime: trip.endTime,
      status: trip.status.name,
      distanceMeters: distance,
      durationSeconds: duration,
      averageSpeedKmh: analytics?.avgSpeedKmh ?? 0.0,
      topSpeedKmh: analytics?.maxSpeedKmh ?? 0.0,
      score: analytics?.overallScore ?? 100.0,
      eventCount: trip.events.length,
      category: trip.category,
      purpose: trip.purpose,
      startAddress: trip.startAddress,
      endAddress: trip.endAddress,
      routeStoragePath: routeStoragePath,
      routeFormatVersion: trip.routeCompressionVersion,
      schemaVersion: trip.schemaVersion,
      syncVersion: syncVersion,
      createdAt: trip.startTime,
      updatedAt: now,
      eventsJson: trip.events.isNotEmpty
          ? jsonEncode(trip.events.map((e) => e.toMap()).toList())
          : null,
      analyticsJson: analytics != null ? jsonEncode(analytics.toMap()) : null,
      legacyRoutePayload: null,
    );
  }

  /// Serializes metadata to Cloud Firestore Map.
  ///
  /// CRITICAL: Strictly excludes raw or full route point arrays to ensure
  /// the Firestore document remains well under 5-10 KB.
  Map<String, dynamic> toFirestore() {
    return {
      'id': id,
      'userId': userId,
      if (vehicleId != null) 'vehicleId': vehicleId,
      if (driveTogetherSessionId != null)
        'driveTogetherSessionId': driveTogetherSessionId,
      if (name != null) 'name': name,
      'startTime': startTime.millisecondsSinceEpoch,
      if (endTime != null) 'endTime': endTime!.millisecondsSinceEpoch,
      'status': status,
      'distanceMeters': distanceMeters,
      'durationSeconds': durationSeconds,
      'averageSpeedKmh': averageSpeedKmh,
      'topSpeedKmh': topSpeedKmh,
      'score': score,
      'eventCount': eventCount,
      'category': category,
      if (purpose != null) 'purpose': purpose,
      if (startAddress != null) 'startAddress': startAddress,
      if (endAddress != null) 'endAddress': endAddress,
      if (routeStoragePath != null) 'routeStoragePath': routeStoragePath,
      'routeFormatVersion': routeFormatVersion,
      'schemaVersion': schemaVersion,
      'syncVersion': syncVersion,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
      if (eventsJson != null) 'events': eventsJson,
      if (analyticsJson != null) 'analytics': analyticsJson,
    };
  }

  /// Deserializes a Firestore document into [CloudTripMetadataDto].
  ///
  /// Handles both:
  /// - V2 Cloud Trips: Contains [routeStoragePath] and no routePoints array.
  /// - Legacy V1 Cloud Trips: Contains embedded [routePoints] (as JSON string or list).
  factory CloudTripMetadataDto.fromFirestore(
    Map<String, dynamic> data,
    String docId,
  ) {
    DateTime parseDate(dynamic val, DateTime fallback) {
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is String) {
        final parsed = DateTime.tryParse(val);
        if (parsed != null) return parsed;
      }
      return fallback;
    }

    final id = data['id'] as String? ?? docId;
    final userId = data['userId'] as String? ?? '';
    final vehicleId = data['vehicleId'] as String?;
    final driveTogetherSessionId = data['driveTogetherSessionId'] as String?;
    final name = data['name'] as String?;

    final now = DateTime.now();
    final startTime = parseDate(data['startTime'], now);
    final endTime = data['endTime'] != null
        ? parseDate(data['endTime'], now)
        : null;

    final rawStatus = data['status'];
    final statusStr = rawStatus is String
        ? rawStatus
        : rawStatus is int &&
              rawStatus >= 0 &&
              rawStatus < TripStatus.values.length
        ? TripStatus.values[rawStatus].name
        : 'completed';
    final distanceMeters =
        (data['distanceMeters'] as num?)?.toDouble() ??
        (data['distance'] as num?)?.toDouble() ??
        0.0;
    final durationSeconds = (data['durationSeconds'] as num?)?.toInt() ?? 0;
    final averageSpeedKmh =
        (data['averageSpeedKmh'] as num?)?.toDouble() ??
        (data['averageSpeed'] as num?)?.toDouble() ??
        0.0;
    final topSpeedKmh =
        (data['topSpeedKmh'] as num?)?.toDouble() ??
        (data['topSpeed'] as num?)?.toDouble() ??
        0.0;
    final score = (data['score'] as num?)?.toDouble() ?? 100.0;
    final eventCount = (data['eventCount'] as num?)?.toInt() ?? 0;

    final category =
        data['category'] as String? ??
        data['tripType'] as String? ??
        'personal';
    final purpose =
        data['purpose'] as String? ?? data['businessPurpose'] as String?;
    final startAddress = data['startAddress'] as String?;
    final endAddress = data['endAddress'] as String?;

    final routeStoragePath = data['routeStoragePath'] as String?;
    final routeFormatVersion =
        (data['routeFormatVersion'] as num?)?.toInt() ??
        (routeStoragePath != null ? 2 : 1);
    final schemaVersion = (data['schemaVersion'] as num?)?.toInt() ?? 1;
    final syncVersion = (data['syncVersion'] as num?)?.toInt() ?? 1;

    final createdAt = parseDate(data['createdAt'], startTime);
    final updatedAt = parseDate(data['updatedAt'], now);

    final eventsJson = data['events'] is String
        ? data['events'] as String
        : (data['events'] != null ? jsonEncode(data['events']) : null);

    final analyticsJson = data['analytics'] is String
        ? data['analytics'] as String
        : (data['analytics'] != null ? jsonEncode(data['analytics']) : null);

    // Backward-compatibility: extract legacy embedded route points if present
    String? legacyRoute;
    if (routeStoragePath == null &&
        (data.containsKey('routePoints') || data.containsKey('route'))) {
      final raw = data['routePoints'] ?? data['route'];
      if (raw is String) {
        legacyRoute = raw;
      } else if (raw is List) {
        legacyRoute = jsonEncode(raw);
      }
    }

    return CloudTripMetadataDto(
      id: id,
      userId: userId,
      vehicleId: vehicleId,
      driveTogetherSessionId: driveTogetherSessionId,
      name: name,
      startTime: startTime,
      endTime: endTime,
      status: statusStr,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      averageSpeedKmh: averageSpeedKmh,
      topSpeedKmh: topSpeedKmh,
      score: score,
      eventCount: eventCount,
      category: category,
      purpose: purpose,
      startAddress: startAddress,
      endAddress: endAddress,
      routeStoragePath: routeStoragePath,
      routeFormatVersion: routeFormatVersion,
      schemaVersion: schemaVersion,
      syncVersion: syncVersion,
      createdAt: createdAt,
      updatedAt: updatedAt,
      eventsJson: eventsJson,
      analyticsJson: analyticsJson,
      legacyRoutePayload: legacyRoute,
    );
  }

  /// Converts this metadata DTO into a domain [Trip].
  ///
  /// [routePoints] may be supplied by the caller (e.g. downloaded lazily from
  /// Firebase Storage or decoded from [legacyRoutePayload]).
  Trip toDomainTrip({List<GpsPoint> routePoints = const []}) {
    TripStatus parsedStatus;
    try {
      parsedStatus = TripStatus.values.firstWhere(
        (s) => s.name.toLowerCase() == status.toLowerCase(),
        orElse: () => TripStatus.completed,
      );
    } catch (_) {
      parsedStatus = TripStatus.completed;
    }

    List<DrivingEvent> events = [];
    if (eventsJson != null && eventsJson!.isNotEmpty) {
      try {
        final decoded = jsonDecode(eventsJson!) as List<dynamic>;
        events = decoded
            .map((e) => DrivingEvent.fromMap(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    TripAnalytics? analytics;
    if (analyticsJson != null && analyticsJson!.isNotEmpty) {
      try {
        final decoded = jsonDecode(analyticsJson!) as Map<String, dynamic>;
        analytics = TripAnalytics.fromMap(decoded);
      } catch (_) {}
    }

    return Trip(
      id: id,
      name: name,
      startTime: startTime,
      endTime: endTime,
      status: parsedStatus,
      route: routePoints,
      events: events,
      analytics: analytics,
      startAddress: startAddress,
      endAddress: endAddress,
      category: category,
      purpose: purpose,
      routeCompressionVersion: routeFormatVersion,
      vehicleId: vehicleId,
      driveTogetherSessionId: driveTogetherSessionId,
      syncStatus: 'SYNCED',
      schemaVersion: schemaVersion,
    );
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

const int maxDriveTogetherParticipants = 10;

enum DriveTogetherStatus { lobby, active, completed, cancelled }

enum DriveTogetherParticipantState {
  invited,
  joined,
  ready,
  driving,
  arrived,
  finished,
  left,
  declined,
}

/// Shared, optional destination for a Drive Together session.
class DriveTogetherDestination {
  final String name;
  final double latitude;
  final double longitude;
  final String? placeId;

  const DriveTogetherDestination({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.placeId,
  });

  static bool isValidCoordinate(double lat, double lon) {
    if (lat.isNaN || lon.isNaN) return false;
    if (lat < -90.0 || lat > 90.0) return false;
    if (lon < -180.0 || lon > 180.0) return false;
    return true;
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'latitude': latitude,
    'longitude': longitude,
    if (placeId != null && placeId!.trim().isNotEmpty) 'placeId': placeId!.trim(),
  };

  static DriveTogetherDestination? fromMap(dynamic data) {
    if (data is! Map) return null;
    final map = Map<String, dynamic>.from(data);
    final name = (map['name'] as String?)?.trim() ?? '';
    final lat = (map['latitude'] as num?)?.toDouble();
    final lon = (map['longitude'] as num?)?.toDouble();
    if (name.isEmpty || lat == null || lon == null) return null;
    if (!isValidCoordinate(lat, lon)) return null;
    return DriveTogetherDestination(
      name: name,
      latitude: lat,
      longitude: lon,
      placeId: (map['placeId'] as String?)?.trim(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DriveTogetherDestination &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          placeId == other.placeId;

  @override
  int get hashCode => Object.hash(name, latitude, longitude, placeId);
}

DateTime? _date(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  if (value is String) return DateTime.tryParse(value);
  return null;
}

T _enumByName<T extends Enum>(Iterable<T> values, dynamic value, T fallback) {
  final normalized = value?.toString().toLowerCase();
  return values.firstWhere(
    (candidate) => candidate.name.toLowerCase() == normalized,
    orElse: () => fallback,
  );
}

class DriveTogetherSession {
  final String id;
  final String hostUserId;
  final DriveTogetherStatus status;
  final List<String> participantIds;
  final bool allowLateJoin;
  final DriveTogetherDestination? destination;
  final DateTime? createdAt;
  final DateTime? startedAt;
  final DateTime? endedAt;

  const DriveTogetherSession({
    required this.id,
    required this.hostUserId,
    required this.status,
    required this.participantIds,
    required this.allowLateJoin,
    this.destination,
    this.createdAt,
    this.startedAt,
    this.endedAt,
  });

  bool get isRelevant =>
      status == DriveTogetherStatus.lobby ||
      status == DriveTogetherStatus.active;

  factory DriveTogetherSession.fromMap(
    Map<String, dynamic> data,
    String documentId,
  ) {
    return DriveTogetherSession(
      id: data['id'] as String? ?? documentId,
      hostUserId: data['hostUserId'] as String? ?? '',
      status: _enumByName(
        DriveTogetherStatus.values,
        data['status'],
        DriveTogetherStatus.cancelled,
      ),
      participantIds: (data['participantIds'] as List? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      allowLateJoin: data['allowLateJoin'] as bool? ?? true,
      destination: DriveTogetherDestination.fromMap(data['destination']),
      createdAt: _date(data['createdAt']),
      startedAt: _date(data['startedAt']),
      endedAt: _date(data['endedAt']),
    );
  }
}

class DriveTogetherTripSummary {
  final double distanceKm;
  final int durationSeconds;
  final double driverIndex; // 0 - 100 canonical score
  final double smoothnessScore; // 0 - 100
  final double averageSpeedKmh;
  final int hardBrakingCount;
  final int hardAccelerationCount;
  final int hardCornerCount;

  const DriveTogetherTripSummary({
    required this.distanceKm,
    required this.durationSeconds,
    required this.driverIndex,
    required this.smoothnessScore,
    required this.averageSpeedKmh,
    required this.hardBrakingCount,
    required this.hardAccelerationCount,
    required this.hardCornerCount,
  });

  Map<String, dynamic> toMap() => {
    'distanceKm': distanceKm,
    'durationSeconds': durationSeconds,
    'driverIndex': driverIndex,
    'smoothnessScore': smoothnessScore,
    'averageSpeedKmh': averageSpeedKmh,
    'hardBrakingCount': hardBrakingCount,
    'hardAccelerationCount': hardAccelerationCount,
    'hardCornerCount': hardCornerCount,
  };

  static DriveTogetherTripSummary? fromMap(dynamic data) {
    if (data is! Map) return null;
    final map = Map<String, dynamic>.from(data);
    return DriveTogetherTripSummary(
      distanceKm: (map['distanceKm'] as num?)?.toDouble() ?? 0.0,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      driverIndex: (map['driverIndex'] as num?)?.toDouble() ?? 0.0,
      smoothnessScore: (map['smoothnessScore'] as num?)?.toDouble() ?? 0.0,
      averageSpeedKmh: (map['averageSpeedKmh'] as num?)?.toDouble() ?? 0.0,
      hardBrakingCount: (map['hardBrakingCount'] as num?)?.toInt() ?? 0,
      hardAccelerationCount:
          (map['hardAccelerationCount'] as num?)?.toInt() ?? 0,
      hardCornerCount: (map['hardCornerCount'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DriveTogetherTripSummary &&
          runtimeType == other.runtimeType &&
          distanceKm == other.distanceKm &&
          durationSeconds == other.durationSeconds &&
          driverIndex == other.driverIndex &&
          smoothnessScore == other.smoothnessScore &&
          averageSpeedKmh == other.averageSpeedKmh &&
          hardBrakingCount == other.hardBrakingCount &&
          hardAccelerationCount == other.hardAccelerationCount &&
          hardCornerCount == other.hardCornerCount;

  @override
  int get hashCode => Object.hash(
    distanceKm,
    durationSeconds,
    driverIndex,
    smoothnessScore,
    averageSpeedKmh,
    hardBrakingCount,
    hardAccelerationCount,
    hardCornerCount,
  );
}

class DriveTogetherParticipant {
  final String userId;
  final DriveTogetherParticipantState state;
  final DateTime? invitedAt;
  final DateTime? joinedAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final DateTime? leftAt;
  final DateTime? arrivedAt;
  final String? tripId;
  final DriveTogetherTripSummary? summary;

  const DriveTogetherParticipant({
    required this.userId,
    required this.state,
    this.invitedAt,
    this.joinedAt,
    this.startedAt,
    this.finishedAt,
    this.leftAt,
    this.arrivedAt,
    this.tripId,
    this.summary,
  });

  bool get isGroupActive =>
      state == DriveTogetherParticipantState.joined ||
      state == DriveTogetherParticipantState.ready ||
      state == DriveTogetherParticipantState.driving ||
      state == DriveTogetherParticipantState.arrived;

  factory DriveTogetherParticipant.fromMap(Map<String, dynamic> data) {
    return DriveTogetherParticipant(
      userId: data['userId'] as String? ?? '',
      state: _enumByName(
        DriveTogetherParticipantState.values,
        data['state'],
        DriveTogetherParticipantState.invited,
      ),
      invitedAt: _date(data['invitedAt']),
      joinedAt: _date(data['joinedAt']),
      startedAt: _date(data['startedAt']),
      finishedAt: _date(data['finishedAt']),
      leftAt: _date(data['leftAt']),
      arrivedAt: _date(data['arrivedAt']),
      tripId: data['tripId'] as String?,
      summary: DriveTogetherTripSummary.fromMap(data['summary']),
    );
  }
}


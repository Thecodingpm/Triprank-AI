import 'package:equatable/equatable.dart';

enum BattleStatus { waiting, completed, expired }

class BattleParticipant extends Equatable {
  final String userId;
  final String displayName;
  final String? avatarId;
  final double driverScore;
  final double smoothness; // 0 - 100%
  final double topSpeedKmh;
  final double distanceKm;
  final int harshBrakingCount;
  final int harshAccelCount;
  final String grade;
  final String? carModel;
  final DateTime? tripDate;

  const BattleParticipant({
    required this.userId,
    required this.displayName,
    this.avatarId,
    required this.driverScore,
    required this.smoothness,
    required this.topSpeedKmh,
    required this.distanceKm,
    required this.harshBrakingCount,
    required this.harshAccelCount,
    required this.grade,
    this.carModel,
    this.tripDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'displayName': displayName,
      'avatarId': avatarId,
      'driverScore': driverScore,
      'smoothness': smoothness,
      'topSpeedKmh': topSpeedKmh,
      'distanceKm': distanceKm,
      'harshBrakingCount': harshBrakingCount,
      'harshAccelCount': harshAccelCount,
      'grade': grade,
      'carModel': carModel,
      'tripDate': tripDate?.toIso8601String(),
    };
  }

  factory BattleParticipant.fromMap(Map<String, dynamic> map) {
    return BattleParticipant(
      userId: map['userId'] as String? ?? '',
      displayName: map['displayName'] as String? ?? 'Driver',
      avatarId: map['avatarId'] as String?,
      driverScore: (map['driverScore'] as num?)?.toDouble() ?? 0.0,
      smoothness: (map['smoothness'] as num?)?.toDouble() ?? 0.0,
      topSpeedKmh: (map['topSpeedKmh'] as num?)?.toDouble() ?? 0.0,
      distanceKm: (map['distanceKm'] as num?)?.toDouble() ?? 0.0,
      harshBrakingCount: (map['harshBrakingCount'] as num?)?.toInt() ?? 0,
      harshAccelCount: (map['harshAccelCount'] as num?)?.toInt() ?? 0,
      grade: map['grade'] as String? ?? 'B',
      carModel: map['carModel'] as String?,
      tripDate: map['tripDate'] != null
          ? DateTime.tryParse(map['tripDate'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
    userId,
    displayName,
    avatarId,
    driverScore,
    smoothness,
    topSpeedKmh,
    distanceKm,
    harshBrakingCount,
    harshAccelCount,
    grade,
    carModel,
    tripDate,
  ];
}

class DriverBattle extends Equatable {
  final String id;
  final String code; // 6-digit room code, e.g. "TRIP88"
  final BattleParticipant creator;
  final BattleParticipant? opponent;
  final BattleStatus status;
  final String? winnerId;
  final DateTime createdAt;
  final DateTime? completedAt;

  const DriverBattle({
    required this.id,
    required this.code,
    required this.creator,
    this.opponent,
    required this.status,
    this.winnerId,
    required this.createdAt,
    this.completedAt,
  });

  bool get isCompleted => status == BattleStatus.completed && opponent != null;
  bool isWinner(String uid) => winnerId != null && winnerId == uid;
  bool get isTie => isCompleted && winnerId == null;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'code': code.toUpperCase(),
      'creator': creator.toMap(),
      'opponent': opponent?.toMap(),
      'status': status.name,
      'winnerId': winnerId,
      'createdAt': createdAt.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'participants': [creator.userId, if (opponent != null) opponent!.userId],
    };
  }

  factory DriverBattle.fromMap(Map<String, dynamic> map, String docId) {
    final statusStr = map['status'] as String? ?? 'waiting';
    final status = BattleStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => BattleStatus.waiting,
    );

    return DriverBattle(
      id: docId,
      code: (map['code'] as String? ?? '').toUpperCase(),
      creator: BattleParticipant.fromMap(
        Map<String, dynamic>.from(map['creator'] as Map? ?? {}),
      ),
      opponent: map['opponent'] != null
          ? BattleParticipant.fromMap(
              Map<String, dynamic>.from(map['opponent'] as Map),
            )
          : null,
      status: status,
      winnerId: map['winnerId'] as String?,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      completedAt: map['completedAt'] != null
          ? DateTime.tryParse(map['completedAt'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
    id,
    code,
    creator,
    opponent,
    status,
    winnerId,
    createdAt,
    completedAt,
  ];
}

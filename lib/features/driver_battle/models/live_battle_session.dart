import 'package:equatable/equatable.dart';

enum LiveBattleStatus {
  waiting,
  bothReady,
  countdown,
  active,
  completed,
  cancelled,
}

class LiveDriverState extends Equatable {
  final String userId;
  final String displayName;
  final String? avatarId;
  final bool isReady;
  final double currentSpeedKmh;
  final double distanceMeters;
  final double currentScore;
  final double? latitude;
  final double? longitude;
  final bool isFinished;
  final int? finishTimeMs;

  const LiveDriverState({
    required this.userId,
    required this.displayName,
    this.avatarId,
    this.isReady = false,
    this.currentSpeedKmh = 0.0,
    this.distanceMeters = 0.0,
    this.currentScore = 100.0,
    this.latitude,
    this.longitude,
    this.isFinished = false,
    this.finishTimeMs,
  });

  LiveDriverState copyWith({
    String? userId,
    String? displayName,
    String? avatarId,
    bool? isReady,
    double? currentSpeedKmh,
    double? distanceMeters,
    double? currentScore,
    double? latitude,
    double? longitude,
    bool? isFinished,
    int? finishTimeMs,
  }) {
    return LiveDriverState(
      userId: userId ?? this.userId,
      displayName: displayName ?? this.displayName,
      avatarId: avatarId ?? this.avatarId,
      isReady: isReady ?? this.isReady,
      currentSpeedKmh: currentSpeedKmh ?? this.currentSpeedKmh,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      currentScore: currentScore ?? this.currentScore,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isFinished: isFinished ?? this.isFinished,
      finishTimeMs: finishTimeMs ?? this.finishTimeMs,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'displayName': displayName,
      'avatarId': avatarId,
      'isReady': isReady,
      'currentSpeedKmh': currentSpeedKmh,
      'distanceMeters': distanceMeters,
      'currentScore': currentScore,
      'latitude': latitude,
      'longitude': longitude,
      'isFinished': isFinished,
      'finishTimeMs': finishTimeMs,
    };
  }

  factory LiveDriverState.fromMap(Map<String, dynamic> map) {
    return LiveDriverState(
      userId: map['userId'] as String? ?? '',
      displayName: map['displayName'] as String? ?? 'Driver',
      avatarId: map['avatarId'] as String?,
      isReady: map['isReady'] as bool? ?? false,
      currentSpeedKmh: (map['currentSpeedKmh'] as num?)?.toDouble() ?? 0.0,
      distanceMeters: (map['distanceMeters'] as num?)?.toDouble() ?? 0.0,
      currentScore: (map['currentScore'] as num?)?.toDouble() ?? 100.0,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      isFinished: map['isFinished'] as bool? ?? false,
      finishTimeMs: (map['finishTimeMs'] as num?)?.toInt(),
    );
  }

  @override
  List<Object?> get props => [
    userId,
    displayName,
    avatarId,
    isReady,
    currentSpeedKmh,
    distanceMeters,
    currentScore,
    latitude,
    longitude,
    isFinished,
    finishTimeMs,
  ];
}

class LiveBattleSession extends Equatable {
  final String id;
  final String code;
  final double
  targetDistanceMeters; // 400 (1/4 mi), 1000 (1 km), 0 (Open Cruise)
  final LiveBattleStatus status;
  final LiveDriverState host;
  final LiveDriverState? opponent;
  final DateTime? countdownStartTime;
  final String? winnerId;
  final DateTime createdAt;
  final DateTime? completedAt;
  final bool isPrivate;

  const LiveBattleSession({
    required this.id,
    required this.code,
    required this.targetDistanceMeters,
    required this.status,
    required this.host,
    this.opponent,
    this.countdownStartTime,
    this.winnerId,
    required this.createdAt,
    this.completedAt,
    this.isPrivate = false,
  });

  bool isHost(String uid) => host.userId == uid;
  bool isWinner(String uid) => winnerId != null && winnerId == uid;
  bool get isBothReady => host.isReady && (opponent?.isReady ?? false);
  bool get isCompleted => status == LiveBattleStatus.completed;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'code': code.toUpperCase(),
      'targetDistanceMeters': targetDistanceMeters,
      'status': status.name,
      'host': host.toMap(),
      'opponent': opponent?.toMap(),
      'countdownStartTime': countdownStartTime?.toIso8601String(),
      'winnerId': winnerId,
      'createdAt': createdAt.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'isPrivate': isPrivate,
      'participants': [host.userId, if (opponent != null) opponent!.userId],
    };
  }

  factory LiveBattleSession.fromMap(Map<String, dynamic> map, String docId) {
    final statusStr = map['status'] as String? ?? 'waiting';
    final status = LiveBattleStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => LiveBattleStatus.waiting,
    );

    return LiveBattleSession(
      id: docId,
      code: (map['code'] as String? ?? '').toUpperCase(),
      targetDistanceMeters:
          (map['targetDistanceMeters'] as num?)?.toDouble() ?? 1000.0,
      status: status,
      host: LiveDriverState.fromMap(
        Map<String, dynamic>.from(map['host'] as Map? ?? {}),
      ),
      opponent: map['opponent'] != null
          ? LiveDriverState.fromMap(
              Map<String, dynamic>.from(map['opponent'] as Map),
            )
          : null,
      countdownStartTime: map['countdownStartTime'] != null
          ? DateTime.tryParse(map['countdownStartTime'] as String)
          : null,
      winnerId: map['winnerId'] as String?,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      completedAt: map['completedAt'] != null
          ? DateTime.tryParse(map['completedAt'] as String)
          : null,
      isPrivate: map['isPrivate'] as bool? ?? false,
    );
  }

  @override
  List<Object?> get props => [
    id,
    code,
    targetDistanceMeters,
    status,
    host,
    opponent,
    countdownStartTime,
    winnerId,
    createdAt,
    completedAt,
    isPrivate,
  ];
}

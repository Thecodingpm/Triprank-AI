import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'package:trip_pulse_ai/core/gps/models/trip_point.dart';
import 'package:trip_pulse_ai/core/gps/models/trip_metrics.dart';

/// The lifecycle state of a trip session.
enum TripSessionStatus {
  /// Engine is monitoring GPS, waiting for speed threshold to trigger a trip.
  detecting,

  /// A trip is actively being recorded.
  active,

  /// Trip is paused by the user (e.g. a stop).
  paused,

  /// Trip is finishing — waiting for the idle timeout to confirm.
  ending,

  /// Trip has completed and metrics are finalized.
  completed,

  /// Trip was discarded (too short, cancelled, etc.).
  discarded,
}

/// A full trip session from detection through completion.
class TripSession extends Equatable {
  final String id;
  final TripSessionStatus status;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final List<TripPoint> routePath;
  final TripMetrics metrics;

  const TripSession({
    required this.id,
    required this.status,
    required this.createdAt,
    this.startedAt,
    this.endedAt,
    required this.routePath,
    required this.metrics,
  });

  /// Whether the session is still collecting data.
  bool get isLive =>
      status == TripSessionStatus.active || status == TripSessionStatus.ending;

  /// Wall-clock duration from start to now (or end).
  Duration get elapsed {
    if (startedAt == null) return Duration.zero;
    final end = endedAt ?? DateTime.now();
    return end.difference(startedAt!);
  }

  /// Start point of the route (if any).
  TripPoint? get startPoint => routePath.isNotEmpty ? routePath.first : null;

  /// Latest point of the route (if any).
  TripPoint? get lastPoint => routePath.isNotEmpty ? routePath.last : null;

  TripSession copyWith({
    String? id,
    TripSessionStatus? status,
    DateTime? createdAt,
    DateTime? startedAt,
    DateTime? endedAt,
    List<TripPoint>? routePath,
    TripMetrics? metrics,
  }) {
    return TripSession(
      id: id ?? this.id,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      routePath: routePath ?? this.routePath,
      metrics: metrics ?? this.metrics,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'status': status.index,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'startedAt': startedAt?.millisecondsSinceEpoch,
    'endedAt': endedAt?.millisecondsSinceEpoch,
    'routePath': jsonEncode(routePath.map((p) => p.toMap()).toList()),
    'metrics': jsonEncode(metrics.toMap()),
  };

  factory TripSession.fromMap(Map<String, dynamic> map) {
    final routeJson = map['routePath'] as String? ?? '[]';
    final metricsJson = map['metrics'] as String?;

    return TripSession(
      id: map['id'] as String,
      status: TripSessionStatus.values[map['status'] as int],
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
      startedAt: map['startedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['startedAt'] as int)
          : null,
      endedAt: map['endedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['endedAt'] as int)
          : null,
      routePath: (jsonDecode(routeJson) as List)
          .map((e) => TripPoint.fromMap(e as Map<String, dynamic>))
          .toList(),
      metrics: metricsJson != null
          ? TripMetrics.fromMap(jsonDecode(metricsJson) as Map<String, dynamic>)
          : TripMetrics.empty,
    );
  }

  @override
  List<Object?> get props => [
    id,
    status,
    createdAt,
    startedAt,
    endedAt,
    routePath,
    metrics,
  ];
}

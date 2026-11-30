import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';

/// Periodic active-trip crash recovery checkpointer.
/// Saves a lightweight snapshot of the in-progress trip every 15 seconds so
/// if the OS terminates the app in the background, the route and distance can
/// be recovered on next launch.
class ActiveTripCheckpoint {
  const ActiveTripCheckpoint({
    required this.tripId,
    required this.startTime,
    required this.startSource,
    required this.totalDistanceMeters,
    required this.routePoints,
    this.bestZeroToSixtySeconds,
  });

  final String tripId;
  final DateTime startTime;
  final String startSource;
  final double totalDistanceMeters;
  final List<GpsPoint> routePoints;
  final double? bestZeroToSixtySeconds;

  Map<String, dynamic> toJson() => {
    'tripId': tripId,
    'startTime': startTime.toIso8601String(),
    'startSource': startSource,
    'totalDistanceMeters': totalDistanceMeters,
    'bestZeroToSixtySeconds': bestZeroToSixtySeconds,
    'routePoints': routePoints.map((p) => p.toMap()).toList(),
  };

  factory ActiveTripCheckpoint.fromJson(Map<String, dynamic> json) {
    final rawPoints = (json['routePoints'] as List<dynamic>? ?? const []);
    return ActiveTripCheckpoint(
      tripId: json['tripId'] as String,
      startTime: DateTime.parse(json['startTime'] as String),
      startSource: (json['startSource'] as String?) ?? 'manual',
      totalDistanceMeters:
          (json['totalDistanceMeters'] as num?)?.toDouble() ?? 0.0,
      bestZeroToSixtySeconds: (json['bestZeroToSixtySeconds'] as num?)
          ?.toDouble(),
      routePoints: rawPoints
          .whereType<Map<String, dynamic>>()
          .map(GpsPoint.fromMap)
          .toList(),
    );
  }
}

class ActiveTripCheckpointService {
  static const String _storageKey = 'triprank_active_trip_checkpoint_v1';
  static const Duration saveInterval = Duration(seconds: 15);

  DateTime? _lastSavedAt;

  bool shouldSave(DateTime now) {
    if (_lastSavedAt == null) return true;
    return now.difference(_lastSavedAt!) >= saveInterval;
  }

  Future<void> saveCheckpoint(
    ActiveTripCheckpoint checkpoint, {
    bool force = false,
  }) async {
    final now = DateTime.now();
    if (!force && !shouldSave(now)) return;
    _lastSavedAt = now;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(checkpoint.toJson()));
    } catch (_) {
      // Non-fatal in headless tests or restricted storage environments.
    }
  }

  Future<ActiveTripCheckpoint?> loadCheckpoint() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return null;
      return ActiveTripCheckpoint.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clearCheckpoint() async {
    _lastSavedAt = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {}
  }
}

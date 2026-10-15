library;

/// Chunk 4 — Native Low-Power Drive Detection
///
/// Normalised domain model emitted by [NativeDriveActivityService].
/// This is a pure data class; it carries no platform-specific types.

enum DriveActivityType {
  /// The OS is confident the user is inside a vehicle.
  inVehicle,

  /// The user is no longer in a vehicle (on-foot / still / unknown).
  notInVehicle,

  /// Confidence below the threshold required to take action.
  uncertain,
}

class DriveActivityEvent {
  const DriveActivityEvent({
    required this.type,
    required this.confidence,
    required this.timestamp,
  });

  /// The type of activity the OS detected.
  final DriveActivityType type;

  /// Confidence percentage in the range [0, 100].
  final int confidence;

  /// Wall-clock time the event was generated (device local time).
  final DateTime timestamp;

  @override
  String toString() =>
      'DriveActivityEvent(type: $type, confidence: $confidence%, '
      'ts: ${timestamp.toIso8601String()})';

  // ---------------------------------------------------------------------------
  // Factory helpers – called from the MethodChannel / EventChannel bridge
  // ---------------------------------------------------------------------------

  /// Parse the raw map sent over an EventChannel from native code.
  ///
  /// Expected keys:
  ///   "type"       : String  – "inVehicle" | "notInVehicle" | "uncertain"
  ///   "confidence" : int     – 0-100
  ///   "timestamp"  : int     – epoch milliseconds (may be absent; defaults now)
  factory DriveActivityEvent.fromMap(Map<Object?, Object?> map) {
    final typeStr = map['type'] as String? ?? 'uncertain';
    final confidence = (map['confidence'] as num?)?.toInt() ?? 0;
    final epochMs = (map['timestamp'] as num?)?.toInt();

    return DriveActivityEvent(
      type: _parseType(typeStr),
      confidence: confidence.clamp(0, 100),
      timestamp: epochMs != null
          ? DateTime.fromMillisecondsSinceEpoch(epochMs)
          : DateTime.now(),
    );
  }

  static DriveActivityType _parseType(String raw) {
    switch (raw) {
      case 'inVehicle':
        return DriveActivityType.inVehicle;
      case 'notInVehicle':
        return DriveActivityType.notInVehicle;
      default:
        return DriveActivityType.uncertain;
    }
  }
}

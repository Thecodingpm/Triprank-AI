import 'dart:async';
import 'dart:math';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

/// Interpolated frame emitted during replay.
class ReplayFrame {
  final double latitude;
  final double longitude;
  final double heading;
  final double speedKmh;
  final double altitude;
  final double progress; // 0.0 → 1.0
  final Duration elapsed;
  final Duration totalDuration;
  final int segmentIndex; // index in the original route
  final double segmentFraction; // fraction within current segment

  const ReplayFrame({
    required this.latitude,
    required this.longitude,
    required this.heading,
    required this.speedKmh,
    required this.altitude,
    required this.progress,
    required this.elapsed,
    required this.totalDuration,
    required this.segmentIndex,
    required this.segmentFraction,
  });
}

enum ReplaySpeed { x0_5, x1, x2, x4, x8, x16 }

extension ReplaySpeedX on ReplaySpeed {
  double get multiplier {
    switch (this) {
      case ReplaySpeed.x0_5:
        return 0.5;
      case ReplaySpeed.x1:
        return 1.0;
      case ReplaySpeed.x2:
        return 2.0;
      case ReplaySpeed.x4:
        return 4.0;
      case ReplaySpeed.x8:
        return 8.0;
      case ReplaySpeed.x16:
        return 16.0;
    }
  }

  String get label {
    switch (this) {
      case ReplaySpeed.x0_5:
        return '0.5×';
      case ReplaySpeed.x1:
        return '1×';
      case ReplaySpeed.x2:
        return '2×';
      case ReplaySpeed.x4:
        return '4×';
      case ReplaySpeed.x8:
        return '8×';
      case ReplaySpeed.x16:
        return '16×';
    }
  }
}

/// Precomputed segment for fast scrubbing.
class _RouteSegment {
  final GpsPoint start;
  final GpsPoint end;
  final double startProgress; // cumulative progress (0.0 - 1.0)
  final double endProgress; // cumulative progress (0.0 - 1.0)
  final double distance; // meters
  final int startMs; // milliseconds from trip start
  final int endMs; // milliseconds from trip start
  final bool isGpsGap; // true if timestamp gap > 15s

  const _RouteSegment({
    required this.start,
    required this.end,
    required this.startProgress,
    required this.endProgress,
    required this.distance,
    this.startMs = 0,
    this.endMs = 0,
    this.isGpsGap = false,
  });
}

/// Core engine that drives trip replay animation.
///
/// Supports time-based interpolation when GPS timestamps are present,
/// and falls back smoothly to distance-based interpolation for legacy routes.
class TripReplayEngine {
  final Trip trip;
  final List<GpsPoint> _points;
  final List<DrivingEvent> _events;
  List<_RouteSegment> _segments = [];
  double _totalDistance = 0;
  bool _hasValidTimestamps = false;
  int _totalDurationMs = 0;

  // ── Playback state ──
  bool _isPlaying = false;
  bool _isDisposed = false;
  ReplaySpeed _speed = ReplaySpeed.x1;
  double _progress = 0.0; // 0.0 → 1.0
  Timer? _ticker;

  // ── Streams ──
  final _frameController = StreamController<ReplayFrame>.broadcast();
  final _eventController = StreamController<DrivingEvent>.broadcast();
  final _stateController = StreamController<bool>.broadcast(); // playing state
  final _finishedController = StreamController<void>.broadcast();

  Stream<ReplayFrame> get onFrame => _frameController.stream;
  Stream<DrivingEvent> get onEventTriggered => _eventController.stream;
  Stream<bool> get onPlayStateChanged => _stateController.stream;
  Stream<void> get onReplayFinished => _finishedController.stream;

  bool get isPlaying => _isPlaying;
  double get progress => _progress;
  ReplaySpeed get speed => _speed;
  double get totalDistanceMeters => _totalDistance;
  List<GpsPoint> get points => _points;
  List<DrivingEvent> get events => _events;
  Duration get totalDuration => Duration(
    milliseconds: _totalDurationMs > 0
        ? _totalDurationMs
        : trip.duration.inMilliseconds,
  );

  /// Set of event IDs already triggered during this playback pass.
  final Set<String> _triggeredEvents = {};

  TripReplayEngine(this.trip)
    : _points = trip.route,
      _events = List.of(trip.events) {
    _buildSegments();
  }

  // ── Segment precomputation ──────────────────────────

  void _buildSegments() {
    _segments = [];
    if (_points.length < 2) {
      _totalDistance = 0;
      _totalDurationMs = 0;
      return;
    }

    // Verify if route points contain valid non-zero timestamps
    final firstTs = _points.first.timestamp;
    final lastTs = _points.last.timestamp;
    final diffMs = lastTs.difference(firstTs).inMilliseconds;
    _hasValidTimestamps = diffMs > 1000 && !lastTs.isBefore(firstTs);

    // Use the actual GPS timestamp span when valid timestamps exist so the
    // final segment reaches endProgress == 1.0 simultaneously with the progress
    // bar (even when trip.duration includes trailing stationary/parked time).
    _totalDurationMs = _hasValidTimestamps
        ? diffMs
        : trip.duration.inMilliseconds;

    double cumulative = 0;
    final distances = <double>[];
    for (int i = 0; i < _points.length - 1; i++) {
      final d = _haversine(_points[i], _points[i + 1]);
      distances.add(d);
      cumulative += d;
    }
    _totalDistance = cumulative;

    if (_totalDistance == 0 && !_hasValidTimestamps) {
      _segments = [
        _RouteSegment(
          start: _points.first,
          end: _points.last,
          startProgress: 0,
          endProgress: 1,
          distance: 0,
        ),
      ];
      return;
    }

    if (_hasValidTimestamps && _totalDurationMs > 0) {
      // Time-based segmentation
      for (int i = 0; i < _points.length - 1; i++) {
        final startMs = _points[i].timestamp
            .difference(firstTs)
            .inMilliseconds
            .clamp(0, _totalDurationMs);
        final endMs = _points[i + 1].timestamp
            .difference(firstTs)
            .inMilliseconds
            .clamp(startMs, _totalDurationMs);
        final startProg = startMs / _totalDurationMs;
        final endProg = endMs / _totalDurationMs;
        final isGap = (endMs - startMs) > 15000; // >15s gap

        _segments.add(
          _RouteSegment(
            start: _points[i],
            end: _points[i + 1],
            startProgress: startProg,
            endProgress: endProg > startProg
                ? endProg
                : (startProg + 0.0001).clamp(0.0, 1.0),
            distance: distances[i],
            startMs: startMs,
            endMs: endMs,
            isGpsGap: isGap,
          ),
        );
      }
    } else {
      // Distance-based segmentation fallback
      double runningDist = 0;
      for (int i = 0; i < distances.length; i++) {
        final startProg = _totalDistance > 0
            ? (runningDist / _totalDistance)
            : 0.0;
        runningDist += distances[i];
        final endProg = _totalDistance > 0
            ? (runningDist / _totalDistance)
            : 1.0;
        _segments.add(
          _RouteSegment(
            start: _points[i],
            end: _points[i + 1],
            startProgress: startProg,
            endProgress: endProg,
            distance: distances[i],
          ),
        );
      }
    }
  }

  // ── Playback controls ──────────────────────────────

  void play() {
    if (_isDisposed || _points.length < 2) return;
    if (_progress >= 1.0) _progress = 0.0;
    _isPlaying = true;
    _stateController.add(true);
    _startTicker();
  }

  void pause() {
    _isPlaying = false;
    _ticker?.cancel();
    _ticker = null;
    _stateController.add(false);
  }

  void togglePlayPause() {
    _isPlaying ? pause() : play();
  }

  void seekTo(double progress) {
    _progress = progress.clamp(0.0, 1.0);
    _recomputeTriggeredEvents();
    _emitCurrentFrame();
  }

  void setSpeed(ReplaySpeed speed) {
    _speed = speed;
    if (_isPlaying) {
      _ticker?.cancel();
      _startTicker();
    }
  }

  void cycleSpeed() {
    const supportedSpeeds = [
      ReplaySpeed.x0_5,
      ReplaySpeed.x1,
      ReplaySpeed.x2,
      ReplaySpeed.x4,
    ];
    final idx = supportedSpeeds.indexOf(_speed);
    final next = idx >= 0 ? ((idx + 1) % supportedSpeeds.length) : 1;
    setSpeed(supportedSpeeds[next]);
  }

  void reset() {
    pause();
    _progress = 0.0;
    _triggeredEvents.clear();
    _emitCurrentFrame();
  }

  void dispose() {
    _isDisposed = true;
    _ticker?.cancel();
    _frameController.close();
    _eventController.close();
    _stateController.close();
    _finishedController.close();
  }

  // ── Ticker ──────────────────────────────────────────

  static const _tickInterval = Duration(milliseconds: 16); // ~60fps

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(_tickInterval, (_) => _tick());
  }

  void _tick() {
    if (!_isPlaying || _isDisposed) return;

    // How much progress per tick: entire trip plays in realtime × speed
    final totalMs = totalDuration.inMilliseconds;
    if (totalMs <= 0) {
      _progress = 1.0;
      pause();
      _emitCurrentFrame();
      return;
    }

    final tickMs = _tickInterval.inMilliseconds * _speed.multiplier;
    final delta = tickMs / totalMs;
    _progress = (_progress + delta).clamp(0.0, 1.0);

    _emitCurrentFrame();
    _checkEvents();

    if (_progress >= 1.0) {
      pause();
      if (!_finishedController.isClosed) {
        _finishedController.add(null);
      }
    }
  }

  // ── Frame emission ──────────────────────────────────

  void _emitCurrentFrame() {
    if (_segments.isEmpty) return;
    final frame = frameAt(_progress);
    if (!_frameController.isClosed) {
      _frameController.add(frame);
    }
  }

  /// Get the interpolated frame at a given progress (0–1).
  ReplayFrame frameAt(double t) {
    if (_points.isEmpty) {
      return ReplayFrame(
        latitude: 0,
        longitude: 0,
        heading: 0,
        speedKmh: 0,
        altitude: 0,
        progress: 0,
        elapsed: Duration.zero,
        totalDuration: totalDuration,
        segmentIndex: 0,
        segmentFraction: 0,
      );
    }

    if (t <= 0.0) {
      final firstPoint = _points.first;
      return ReplayFrame(
        latitude: firstPoint.latitude,
        longitude: firstPoint.longitude,
        heading: firstPoint.heading,
        speedKmh: firstPoint.speedKmh,
        altitude: firstPoint.altitude,
        progress: 0.0,
        elapsed: Duration.zero,
        totalDuration: totalDuration,
        segmentIndex: 0,
        segmentFraction: 0.0,
      );
    }

    if (t >= 1.0) {
      final lastPoint = _points.last;
      return ReplayFrame(
        latitude: lastPoint.latitude,
        longitude: lastPoint.longitude,
        heading: lastPoint.heading,
        speedKmh: lastPoint.speedKmh,
        altitude: lastPoint.altitude,
        progress: 1.0,
        elapsed: totalDuration,
        totalDuration: totalDuration,
        segmentIndex: _segments.isNotEmpty ? _segments.length - 1 : 0,
        segmentFraction: 1.0,
      );
    }

    // Find the segment
    _RouteSegment seg = _segments.last;
    int segIdx = _segments.length - 1;
    for (int i = 0; i < _segments.length; i++) {
      if (t <= _segments[i].endProgress || i == _segments.length - 1) {
        seg = _segments[i];
        segIdx = i;
        break;
      }
    }

    // Local fraction within segment
    final segRange = seg.endProgress - seg.startProgress;
    final localT = segRange > 0
        ? ((t - seg.startProgress) / segRange).clamp(0.0, 1.0)
        : 0.0;

    double lat, lng, alt, spd, hdg;
    if (seg.isGpsGap) {
      // For GPS gaps (>15s lost signal or distance teleportation),
      // hold position at start until halfway through gap, then step to end,
      // avoiding supersonic speed interpolation across the city.
      if (localT < 0.5) {
        lat = seg.start.latitude;
        lng = seg.start.longitude;
        alt = seg.start.altitude;
        spd = 0.0;
        hdg = seg.start.heading;
      } else {
        lat = seg.end.latitude;
        lng = seg.end.longitude;
        alt = seg.end.altitude;
        spd = seg.end.speedKmh;
        hdg = seg.end.heading;
      }
    } else {
      lat = _lerp(seg.start.latitude, seg.end.latitude, localT);
      lng = _lerp(seg.start.longitude, seg.end.longitude, localT);
      alt = _lerp(seg.start.altitude, seg.end.altitude, localT);
      spd = _lerp(seg.start.speedKmh, seg.end.speedKmh, localT);
      hdg = _lerpAngle(seg.start.heading, seg.end.heading, localT);
    }

    final elapsed = Duration(
      milliseconds: (totalDuration.inMilliseconds * t).round(),
    );

    return ReplayFrame(
      latitude: lat,
      longitude: lng,
      heading: hdg,
      speedKmh: spd,
      altitude: alt,
      progress: t,
      elapsed: elapsed,
      totalDuration: totalDuration,
      segmentIndex: segIdx,
      segmentFraction: localT,
    );
  }

  // ── Event triggering ────────────────────────────────

  DateTime get _timelineOrigin => _hasValidTimestamps && _points.isNotEmpty
      ? _points.first.timestamp
      : trip.startTime;

  void _checkEvents() {
    final elapsed = Duration(
      milliseconds: (totalDuration.inMilliseconds * _progress).round(),
    );
    final tripStart = _timelineOrigin;

    for (final event in _events) {
      if (_triggeredEvents.contains(event.id)) continue;
      final eventElapsed = event.timestamp.difference(tripStart);
      if (eventElapsed <= elapsed) {
        _triggeredEvents.add(event.id);
        if (!_eventController.isClosed) {
          _eventController.add(event);
        }
      }
    }
  }

  void _recomputeTriggeredEvents() {
    _triggeredEvents.clear();
    final elapsed = Duration(
      milliseconds: (totalDuration.inMilliseconds * _progress).round(),
    );
    final tripStart = _timelineOrigin;
    for (final event in _events) {
      if (event.timestamp.difference(tripStart) <= elapsed) {
        _triggeredEvents.add(event.id);
      }
    }
  }

  /// Events that have been triggered up to the current progress.
  List<DrivingEvent> get activeEvents {
    return _events.where((e) => _triggeredEvents.contains(e.id)).toList();
  }

  /// Get the closest route point index for a given progress.
  int pointIndexAt(double t) {
    if (_segments.isEmpty) return 0;
    for (int i = 0; i < _segments.length; i++) {
      if (t <= _segments[i].endProgress) return i;
    }
    return _points.length - 1;
  }

  // ── Event skip ──────────────────────────────────────

  /// Sorted event progress values for skip navigation.
  List<double> get _eventProgresses {
    final totalMs = totalDuration.inMilliseconds;
    if (_events.isEmpty || totalMs <= 0) return [];
    final tripStart = _timelineOrigin;
    return _events.map((e) {
      final ms = e.timestamp.difference(tripStart).inMilliseconds;
      return (ms / totalMs).clamp(0.0, 1.0);
    }).toList()..sort();
  }

  /// Jump to the next event after current progress.
  /// Returns true if a next event was found.
  bool skipToNextEvent() {
    final progs = _eventProgresses;
    for (final p in progs) {
      if (p > _progress + 0.001) {
        seekTo(p);
        return true;
      }
    }
    return false;
  }

  /// Jump to the previous event before current progress.
  /// Returns true if a previous event was found.
  bool skipToPreviousEvent() {
    final progs = _eventProgresses.reversed.toList();
    for (final p in progs) {
      if (p < _progress - 0.001) {
        seekTo(p);
        return true;
      }
    }
    return false;
  }

  // ── Math helpers ────────────────────────────────────

  static double _haversine(GpsPoint a, GpsPoint b) {
    const r = 6371000.0; // Earth radius meters
    final dLat = _toRad(b.latitude - a.latitude);
    final dLng = _toRad(b.longitude - a.longitude);
    final sinDLat = sin(dLat / 2);
    final sinDLng = sin(dLng / 2);
    final h =
        sinDLat * sinDLat +
        cos(_toRad(a.latitude)) * cos(_toRad(b.latitude)) * sinDLng * sinDLng;
    return 2 * r * asin(sqrt(h));
  }

  static double _toRad(double deg) => deg * pi / 180;
  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  static double lerpAngle(double a, double b, double t) => _lerpAngle(a, b, t);

  static double _lerpAngle(double a, double b, double t) {
    var diff = (b - a) % 360;
    if (diff > 180) diff -= 360;
    if (diff < -180) diff += 360;
    final res = (a + diff * t) % 360;
    return res < 0 ? res + 360 : res;
  }
}

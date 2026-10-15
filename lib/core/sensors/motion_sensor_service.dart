import 'dart:async';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:trip_pulse_ai/core/sensors/models/sensor_data.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_models.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_pipeline.dart';

/// Motion sensor service with optional V2 [VehicleMotionPipeline] integration.
///
/// When [enableMotionPipelineV2] is false (default), the service behaves
/// identically to the pre-Chunk-7 version and emits only [SensorData] events.
///
/// When [enableMotionPipelineV2] is true:
///   • The same raw samples are fed into [VehicleMotionPipeline].
///   • A second broadcast stream ([vehicleMotionStream]) emits
///     [VehicleMotionSample] at the same rate.
///   • The legacy [sensorStream] continues to emit for backward compatibility.
///
/// BATTERY NOTE:
///   Sensors are started only between [startListening] and [stopListening].
///   Do not call [startListening] while the app is idle / backgrounded.
class MotionSensorService {
  final bool enableMotionPipelineV2;
  final VehicleMotionConfig pipelineConfig;

  MotionSensorService({
    this.enableMotionPipelineV2 = false,
    this.pipelineConfig = VehicleMotionConfig.defaults,
  }) : _pipeline = enableMotionPipelineV2
           ? VehicleMotionPipeline(config: pipelineConfig)
           : null;

  // ── Sensors ───────────────────────────────────────────────────────────────
  StreamSubscription<UserAccelerometerEvent>? _accelSubscription;
  StreamSubscription<GyroscopeEvent>? _gyroSubscription;

  // ── Legacy stream (unchanged) ─────────────────────────────────────────────
  final _sensorController = StreamController<SensorData>.broadcast();
  Stream<SensorData> get sensorStream => _sensorController.stream;

  // ── V2 stream ─────────────────────────────────────────────────────────────
  final _motionController = StreamController<VehicleMotionSample>.broadcast();

  /// Vehicle-relative motion stream.  Only emits when [enableMotionPipelineV2]
  /// is true; otherwise the stream is inert.
  Stream<VehicleMotionSample> get vehicleMotionStream =>
      _motionController.stream;

  final VehicleMotionPipeline? _pipeline;

  bool _isListening = false;
  bool get isListening => _isListening;

  // ── Latest raw values (merged from async sensor streams) ──────────────────
  double _lastUserAccelX = 0, _lastUserAccelY = 0, _lastUserAccelZ = 0;
  double _lastGyroX = 0, _lastGyroY = 0, _lastGyroZ = 0;
  DateTime _lastEmit = DateTime.fromMillisecondsSinceEpoch(0);

  // ── GPS context (injected externally when V2 active) ─────────────────────
  double? _gpsSpeedKmh;
  double? _gpsTrustedHeadingDeg;
  bool _gpsHeadingTrusted = false;

  // ── V2 pipeline accessors ─────────────────────────────────────────────────
  bool get isV2Active => enableMotionPipelineV2 && _pipeline != null;
  VehicleMotionPipeline? get pipeline => _pipeline;

  /// Call this from [TripRecordingViewModel] whenever a new clean GPS sample
  /// arrives so the pipeline can cross-check sensor events against GPS.
  void updateGpsContext({
    required double speedKmh,
    double? trustedHeadingDeg,
    bool headingTrusted = false,
  }) {
    _gpsSpeedKmh = speedKmh;
    _gpsTrustedHeadingDeg = trustedHeadingDeg;
    _gpsHeadingTrusted = headingTrusted;
  }

  // ──────────────────────────────────────────────────────────────────────────

  void startListening() {
    if (_isListening) return;
    _isListening = true;

    final interval = Duration(
      milliseconds: enableMotionPipelineV2
          ? pipelineConfig.sensorSampleIntervalMs
          : 100, // legacy 10 Hz
    );

    _accelSubscription = userAccelerometerEventStream(samplingPeriod: interval)
        .listen((event) {
          _lastUserAccelX = event.x;
          _lastUserAccelY = event.y;
          _lastUserAccelZ = event.z;
          _tryEmit();
        });

    _gyroSubscription = gyroscopeEventStream(samplingPeriod: interval).listen((
      event,
    ) {
      _lastGyroX = event.x;
      _lastGyroY = event.y;
      _lastGyroZ = event.z;
      _tryEmit();
    });
  }

  void _tryEmit() {
    final now = DateTime.now();
    final intervalMs = enableMotionPipelineV2
        ? pipelineConfig.sensorSampleIntervalMs
        : 100;
    if (now.difference(_lastEmit).inMilliseconds < intervalMs) return;

    _lastEmit = now;

    // ── Legacy SensorData ──────────────────────────────────────────────────
    final legacyData = SensorData(
      accelerometerX: _lastUserAccelX,
      accelerometerY: _lastUserAccelY,
      accelerometerZ: _lastUserAccelZ,
      gyroscopeX: _lastGyroX,
      gyroscopeY: _lastGyroY,
      gyroscopeZ: _lastGyroZ,
      timestamp: now,
    );
    _sensorController.add(legacyData);

    // ── V2 pipeline ────────────────────────────────────────────────────────
    if (isV2Active) {
      final raw = RawMotionSample(
        timestamp: now,
        userAccelX: _lastUserAccelX,
        userAccelY: _lastUserAccelY,
        userAccelZ: _lastUserAccelZ,
        gyroX: _lastGyroX,
        gyroY: _lastGyroY,
        gyroZ: _lastGyroZ,
        // gravityX/Y/Z: not exposed by sensors_plus userAccelerometer.
        // Leave as 0.0 — pipeline falls back to gyroscope-integrated estimate.
        gpsSpeedKmh: _gpsSpeedKmh,
        gpsTrustedHeadingDeg: _gpsTrustedHeadingDeg,
        gpsHeadingTrusted: _gpsHeadingTrusted,
      );

      final vmSample = _pipeline!.process(raw);
      _motionController.add(vmSample);
    }
  }

  Future<void> stopListening() async {
    _isListening = false;
    await _accelSubscription?.cancel();
    await _gyroSubscription?.cancel();
    _accelSubscription = null;
    _gyroSubscription = null;
    _pipeline?.reset();
    _gpsSpeedKmh = null;
    _gpsTrustedHeadingDeg = null;
    _gpsHeadingTrusted = false;
  }

  Future<void> dispose() async {
    await stopListening();
    await _sensorController.close();
    await _motionController.close();
  }
}

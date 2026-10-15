import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/core/replay/trip_replay_engine.dart';
import 'package:trip_pulse_ai/features/trip_replay/viewmodel/trip_replay_viewmodel.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/ui/trip_replay/widgets/replay_speed_gauge.dart';
import 'package:trip_pulse_ai/ui/trip_replay/widgets/replay_timeline_slider.dart';

class TripReplayScreen extends ConsumerStatefulWidget {
  final String tripId;
  const TripReplayScreen({super.key, required this.tripId});

  @override
  ConsumerState<TripReplayScreen> createState() => _TripReplayScreenState();
}

class _TripReplayScreenState extends ConsumerState<TripReplayScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _eventToastController;
  DrivingEvent? _toastEvent;

  @override
  void initState() {
    super.initState();
    _eventToastController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    // Load trip after build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(tripReplayProvider.notifier).loadTrip(widget.tripId);
    });
  }

  @override
  void dispose() {
    _eventToastController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ── Premium gate ──
    final premium = ref.watch(premiumServiceProvider);
    if (!premium.isLoading && !premium.hasFeature(PremiumFeature.tripReplay)) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _ReplayPremiumGate(onBack: () => Navigator.of(context).pop()),
      );
    }

    final state = ref.watch(tripReplayProvider);

    // Listen for event triggers to show toast
    ref.listen<TripReplayState>(tripReplayProvider, (prev, next) {
      if (next.latestEvent != null && next.latestEvent != prev?.latestEvent) {
        _showEventToast(next.latestEvent!);
      }
    });

    return Scaffold(
      backgroundColor: Colors.black,
      body: state.isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: Colors.white24,
                strokeWidth: 2,
              ),
            )
          : state.errorMessage != null
          ? _ErrorBody(message: state.errorMessage!)
          : _buildReplayBody(state),
    );
  }

  Widget _buildReplayBody(TripReplayState state) {
    final trip = state.trip!;
    final frame = state.currentFrame;

    return Stack(
      children: [
        // ── Real Map ──
        Positioned.fill(
          child: _ReplayMap(
            points: trip.route,
            events: trip.events,
            activeEvents: state.activeEvents,
            currentFrame: frame,
          ),
        ),

        // ── Top Bar ──
        Positioned(top: 0, left: 0, right: 0, child: _TopBar(trip: trip)),

        // ── Speed Gauge (top-right) ──
        if (frame != null)
          Positioned(
            top: MediaQuery.of(context).padding.top + 60,
            right: 16,
            child: ReplaySpeedGauge(speedKmh: frame.speedKmh, size: 90),
          ),

        // ── Stats pills (top-left) ──
        if (frame != null)
          Positioned(
            top: MediaQuery.of(context).padding.top + 65,
            left: 16,
            child: _StatsPills(frame: frame, trip: trip),
          ),

        // ── Event Toast ──
        if (_toastEvent != null)
          Positioned(
            top: MediaQuery.of(context).padding.top + 160,
            left: 24,
            right: 24,
            child: FadeTransition(
              opacity: _eventToastController,
              child: SlideTransition(
                position:
                    Tween<Offset>(
                      begin: const Offset(0, -0.3),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(
                        parent: _eventToastController,
                        curve: Curves.easeOutCubic,
                      ),
                    ),
                child: _EventToast(event: _toastEvent!),
              ),
            ),
          ),

        // ── Speed Legend ──
        Positioned(bottom: 180, left: 16, child: _SpeedLegend()),

        // ── Timeline Slider ──
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: ReplayTimelineSlider(
            progress: frame?.progress ?? 0,
            elapsed: frame?.elapsed ?? Duration.zero,
            total: frame?.totalDuration ?? trip.duration,
            isPlaying: state.isPlaying,
            speed: state.speed,
            events: trip.events,
            tripStart: Duration(
              milliseconds: trip.startTime.millisecondsSinceEpoch,
            ),
            onSeek: (p) => ref.read(tripReplayProvider.notifier).seekTo(p),
            onScrubStart: () =>
                ref.read(tripReplayProvider.notifier).startScrubbing(),
            onScrubEnd: () =>
                ref.read(tripReplayProvider.notifier).endScrubbing(),
            onPlayPause: () =>
                ref.read(tripReplayProvider.notifier).togglePlayPause(),
            onSpeedCycle: () =>
                ref.read(tripReplayProvider.notifier).cycleSpeed(),
            onSkipNext: () =>
                ref.read(tripReplayProvider.notifier).skipToNextEvent(),
            onSkipPrevious: () =>
                ref.read(tripReplayProvider.notifier).skipToPreviousEvent(),
          ),
        ),

        // ── Trip Summary Overlay ──
        if (state.isFinished)
          Positioned.fill(
            child: _TripSummaryOverlay(
              trip: trip,
              onReplay: () {
                ref.read(tripReplayProvider.notifier).reset();
                ref.read(tripReplayProvider.notifier).play();
              },
              onDismiss: () =>
                  ref.read(tripReplayProvider.notifier).dismissSummary(),
              onClose: () => Navigator.of(context).pop(),
            ),
          ),
      ],
    );
  }

  void _showEventToast(DrivingEvent event) {
    setState(() => _toastEvent = event);
    _eventToastController.forward(from: 0);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        _eventToastController.reverse().then((_) {
          if (mounted) setState(() => _toastEvent = null);
        });
      }
    });
  }
}

// ─── Real Map with OpenStreetMap ───────────────────────────
class _ReplayMap extends StatefulWidget {
  final List<GpsPoint> points;
  final List<DrivingEvent> events;
  final List<DrivingEvent> activeEvents;
  final ReplayFrame? currentFrame;

  const _ReplayMap({
    required this.points,
    required this.events,
    required this.activeEvents,
    this.currentFrame,
  });

  @override
  State<_ReplayMap> createState() => _ReplayMapState();
}

class _ReplayMapState extends State<_ReplayMap> {
  late final MapController _mapController;
  bool _userInteracting = false;
  bool _mapReady = false;

  // ── Cached polyline data ──
  List<List<LatLng>> _segmentPoints = [];
  List<Color> _segmentColors = [];
  int _lastDrivenSegments = -1;
  List<Polyline> _cachedPolylines = [];

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _precomputeSegments();
  }

  @override
  void didUpdateWidget(covariant _ReplayMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final frame = widget.currentFrame;
    if (frame != null && !_userInteracting && _mapReady) {
      try {
        _mapController.move(
          LatLng(frame.latitude, frame.longitude),
          _mapController.camera.zoom,
        );
      } catch (_) {}
    }
  }

  LatLngBounds _computeBounds() {
    if (widget.points.isEmpty) {
      return LatLngBounds(const LatLng(0, 0), const LatLng(0.01, 0.01));
    }
    var minLat = widget.points.first.latitude;
    var maxLat = widget.points.first.latitude;
    var minLng = widget.points.first.longitude;
    var maxLng = widget.points.first.longitude;
    for (final p in widget.points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    // Ensure non-zero bounds to avoid Infinity/NaN zoom
    if ((maxLat - minLat).abs() < 0.001) {
      minLat -= 0.002;
      maxLat += 0.002;
    }
    if ((maxLng - minLng).abs() < 0.001) {
      minLng -= 0.002;
      maxLng += 0.002;
    }
    return LatLngBounds(LatLng(minLat, minLng), LatLng(maxLat, maxLng));
  }

  Color _speedColor(double speedKmh) {
    final t = (speedKmh / 120).clamp(0.0, 1.0);
    if (t < 0.33) {
      return Color.lerp(
        const Color(0xFF4DB8FF),
        const Color(0xFFFFFFFF),
        t / 0.33,
      )!;
    } else if (t < 0.66) {
      return Color.lerp(
        const Color(0xFFFFFFFF),
        const Color(0xFFFF9F43),
        (t - 0.33) / 0.33,
      )!;
    } else {
      return Color.lerp(
        const Color(0xFFFF9F43),
        const Color(0xFFFF4757),
        (t - 0.66) / 0.34,
      )!;
    }
  }

  Color _eventColor(DrivingEventType type) {
    switch (type) {
      case DrivingEventType.harshBraking:
        return const Color(0xFFFF4757);
      case DrivingEventType.harshAcceleration:
        return const Color(0xFFFF9F43);
      case DrivingEventType.sharpTurn:
        return const Color(0xFFFFFFFF);
      case DrivingEventType.suddenStop:
        return const Color(0xFFFF4757);
      case DrivingEventType.highGForce:
        return const Color(0xFFFF9F43);
      case DrivingEventType.speeding:
        return const Color(0xFFFF4757);
      case DrivingEventType.phoneUsage:
        return Colors.white70;
      case DrivingEventType.smoothDriving:
        return const Color(0xFF4DB8FF);
      case DrivingEventType.efficientRoute:
        return const Color(0xFF4DB8FF);
    }
  }

  IconData _eventIcon(DrivingEventType type) {
    switch (type) {
      case DrivingEventType.harshBraking:
        return Icons.warning_rounded;
      case DrivingEventType.harshAcceleration:
        return Icons.speed_rounded;
      case DrivingEventType.sharpTurn:
        return Icons.turn_sharp_right_rounded;
      case DrivingEventType.suddenStop:
        return Icons.dangerous_rounded;
      case DrivingEventType.highGForce:
        return Icons.bolt_rounded;
      case DrivingEventType.speeding:
        return Icons.speed_rounded;
      case DrivingEventType.phoneUsage:
        return Icons.phone_android_rounded;
      case DrivingEventType.smoothDriving:
        return Icons.check_circle_rounded;
      case DrivingEventType.efficientRoute:
        return Icons.route_rounded;
    }
  }

  List<Polyline> _buildSpeedPolylines() {
    if (_segmentPoints.isEmpty) return [];
    final progress = widget.currentFrame?.progress ?? 0.0;
    final totalSegments = _segmentPoints.length;
    final drivenSegments = (totalSegments * progress).ceil().clamp(
      0,
      totalSegments,
    );

    // Only rebuild when the driven/future split changes
    if (drivenSegments == _lastDrivenSegments && _cachedPolylines.isNotEmpty) {
      return _cachedPolylines;
    }
    _lastDrivenSegments = drivenSegments;

    final polylines = <Polyline>[];

    // Driven segments (full color)
    for (int i = 0; i < drivenSegments; i++) {
      polylines.add(
        Polyline(
          points: _segmentPoints[i],
          color: _segmentColors[i],
          strokeWidth: 5,
        ),
      );
    }

    // Future segments (dimmed)
    for (int i = drivenSegments; i < totalSegments; i++) {
      polylines.add(
        Polyline(
          points: _segmentPoints[i],
          color: _segmentColors[i].withValues(alpha: 0.2),
          strokeWidth: 3,
        ),
      );
    }

    _cachedPolylines = polylines;
    return polylines;
  }

  /// Precompute segment geometry and colors once.
  void _precomputeSegments() {
    if (widget.points.length < 2) return;
    final totalSegments = widget.points.length - 1;
    _segmentPoints = List.generate(totalSegments, (i) {
      final p1 = widget.points[i];
      final p2 = widget.points[i + 1];
      return [
        LatLng(p1.latitude, p1.longitude),
        LatLng(p2.latitude, p2.longitude),
      ];
    });
    _segmentColors = List.generate(totalSegments, (i) {
      final p1 = widget.points[i];
      final p2 = widget.points[i + 1];
      return _speedColor((p1.speedKmh + p2.speedKmh) / 2);
    });
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    // Start marker
    if (widget.points.isNotEmpty) {
      final start = widget.points.first;
      markers.add(
        Marker(
          point: LatLng(start.latitude, start.longitude),
          width: 32,
          height: 32,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF4DB8FF),
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4DB8FF).withValues(alpha: 0.5),
                  blurRadius: 8,
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.play_arrow_rounded,
                size: 16,
                color: Colors.white,
              ),
            ),
          ),
        ),
      );

      // End marker
      final end = widget.points.last;
      markers.add(
        Marker(
          point: LatLng(end.latitude, end.longitude),
          width: 32,
          height: 32,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFF4757),
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF4757).withValues(alpha: 0.5),
                  blurRadius: 8,
                ),
              ],
            ),
            child: const Center(
              child: Icon(Icons.stop_rounded, size: 16, color: Colors.white),
            ),
          ),
        ),
      );
    }

    // Event markers
    for (final event in widget.events) {
      final isActive = widget.activeEvents.any((a) => a.id == event.id);
      final color = _eventColor(event.type);
      markers.add(
        Marker(
          point: LatLng(event.latitude, event.longitude),
          width: 28,
          height: 28,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive ? color : color.withValues(alpha: 0.25),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.4),
                        blurRadius: 8,
                      ),
                    ]
                  : null,
            ),
            child: Center(
              child: Icon(
                _eventIcon(event.type),
                size: 14,
                color: isActive ? Colors.white : Colors.white54,
              ),
            ),
          ),
        ),
      );
    }

    // Car marker — Google Maps style navigation arrow
    final frame = widget.currentFrame;
    if (frame != null) {
      markers.add(
        Marker(
          point: LatLng(frame.latitude, frame.longitude),
          width: 60,
          height: 60,
          child: _GoogleStyleArrow(heading: frame.heading),
        ),
      );
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    final bounds = _computeBounds();

    return GestureDetector(
      onScaleStart: (_) => _userInteracting = true,
      onScaleEnd: (_) {
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) setState(() => _userInteracting = false);
        });
      },
      child: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: LatLng(
            (bounds.south + bounds.north) / 2,
            (bounds.west + bounds.east) / 2,
          ),
          initialZoom: 15,
          backgroundColor: Colors.black,
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all,
          ),
          onMapReady: () {
            _mapReady = true;
            try {
              _mapController.fitCamera(
                CameraFit.bounds(
                  bounds: bounds,
                  padding: const EdgeInsets.all(60),
                  maxZoom: 18,
                ),
              );
            } catch (_) {}
          },
        ),
        children: [
          // Dark style OSM tiles
          TileLayer(
            urlTemplate:
                'https://basemaps.cartocdn.com/dark_all/{z}/{x}/{y}@2x.png',
            userAgentPackageName: 'com.trippulse.trip_pulse_ai',
            maxZoom: 19,
            keepBuffer: 8,
            panBuffer: 1,
            tileSize: 256,
            errorTileCallback: (tile, error, stackTrace) {},
            fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          ),
          // Speed-colored route polylines
          PolylineLayer(polylines: _buildSpeedPolylines()),
          // Markers (start, end, events, car)
          MarkerLayer(markers: _buildMarkers()),
        ],
      ),
    );
  }
}

// ─── Google Maps–style Navigation Arrow ───────────────────
class _GoogleStyleArrow extends StatelessWidget {
  final double heading;
  const _GoogleStyleArrow({required this.heading});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: heading * math.pi / 180,
      child: CustomPaint(size: const Size(60, 60), painter: _ArrowPainter()),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Outer glow
    final glowPaint = Paint()
      ..color = const Color(0xFF4DB8FF).withValues(alpha: 0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawCircle(Offset(cx, cy), 20, glowPaint);

    // Accuracy circle
    final circlePaint = Paint()
      ..color = const Color(0xFF4DB8FF).withValues(alpha: 0.12);
    canvas.drawCircle(Offset(cx, cy), 22, circlePaint);

    // Navigation arrow (chevron pointing UP)
    final arrowPath = ui.Path();
    // Tip (top center)
    arrowPath.moveTo(cx, cy - 16);
    // Right wing
    arrowPath.lineTo(cx + 10, cy + 8);
    // Inner right notch
    arrowPath.lineTo(cx, cy + 2);
    // Inner left notch
    arrowPath.lineTo(cx - 10, cy + 8);
    arrowPath.close();

    // White border
    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(arrowPath, borderPaint);

    // Blue fill
    final fillPaint = Paint()
      ..color = const Color(0xFF4DB8FF)
      ..style = PaintingStyle.fill;
    canvas.drawPath(arrowPath, fillPaint);

    // Center dot
    final dotPaint = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(cx, cy), 3, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─── Top Bar ──────────────────────────────────────────────
class _TopBar extends StatelessWidget {
  final dynamic trip;
  const _TopBar({required this.trip});

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding.top;
    return Container(
      padding: EdgeInsets.fromLTRB(8, pad + 4, 16, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black,
            Colors.black.withValues(alpha: 0.8),
            Colors.transparent,
          ],
          stops: const [0, 0.7, 1],
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black54,
                border: Border.all(color: const Color(0xFF1A2030)),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: Colors.white54,
                size: 20,
              ),
            ),
          ),
          const Expanded(
            child: Text(
              'TRIP REPLAY',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
                color: Colors.white54,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }
}

// ─── Stats Pills ──────────────────────────────────────────
class _StatsPills extends StatelessWidget {
  final ReplayFrame frame;
  final dynamic trip;
  const _StatsPills({required this.frame, required this.trip});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Pill(Icons.terrain, '${frame.altitude.toStringAsFixed(0)} m'),
        const SizedBox(height: 6),
        _Pill(Icons.explore, '${frame.heading.toStringAsFixed(0)}°'),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String value;
  const _Pill(this.icon, this.value);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xCC000000),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF1A2030)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: const Color(0xFF4DB8FF).withValues(alpha: 0.6),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.7),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Event Toast ──────────────────────────────────────────
class _EventToast extends StatelessWidget {
  final DrivingEvent event;
  const _EventToast({required this.event});

  @override
  Widget build(BuildContext context) {
    final color = event.isNegative
        ? const Color(0xFFFF4757)
        : const Color(0xFF4DB8FF);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xE6000000),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.15),
            ),
            child: Center(
              child: Icon(_eventIcon(event.type), size: 16, color: color),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _eventLabel(event.type).toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    color: color,
                  ),
                ),
                if (event.description != null)
                  Text(
                    event.description!,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            '${(event.intensity * 100).toStringAsFixed(0)}%',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: color.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  IconData _eventIcon(DrivingEventType type) {
    switch (type) {
      case DrivingEventType.harshBraking:
        return Icons.warning_rounded;
      case DrivingEventType.harshAcceleration:
        return Icons.speed_rounded;
      case DrivingEventType.sharpTurn:
        return Icons.turn_sharp_right_rounded;
      case DrivingEventType.suddenStop:
        return Icons.dangerous_rounded;
      case DrivingEventType.highGForce:
        return Icons.bolt_rounded;
      case DrivingEventType.speeding:
        return Icons.speed_rounded;
      case DrivingEventType.phoneUsage:
        return Icons.phone_android_rounded;
      case DrivingEventType.smoothDriving:
        return Icons.check_circle_rounded;
      case DrivingEventType.efficientRoute:
        return Icons.route_rounded;
    }
  }

  String _eventLabel(DrivingEventType type) {
    switch (type) {
      case DrivingEventType.harshBraking:
        return 'Harsh Braking';
      case DrivingEventType.harshAcceleration:
        return 'Harsh Acceleration';
      case DrivingEventType.sharpTurn:
        return 'Sharp Turn';
      case DrivingEventType.suddenStop:
        return 'Sudden Stop';
      case DrivingEventType.highGForce:
        return 'High G-Force';
      case DrivingEventType.speeding:
        return 'Speeding';
      case DrivingEventType.phoneUsage:
        return 'Phone Usage';
      case DrivingEventType.smoothDriving:
        return 'Smooth Driving';
      case DrivingEventType.efficientRoute:
        return 'Efficient Route';
    }
  }
}

// ─── Speed Legend ─────────────────────────────────────────
class _SpeedLegend extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xCC000000),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF1A2030)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'SPEED',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.3),
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 6),
          _LegendItem(const Color(0xFF4DB8FF), '0–40'),
          _LegendItem(Colors.white, '40–80'),
          _LegendItem(const Color(0xFFFF9F43), '80–120'),
          _LegendItem(const Color(0xFFFF4757), '120+'),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendItem(this.color, this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 3,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Trip Summary Overlay ─────────────────────────────────
class _TripSummaryOverlay extends ConsumerWidget {
  final dynamic trip;
  final VoidCallback onReplay;
  final VoidCallback onDismiss;
  final VoidCallback onClose;

  const _TripSummaryOverlay({
    required this.trip,
    required this.onReplay,
    required this.onDismiss,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final analytics = trip.analytics;
    final negativeEvents = trip.events.where((e) => e.isNegative).length as int;
    final positiveEvents =
        trip.events.where((e) => !e.isNegative).length as int;

    return GestureDetector(
      onTap: onDismiss,
      child: Container(
        color: Colors.black.withValues(alpha: 0.85),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF0D0F14),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF1A2030)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF4DB8FF).withValues(alpha: 0.1),
                    ),
                    child: const Icon(
                      Icons.flag_rounded,
                      size: 24,
                      color: Color(0xFF4DB8FF),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'TRIP COMPLETE',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 3,
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    trip.name ?? 'Trip Replay',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Score badge
                  if (analytics != null) ...[
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _gradeColor(
                          analytics.grade,
                        ).withValues(alpha: 0.12),
                        border: Border.all(
                          color: _gradeColor(
                            analytics.grade,
                          ).withValues(alpha: 0.4),
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          analytics.grade,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: _gradeColor(analytics.grade),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${analytics.overallScore.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'OUT OF 100',
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2,
                        color: Colors.white.withValues(alpha: 0.3),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Stats grid
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFF1A2030)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            _SummaryStat(
                              icon: Icons.straighten,
                              label: 'Distance',
                              value: analytics != null
                                  ? unit.formatDistance(
                                      analytics.totalDistanceKm,
                                    )
                                  : '--',
                            ),
                            _SummaryStat(
                              icon: Icons.timer_outlined,
                              label: 'Duration',
                              value: _fmtDuration(trip.duration),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _SummaryStat(
                              icon: Icons.speed,
                              label: 'Avg Speed',
                              value: analytics != null
                                  ? unit.formatSpeed(analytics.avgSpeedKmh)
                                  : '--',
                            ),
                            _SummaryStat(
                              icon: Icons.speed,
                              label: 'Max Speed',
                              value: analytics != null
                                  ? unit.formatSpeed(analytics.maxSpeedKmh)
                                  : '--',
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _SummaryStat(
                              icon: Icons.warning_amber_rounded,
                              label: 'Incidents',
                              value: '$negativeEvents',
                              valueColor: negativeEvents > 0
                                  ? const Color(0xFFFF4757)
                                  : const Color(0xFF4DB8FF),
                            ),
                            _SummaryStat(
                              icon: Icons.thumb_up_alt_outlined,
                              label: 'Good Driving',
                              value: '$positiveEvents',
                              valueColor: const Color(0xFF4DB8FF),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Action buttons
                  Row(
                    children: [
                      Expanded(
                        child: _SummaryButton(
                          label: 'Replay',
                          icon: Icons.replay_rounded,
                          filled: false,
                          onTap: onReplay,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SummaryButton(
                          label: 'Done',
                          icon: Icons.check_rounded,
                          filled: true,
                          onTap: onClose,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color _gradeColor(String grade) {
    if (grade.startsWith('A')) return const Color(0xFF4DB8FF);
    if (grade.startsWith('B')) return Colors.white;
    if (grade.startsWith('C')) return Colors.white54;
    if (grade.startsWith('D')) return const Color(0xFFFF9F43);
    return const Color(0xFFFF4757);
  }

  String _fmtDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m ${s}s';
  }
}

class _SummaryStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _SummaryStat({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, size: 14, color: Colors.white.withValues(alpha: 0.3)),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool filled;
  final VoidCallback onTap;

  const _SummaryButton({
    required this.label,
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: filled
              ? const Color(0xFF4DB8FF)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(4),
          border: filled ? null : Border.all(color: const Color(0xFF1A2030)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: filled ? Colors.black : Colors.white54),
            const SizedBox(width: 6),
            Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
                color: filled ? Colors.black : Colors.white54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Error Body ───────────────────────────────────────────
class _ErrorBody extends StatelessWidget {
  final String message;
  const _ErrorBody({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Colors.white.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 16),
            Text(
              'Unable to load replay',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.3),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            TextButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Go Back'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF4DB8FF),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Replay Premium Gate — full-screen upgrade prompt
// ─────────────────────────────────────────────────────────────────────────────

class _ReplayPremiumGate extends StatelessWidget {
  final VoidCallback onBack;
  const _ReplayPremiumGate({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Dark grid background
        Positioned.fill(
          child: Opacity(
            opacity: 0.06,
            child: CustomPaint(painter: _GatePainter()),
          ),
        ),

        // Back button
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: GestureDetector(
              onTap: onBack,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black54,
                  border: Border.all(color: const Color(0xFF1A2030)),
                ),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white54,
                  size: 20,
                ),
              ),
            ),
          ),
        ),

        // Content
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Animated icon
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.85, end: 1.0),
                  duration: const Duration(seconds: 2),
                  curve: Curves.easeInOut,
                  builder: (context, scale, _) {
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF0D0F14),
                          border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.4),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.amber.withValues(
                                alpha: 0.15 * scale,
                              ),
                              blurRadius: 30 * scale,
                              spreadRadius: 5 * scale,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.replay_rounded,
                          color: Colors.amber,
                          size: 36,
                        ),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 28),

                // Pro badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: Colors.amber.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Text(
                    'PRO EXCLUSIVE',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: Colors.amber,
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                const Text(
                  'TRIP REPLAY',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                    color: Colors.white,
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  'Relive every moment of your trip on a live map with speed coloring, event markers, and a real-time dashboard.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.45),
                    height: 1.6,
                  ),
                ),

                const SizedBox(height: 28),

                // Feature bullets
                ...[
                  (Icons.route_rounded, 'Speed-colored route playback'),
                  (Icons.timeline_rounded, 'Live event markers on map'),
                  (Icons.speed_rounded, 'Real-time speed gauge'),
                  (Icons.skip_next_rounded, 'Jump between driving events'),
                ].map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Icon(
                          item.$1,
                          size: 14,
                          color: const Color(0xFF4DB8FF).withValues(alpha: 0.7),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          item.$2,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 32),

                // Unlock button
                GestureDetector(
                  onTap: () => context.push(AppRoutes.premium),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFB300), Color(0xFFFF8F00)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.amber.withValues(alpha: 0.3),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_open_rounded,
                          size: 18,
                          color: Colors.black87,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'UNLOCK TRIP REPLAY',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GatePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 0.5;
    const step = 50.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

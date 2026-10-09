import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import '../domain/map_models.dart';
import '../domain/trip_map_theme.dart';
import 'mapbox_trip_map_adapter.dart';
import 'vehicle_marker_helper.dart';

/// Vector Mapbox map widget implementation for automotive dark telemetry.
class MapboxTripMapView extends StatefulWidget {
  final MapboxTripMapAdapter adapter;
  final List<MapCoordinate> route;
  final MapVehicleState? vehicleState;
  final MapCameraMode cameraMode;
  final TripMapTheme theme;
  final VoidCallback? onGesture;
  final void Function(MapCameraState camera)? onCameraChanged;
  final bool showStartEndMarkers;
  final MapCoordinate? initialCenter;
  final double initialZoom;
  final String? styleUri;
  final EdgeInsets viewportPadding;

  const MapboxTripMapView({
    super.key,
    required this.adapter,
    this.route = const [],
    this.vehicleState,
    this.cameraMode = MapCameraMode.free,
    this.theme = TripMapTheme.automotiveDark,
    this.onGesture,
    this.onCameraChanged,
    this.showStartEndMarkers = true,
    this.initialCenter,
    this.initialZoom = 16.0,
    this.styleUri,
    this.viewportPadding = EdgeInsets.zero,
    this.customMarkers = const [],
    this.vehicleBuilder,
  });

  final List<MapCustomMarker> customMarkers;
  final Widget Function(BuildContext context, MapVehicleState vehicle)? vehicleBuilder;

  @override
  State<MapboxTripMapView> createState() => _MapboxTripMapViewState();
}

class _MapboxTripMapViewState extends State<MapboxTripMapView> {
  double _currentHeading = 0.0;
  MapCoordinate? _currentPos;
  Offset? _freeMarkerPixel;
  final Map<String, Offset> _customMarkerPixels = {};
  bool _isUpdatingMarkers = false;

  @override
  void initState() {
    super.initState();
    _currentHeading = widget.vehicleState?.bearing ?? 0.0;
    _currentPos = widget.vehicleState?.position;
  }

  bool _pendingMarkerUpdate = false;
  Timer? _throttleTimer;

  @override
  void dispose() {
    _throttleTimer?.cancel();
    _isUpdatingMarkers = false;
    _pendingMarkerUpdate = false;
    widget.adapter.detachMapboxMap();
    super.dispose();
  }

  void _scheduleMarkerUpdate() {
    if (!mounted) return;
    if (_throttleTimer?.isActive == true) {
      _pendingMarkerUpdate = true;
      return;
    }
    _throttleTimer = Timer(const Duration(milliseconds: 32), () {
      if (!mounted) return;
      _updateFreeMarkerPosition();
    });
  }

  void _updateFreeMarkerPosition() {
    if (!mounted) return;
    if (_isUpdatingMarkers) {
      _pendingMarkerUpdate = true;
      return;
    }

    final mbMap = widget.adapter.mapboxMapInstance;
    if (mbMap == null) return;

    final hasCustomMarkers = widget.customMarkers.isNotEmpty;
    final hasCustomVehicle = widget.vehicleBuilder != null &&
        !widget.adapter.isFollowing &&
        _currentPos != null;

    if (!hasCustomMarkers && !hasCustomVehicle) {
      return;
    }

    _isUpdatingMarkers = true;
    final futures = <Future<void>>[];
    Offset? nextFreePixel;
    final nextCustomPixels = <String, Offset>{};

    if (hasCustomVehicle) {
      futures.add(
        mbMap
            .pixelForCoordinate(
              mb.Point(
                coordinates: mb.Position(
                  _currentPos!.longitude,
                  _currentPos!.latitude,
                ),
              ),
            )
            .then((screenCoord) {
              nextFreePixel = Offset(screenCoord.x, screenCoord.y);
            })
            .catchError((_) {}),
      );
    }

    for (final marker in widget.customMarkers) {
      futures.add(
        mbMap
            .pixelForCoordinate(
              mb.Point(
                coordinates: mb.Position(
                  marker.coordinate.longitude,
                  marker.coordinate.latitude,
                ),
              ),
            )
            .then((screenCoord) {
              nextCustomPixels[marker.id] = Offset(
                screenCoord.x,
                screenCoord.y,
              );
            })
            .catchError((_) {}),
      );
    }

    Future.wait(futures).whenComplete(() {
      if (mounted) {
        setState(() {
          if (nextFreePixel != null) {
            _freeMarkerPixel = nextFreePixel;
          }
          if (nextCustomPixels.isNotEmpty) {
            _customMarkerPixels.addAll(nextCustomPixels);
          }
        });
      }
      _isUpdatingMarkers = false;
      if (_pendingMarkerUpdate && mounted) {
        _pendingMarkerUpdate = false;
        _scheduleMarkerUpdate();
      }
    });
  }

  @override
  void didUpdateWidget(MapboxTripMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.vehicleState != null &&
        widget.vehicleState != oldWidget.vehicleState) {
      // Smooth heading wrap across 359° → 1°
      _currentHeading = VehicleMarkerHelper.interpolateHeading(
        _currentHeading,
        widget.vehicleState!.bearing,
        1.0,
      );
      _currentPos = widget.vehicleState!.position;
      if (!widget.adapter.isFollowing) {
        _updateFreeMarkerPosition();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveCenter =
        _currentPos ??
        widget.initialCenter ??
        (widget.route.isNotEmpty
            ? widget.route.last
            : const MapCoordinate(37.7749, -122.4194));

    final effectiveVehicle = widget.vehicleState ?? widget.adapter.vehicleState;

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final dy =
            (widget.viewportPadding.bottom - widget.viewportPadding.top) / 2.0;
        final targetY = height / 2.0 + dy;

        final isFollowing =
            widget.adapter.isFollowing &&
            widget.cameraMode != MapCameraMode.free;

        return Stack(
          children: [
            // Mapbox Vector Map Widget — native gestures unblocked
            Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) {
                widget.adapter.stopFollowing();
                widget.onGesture?.call();
              },
              child: mb.MapWidget(
                key: const ValueKey('triprank_mapbox_map'),
                styleUri: widget.styleUri ?? widget.theme.darkStyleUri,
                gestureRecognizers:
                    const <Factory<OneSequenceGestureRecognizer>>{
                      Factory<OneSequenceGestureRecognizer>(
                        EagerGestureRecognizer.new,
                      ),
                    },
                // ignore: deprecated_member_use
                cameraOptions: mb.CameraOptions(
                  center: mb.Point(
                    coordinates: mb.Position(
                      effectiveCenter.longitude,
                      effectiveCenter.latitude,
                    ),
                  ),
                  zoom: widget.initialZoom,
                  pitch: widget.cameraMode == MapCameraMode.followHeading
                      ? widget.adapter.currentPitch
                      : 0.0,
                  bearing: widget.cameraMode == MapCameraMode.followHeading
                      ? (effectiveVehicle?.bearing ?? 0.0)
                      : 0.0,
                ),
                onMapCreated: (mb.MapboxMap mapboxMap) {
                  widget.adapter.attachMapboxMap(mapboxMap);
                  _updateFreeMarkerPosition();
                  if (widget.cameraMode != MapCameraMode.free &&
                      effectiveVehicle != null) {
                    widget.adapter.followVehicle(
                      followHeading:
                          widget.cameraMode == MapCameraMode.followHeading,
                    );
                  }
                },
                onScrollListener: (_) {
                  widget.adapter.stopFollowing();
                  widget.onGesture?.call();
                  _scheduleMarkerUpdate();
                },
                onZoomListener: (_) {
                  widget.adapter.stopFollowing();
                  widget.onGesture?.call();
                  _scheduleMarkerUpdate();
                },
                onCameraChangeListener: (cameraChangedEventData) {
                  if (!widget.adapter.isFollowing) {
                    _scheduleMarkerUpdate();
                  }
                },
              ),
            ),

            // Custom markers (e.g. Friends live locations)
            for (final marker in widget.customMarkers)
              if (_customMarkerPixels.containsKey(marker.id))
                Positioned(
                  left: _customMarkerPixels[marker.id]!.dx - (marker.width / 2.0),
                  top: _customMarkerPixels[marker.id]!.dy - (marker.height / 2.0),
                  width: marker.width,
                  height: marker.height,
                  child: marker.child,
                ),

            // Live vehicle marker overlay when following (never intercepts touches)
            if (effectiveVehicle != null && isFollowing)
              Positioned(
                top: targetY -
                    (widget.vehicleBuilder != null
                        ? 60.0
                        : 28 * widget.theme.vehicleScale),
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: widget.vehicleBuilder != null
                        ? widget.vehicleBuilder!(context, effectiveVehicle)
                        : _VehicleNavigationArrow(
                            heading: _currentHeading,
                            color: widget.theme.vehicleColor,
                            scale: widget.theme.vehicleScale,
                          ),
                  ),
                ),
              ),

            // Live vehicle marker overlay when user is exploring with a custom vehicle builder
            if (effectiveVehicle != null && !isFollowing && widget.vehicleBuilder != null)
              Positioned(
                top: (_freeMarkerPixel?.dy ?? targetY) -
                    (widget.vehicleBuilder != null
                        ? 60.0
                        : 28 * widget.theme.vehicleScale),
                left: _freeMarkerPixel != null
                    ? _freeMarkerPixel!.dx -
                        (widget.vehicleBuilder != null
                            ? 60.0
                            : 28 * widget.theme.vehicleScale)
                    : (constraints.maxWidth / 2.0) -
                        (widget.vehicleBuilder != null
                            ? 60.0
                            : 28 * widget.theme.vehicleScale),
                child: IgnorePointer(
                  child: widget.vehicleBuilder != null
                      ? widget.vehicleBuilder!(context, effectiveVehicle)
                      : _VehicleNavigationArrow(
                          heading: _currentHeading,
                          color: widget.theme.vehicleColor,
                          scale: widget.theme.vehicleScale,
                        ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _VehicleNavigationArrow extends StatelessWidget {
  final double heading;
  final Color color;
  final double scale;

  const _VehicleNavigationArrow({
    required this.heading,
    required this.color,
    this.scale = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: heading * math.pi / 180,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Outer subtle pulse glow
          Container(
            width: 56 * scale,
            height: 56 * scale,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.15),
            ),
          ),
          // Heading pointer cone
          CustomPaint(
            size: Size(38 * scale, 38 * scale),
            painter: _ArrowPainter(color: color),
          ),
        ],
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  final Color color;
  const _ArrowPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    final path = Path()
      ..moveTo(cx, 2)
      ..lineTo(cx + 10, cy + 12)
      ..lineTo(cx, cy + 7)
      ..lineTo(cx - 10, cy + 12)
      ..close();

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _ArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import '../domain/map_models.dart';
import '../domain/trip_map_theme.dart';
import 'mapbox_trip_map_adapter.dart';
import 'vehicle_marker_helper.dart';

@visibleForTesting
bool customMarkerCoordinatesChanged(
  List<MapCustomMarker> previous,
  List<MapCustomMarker> next,
) {
  if (previous.length != next.length) return true;
  final previousCoordinates = {
    for (final marker in previous) marker.id: marker.coordinate,
  };
  for (final marker in next) {
    if (previousCoordinates[marker.id] != marker.coordinate) return true;
  }
  return false;
}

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
    this.useNativeLocationPuck = false,
  });

  final List<MapCustomMarker> customMarkers;
  final Widget Function(BuildContext context, MapVehicleState vehicle)?
  vehicleBuilder;

  /// When true, the own-vehicle position is shown via Mapbox's native
  /// location puck (rendered by the map engine itself, in lockstep with
  /// panning/zooming) instead of a Flutter overlay reprojected on every
  /// camera change. [vehicleBuilder] is ignored in this mode. Only valid
  /// when the vehicle being shown is the device's own real GPS position —
  /// the native puck cannot represent an arbitrary/replayed position.
  final bool useNativeLocationPuck;

  @override
  State<MapboxTripMapView> createState() => _MapboxTripMapViewState();
}

class _MapboxTripMapViewState extends State<MapboxTripMapView> {
  double _currentHeading = 0.0;
  MapCoordinate? _currentPos;
  Offset? _freeMarkerPixel;
  final Map<String, Offset> _customMarkerPixels = {};
  bool _isUpdatingMarkers = false;
  bool _isGesturing = false;

  @override
  void initState() {
    super.initState();
    final effectiveTheme =
        widget.vehicleBuilder != null &&
            !widget.useNativeLocationPuck &&
            widget.theme.showLocationPuck
        ? widget.theme.copyWith(showLocationPuck: false)
        : widget.theme;
    widget.adapter.setTheme(effectiveTheme);
    if (widget.route.isNotEmpty) {
      widget.adapter.setRoute(widget.route);
    }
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
    // While the user is actively panning/zooming, the native gesture already
    // drives smooth rendering of the base map; throttle marker-position
    // rebuilds more aggressively so they don't compete with it for frame time.
    final throttle = _isGesturing
        ? const Duration(milliseconds: 50)
        : const Duration(milliseconds: 16);
    _throttleTimer = Timer(throttle, () {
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
    final hasCustomVehicle =
        widget.vehicleBuilder != null &&
        !widget.useNativeLocationPuck &&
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
    final effectiveTheme =
        widget.vehicleBuilder != null &&
            !widget.useNativeLocationPuck &&
            widget.theme.showLocationPuck
        ? widget.theme.copyWith(showLocationPuck: false)
        : widget.theme;
    if (effectiveTheme != oldWidget.theme) {
      widget.adapter.setTheme(effectiveTheme);
    }
    if (widget.route != oldWidget.route) {
      widget.adapter.setRoute(widget.route);
    }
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
    if (customMarkerCoordinatesChanged(
      oldWidget.customMarkers,
      widget.customMarkers,
    )) {
      // Custom markers are Flutter overlays, so Mapbox does not reposition
      // them when their coordinates change. Reproject without waiting for a
      // camera event while retaining the existing camera-update throttle.
      _scheduleMarkerUpdate();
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
            // Mapbox Vector Map Widget — native gestures unblocked if interactive
            Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) {
                if (widget.theme.isInteractive) {
                  _isGesturing = true;
                  widget.adapter.stopFollowing();
                  widget.onGesture?.call();
                }
              },
              onPointerUp: (_) => _isGesturing = false,
              onPointerCancel: (_) => _isGesturing = false,
              child: mb.MapWidget(
                key: const ValueKey('triprank_mapbox_map'),
                styleUri: widget.styleUri ?? widget.theme.darkStyleUri,
                gestureRecognizers: widget.theme.isInteractive
                    ? const <Factory<OneSequenceGestureRecognizer>>{
                        Factory<OneSequenceGestureRecognizer>(
                          EagerGestureRecognizer.new,
                        ),
                      }
                    : const <Factory<OneSequenceGestureRecognizer>>{},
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
                  if (widget.vehicleBuilder != null &&
                      !widget.useNativeLocationPuck) {
                    try {
                      mapboxMap.location.updateSettings(
                        mb.LocationComponentSettings(enabled: false),
                      );
                    } catch (_) {}
                  }
                  if (widget.route.isNotEmpty) {
                    widget.adapter.setRoute(widget.route);
                  }
                  _updateFreeMarkerPosition();
                  if (widget.cameraMode != MapCameraMode.free &&
                      effectiveVehicle != null) {
                    widget.adapter.followVehicle(
                      followHeading:
                          widget.cameraMode == MapCameraMode.followHeading,
                    );
                  }
                },
                onStyleLoadedListener: (mb.StyleLoadedEventData data) {
                  widget.adapter.notifyStyleLoaded();
                  if (widget.route.isNotEmpty) {
                    widget.adapter.setRoute(widget.route);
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
                  final camera = cameraChangedEventData.cameraState;
                  widget.onCameraChanged?.call(
                    MapCameraState(
                      center: MapCoordinate(
                        camera.center.coordinates.lat.toDouble(),
                        camera.center.coordinates.lng.toDouble(),
                      ),
                      zoom: camera.zoom,
                      bearing: camera.bearing,
                      pitch: camera.pitch,
                    ),
                  );
                },
              ),
            ),

            // Custom markers (e.g. Friends live locations)
            for (final marker in widget.customMarkers)
              if (_customMarkerPixels.containsKey(marker.id))
                Positioned(
                  left:
                      _customMarkerPixels[marker.id]!.dx - (marker.width / 2.0),
                  top:
                      _customMarkerPixels[marker.id]!.dy -
                      (marker.height / 2.0),
                  width: marker.width,
                  height: marker.height,
                  child: marker.child,
                ),

            // Mapbox already renders the live location puck. Only add a Flutter
            // overlay when the caller explicitly supplies a custom vehicle and
            // isn't using the native puck instead (see useNativeLocationPuck).
            if (effectiveVehicle != null &&
                isFollowing &&
                widget.vehicleBuilder != null &&
                !widget.useNativeLocationPuck)
              Positioned(
                top: targetY - 60.0,
                left: (constraints.maxWidth / 2.0) - 60.0,
                width: 120.0,
                height: 120.0,
                child: IgnorePointer(
                  child: Center(
                    child: widget.vehicleBuilder!(context, effectiveVehicle),
                  ),
                ),
              ),

            // Live vehicle marker overlay when user is exploring with a custom vehicle builder
            if (effectiveVehicle != null &&
                !isFollowing &&
                widget.vehicleBuilder != null &&
                !widget.useNativeLocationPuck)
              Positioned(
                top: (_freeMarkerPixel?.dy ?? targetY) - 60.0,
                left:
                    (_freeMarkerPixel != null
                        ? _freeMarkerPixel!.dx
                        : (constraints.maxWidth / 2.0)) -
                    60.0,
                width: 120.0,
                height: 120.0,
                child: IgnorePointer(
                  child: Center(
                    child: widget.vehicleBuilder!(context, effectiveVehicle),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

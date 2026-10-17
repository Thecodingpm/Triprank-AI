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

// Mapbox's world size at a given zoom is 512 * 2^zoom (the 512px reference
// tile size used throughout mapbox-gl-native/-js), independent of this app.
double _mercatorWorldSize(double zoom) => 512.0 * math.pow(2.0, zoom);

double _mercatorX(double lngDeg) => (lngDeg + 180.0) / 360.0;

double _mercatorY(double latDeg) {
  final latRad = latDeg * math.pi / 180.0;
  return 0.5 - math.log(math.tan(math.pi / 4.0 + latRad / 2.0)) / (2.0 * math.pi);
}

/// Projects [coordinate] to a screen offset using only the camera state the
/// SDK already hands us synchronously on every frame (no platform-channel
/// round trip) — this is what keeps custom markers in lockstep with the
/// native map during a pan/zoom/rotate gesture instead of visibly lagging a
/// frame or two behind it, which read as jitter during fast panning.
/// Returns null when the camera is tilted (`pitch` != 0): the flat Mercator
/// projection below doesn't account for perspective, so callers should fall
/// back to the async `pixelForCoordinate` path in that case.
@visibleForTesting
Offset? projectMercatorCoordinate({
  required MapCoordinate coordinate,
  required double centerLng,
  required double centerLat,
  required double zoom,
  required double bearingDeg,
  required double pitchDeg,
  required double viewportWidth,
  required double viewportHeight,
  double verticalAnchorOffset = 0.0,
}) {
  if (pitchDeg.abs() > 0.5) return null;

  final worldSize = _mercatorWorldSize(zoom);
  final markerWorldX = _mercatorX(coordinate.longitude) * worldSize;
  final markerWorldY = _mercatorY(coordinate.latitude) * worldSize;
  final centerWorldX = _mercatorX(centerLng) * worldSize;
  final centerWorldY = _mercatorY(centerLat) * worldSize;

  var dxWorld = markerWorldX - centerWorldX;
  final dyWorld = markerWorldY - centerWorldY;
  // Shortest path across the antimeridian rather than the long way around.
  if (dxWorld > worldSize / 2.0) dxWorld -= worldSize;
  if (dxWorld < -worldSize / 2.0) dxWorld += worldSize;

  final bearingRad = bearingDeg * math.pi / 180.0;
  final cosB = math.cos(bearingRad);
  final sinB = math.sin(bearingRad);
  final screenDx = dxWorld * cosB - dyWorld * sinB;
  final screenDy = dxWorld * sinB + dyWorld * cosB;

  return Offset(
    viewportWidth / 2.0 + screenDx,
    viewportHeight / 2.0 + verticalAnchorOffset + screenDy,
  );
}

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
  // Marker screen positions live in their own ValueNotifiers rather than
  // State fields driven by setState: during a gesture these update on
  // every single camera-change tick, and routing that through setState
  // would rebuild this whole widget's LayoutBuilder/Stack (including the
  // MapWidget's subtree) every tick. ValueListenableBuilder below scopes
  // the rebuild to just the small marker overlay instead.
  final ValueNotifier<Offset?> _freeMarkerPixelNotifier =
      ValueNotifier<Offset?>(null);
  final ValueNotifier<Map<String, Offset>> _customMarkerPixelsNotifier =
      ValueNotifier<Map<String, Offset>>(const {});
  bool _isUpdatingMarkers = false;
  mb.CameraState? _liveCameraState;
  Size? _lastViewportSize;
  double _lastVerticalAnchorOffset = 0.0;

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
    _freeMarkerPixelNotifier.dispose();
    _customMarkerPixelsNotifier.dispose();
    widget.adapter.detachMapboxMap();
    super.dispose();
  }

  void _scheduleMarkerUpdate() {
    if (!mounted) return;
    if (_throttleTimer?.isActive == true) {
      _pendingMarkerUpdate = true;
      return;
    }
    // _syncProjectMarkers() (called alongside this on every camera-change
    // tick) is what actually keeps markers in lockstep with the map now —
    // this async, platform-channel-based path only needs to run often
    // enough to correct any drift (e.g. a tilted camera, where the sync
    // projection bails out) or supply the first position before any camera
    // event has fired. No need for it to chase the frame rate anymore.
    const throttle = Duration(milliseconds: 200);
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
        if (nextFreePixel != null) {
          _freeMarkerPixelNotifier.value = nextFreePixel;
        }
        if (nextCustomPixels.isNotEmpty) {
          _customMarkerPixelsNotifier.value = {
            ..._customMarkerPixelsNotifier.value,
            ...nextCustomPixels,
          };
        }
      }
      _isUpdatingMarkers = false;
      if (_pendingMarkerUpdate && mounted) {
        _pendingMarkerUpdate = false;
        _scheduleMarkerUpdate();
      }
    });
  }

  /// Recomputes every custom marker's (and the free vehicle marker's)
  /// screen position purely from cached state — no platform channel call —
  /// so it's cheap enough to run on every single camera-change tick during
  /// a gesture. Falls back to leaving positions as-is (the async path will
  /// correct them) when the camera is tilted or we don't have everything
  /// we need yet.
  void _syncProjectMarkers() {
    final camera = _liveCameraState;
    final viewport = _lastViewportSize;
    if (camera == null || viewport == null || !mounted) return;

    final centerLng = camera.center.coordinates.lng.toDouble();
    final centerLat = camera.center.coordinates.lat.toDouble();

    final hasCustomVehicle =
        widget.vehicleBuilder != null &&
        !widget.useNativeLocationPuck &&
        !widget.adapter.isFollowing &&
        _currentPos != null;

    Offset? nextFreePixel;
    if (hasCustomVehicle) {
      nextFreePixel = projectMercatorCoordinate(
        coordinate: _currentPos!,
        centerLng: centerLng,
        centerLat: centerLat,
        zoom: camera.zoom,
        bearingDeg: camera.bearing,
        pitchDeg: camera.pitch,
        viewportWidth: viewport.width,
        viewportHeight: viewport.height,
        verticalAnchorOffset: _lastVerticalAnchorOffset,
      );
    }

    final nextCustomPixels = <String, Offset>{};
    for (final marker in widget.customMarkers) {
      final projected = projectMercatorCoordinate(
        coordinate: marker.coordinate,
        centerLng: centerLng,
        centerLat: centerLat,
        zoom: camera.zoom,
        bearingDeg: camera.bearing,
        pitchDeg: camera.pitch,
        viewportWidth: viewport.width,
        viewportHeight: viewport.height,
        verticalAnchorOffset: _lastVerticalAnchorOffset,
      );
      if (projected != null) {
        nextCustomPixels[marker.id] = projected;
      }
    }

    if (nextFreePixel == null && nextCustomPixels.isEmpty) return;

    if (nextFreePixel != null) {
      _freeMarkerPixelNotifier.value = nextFreePixel;
    }
    if (nextCustomPixels.isNotEmpty) {
      _customMarkerPixelsNotifier.value = {
        ..._customMarkerPixelsNotifier.value,
        ...nextCustomPixels,
      };
    }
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
      // them when their coordinates change. The camera hasn't moved, so
      // reproject synchronously from the cached camera state when we have
      // one instead of waiting on a platform-channel round trip; otherwise
      // fall back to the async path (also retains the existing throttle).
      _syncProjectMarkers();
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
        // Cached for the synchronous per-frame projection in
        // onCameraChangeListener/didUpdateWidget — viewport size and padding
        // essentially never change mid-gesture, so this stays valid without
        // needing to thread constraints through those callbacks.
        _lastViewportSize = constraints.biggest;
        _lastVerticalAnchorOffset = dy;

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
                  widget.adapter.stopFollowing();
                  widget.onGesture?.call();
                }
              },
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
                  final camera = cameraChangedEventData.cameraState;
                  _liveCameraState = camera;
                  if (!widget.adapter.isFollowing) {
                    // Synchronous projection from the camera state the SDK
                    // just handed us keeps markers in lockstep with the map
                    // on every frame; the async path still runs underneath
                    // as a periodic correction (e.g. for tilted camera,
                    // where the flat projection above bails out).
                    _syncProjectMarkers();
                    _scheduleMarkerUpdate();
                  }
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

            // Custom markers (e.g. Friends live locations). Scoped to its
            // own ValueListenableBuilder so a position update repaints only
            // this small subtree, not the whole map view, on every tick.
            ValueListenableBuilder<Map<String, Offset>>(
              valueListenable: _customMarkerPixelsNotifier,
              builder: (context, pixels, _) => Stack(
                children: [
                  for (final marker in widget.customMarkers)
                    if (pixels.containsKey(marker.id))
                      Positioned(
                        left: pixels[marker.id]!.dx - (marker.width / 2.0),
                        top: pixels[marker.id]!.dy - (marker.height / 2.0),
                        width: marker.width,
                        height: marker.height,
                        child: marker.child,
                      ),
                ],
              ),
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

            // Live vehicle marker overlay when user is exploring with a
            // custom vehicle builder. Same ValueListenableBuilder scoping
            // as the custom markers above.
            if (effectiveVehicle != null &&
                !isFollowing &&
                widget.vehicleBuilder != null &&
                !widget.useNativeLocationPuck)
              ValueListenableBuilder<Offset?>(
                valueListenable: _freeMarkerPixelNotifier,
                builder: (context, freeMarkerPixel, _) => Positioned(
                  top: (freeMarkerPixel?.dy ?? targetY) - 60.0,
                  left:
                      (freeMarkerPixel != null
                          ? freeMarkerPixel.dx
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
              ),
          ],
        );
      },
    );
  }
}

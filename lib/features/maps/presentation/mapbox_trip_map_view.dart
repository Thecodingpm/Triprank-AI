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
  return 0.5 -
      math.log(math.tan(math.pi / 4.0 + latRad / 2.0)) / (2.0 * math.pi);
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

  /// Per-point speed (km/h), one entry per [route] point. Used only when
  /// [theme] sets `speedColorBands`; ignored otherwise.
  final List<double>? routeSpeedsKmh;

  /// Per-point route colors (one per [route] point); see
  /// [ITripMapController.setRoute].
  final List<Color>? routePointColors;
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
    this.routeSpeedsKmh,
    this.routePointColors,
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
    this.nativeMarkers = const [],
    this.vehicleBuilder,
    this.useNativeLocationPuck = false,
  });

  final List<MapCustomMarker> customMarkers;

  /// Markers placed on the map engine's own native annotation layer rather
  /// than as Flutter overlays. See [NativeMapMarker].
  final List<NativeMapMarker> nativeMarkers;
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
  // Two different reasons move a marker's pixel position, and they need
  // opposite treatment: a camera pan/zoom/rotate must reproject the marker
  // instantly, every frame, or it visibly swims relative to the map as you
  // drag (this is the standard split used by live-tracking map SDKs —
  // camera-driven repositioning is instant, data-driven repositioning
  // interpolates). A new GPS/presence fix arriving while the camera is
  // still should instead animate smoothly, since snapping straight to a
  // noisy raw fix makes a stationary marker jitter on every update.
  bool _nextMarkerUpdateIsDataDriven = false;
  bool _isUpdatingMarkers = false;
  // Bumped on every camera-change tick (pan/zoom/rotate); lets an in-flight
  // async position correction detect it's now stale. See
  // _updateFreeMarkerPosition.
  int _cameraGeneration = 0;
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
      widget.adapter.setRoute(
        widget.route,
        speedsKmh: widget.routeSpeedsKmh,
        pointColors: widget.routePointColors,
      );
    }
    _currentHeading = widget.vehicleState?.bearing ?? 0.0;
    _currentPos = widget.vehicleState?.position;
  }

  bool _pendingMarkerUpdate = false;
  Timer? _throttleTimer;

  // Native annotations (see NativeMapMarker): the map engine itself owns
  // their on-screen position every frame, so there's no reprojection, no
  // sync/async race, and no follow->explore transition seam to get wrong —
  // the same reason the real GPS puck has never glitched in any of this.
  mb.PointAnnotationManager? _nativeAnnotationManager;
  Future<mb.PointAnnotationManager>? _nativeAnnotationManagerFuture;
  final Map<String, mb.PointAnnotation> _nativeAnnotationsById = {};
  final Map<String, NativeMapMarker> _lastAppliedNativeMarkers = {};
  bool _syncingNativeMarkers = false;
  bool _nativeMarkersSyncPending = false;
  mb.Cancelable? _nativeTapSubscription;

  // Where each native marker is currently drawn, which lags its target while
  // a glide is running. A new fix glides from here so a retarget mid-glide
  // never snaps backwards.
  final Map<String, MapCoordinate> _nativeDisplayedCoordinates = {};
  final Map<String, Timer> _nativeGlideTimers = {};
  static const int _glideSteps = 16;
  static const Duration _glideFrame = Duration(milliseconds: 60);
  // Beyond this, a position change is a teleport (rejoin, mock toggle), not
  // movement worth animating across the map.
  static const double _maxGlideMeters = 2000;

  Future<mb.PointAnnotationManager> _createNativeAnnotationManager(
    mb.MapboxMap map,
  ) async {
    final manager = await map.annotations.createPointAnnotationManager();
    // Route trail layers are inserted below this one so markers (including
    // the user's own vehicle) are never painted over by the trail.
    widget.adapter.annotationLayerHint = manager.id;
    // Default symbol collision hides one of two pins that overlap — exactly
    // the case of two friends parked or driving side by side.
    try {
      await manager.setIconAllowOverlap(true);
      await manager.setIconIgnorePlacement(true);
    } catch (_) {}
    _nativeTapSubscription = manager.tapEvents(onTap: _onNativeMarkerTapped);
    return manager;
  }

  void _onNativeMarkerTapped(mb.PointAnnotation tapped) {
    final markerId = _nativeAnnotationsById.entries
        .where((e) => e.value.id == tapped.id)
        .map((e) => e.key)
        .firstOrNull;
    if (markerId == null) return;
    for (final marker in widget.nativeMarkers) {
      if (marker.id == markerId) {
        marker.onTap?.call();
        return;
      }
    }
  }

  static double _approxMeters(MapCoordinate a, MapCoordinate b) {
    const metersPerDegree = 111320.0;
    final dLat = (a.latitude - b.latitude) * metersPerDegree;
    final dLng =
        (a.longitude - b.longitude) *
        metersPerDegree *
        math.cos(a.latitude * math.pi / 180.0);
    return math.sqrt(dLat * dLat + dLng * dLng);
  }

  void _cancelGlide(String id) => _nativeGlideTimers.remove(id)?.cancel();

  void _glideNativeMarker(String id, MapCoordinate from, MapCoordinate to) {
    _cancelGlide(id);
    var step = 0;
    var inFlight = false;
    late final Timer timer;
    timer = Timer.periodic(_glideFrame, (_) async {
      // Skip a frame rather than queue platform calls if the last one is
      // still in flight.
      if (inFlight) return;
      final annotation = _nativeAnnotationsById[id];
      final manager = _nativeAnnotationManager;
      if (!mounted || annotation == null || manager == null) {
        timer.cancel();
        return;
      }
      step++;
      final t = Curves.easeOutCubic.transform(
        math.min(1.0, step / _glideSteps),
      );
      final current = MapCoordinate(
        from.latitude + (to.latitude - from.latitude) * t,
        from.longitude + (to.longitude - from.longitude) * t,
      );
      annotation.geometry = mb.Point(
        coordinates: mb.Position(current.longitude, current.latitude),
      );
      _nativeDisplayedCoordinates[id] = current;
      if (step >= _glideSteps) {
        timer.cancel();
        if (identical(_nativeGlideTimers[id], timer)) {
          _nativeGlideTimers.remove(id);
        }
      }
      inFlight = true;
      try {
        await manager.update(annotation);
      } catch (_) {
      } finally {
        inFlight = false;
      }
    });
    _nativeGlideTimers[id] = timer;
  }

  // Live rotation (e.g. device compass) for a native marker is pushed
  // directly here rather than through a full widget rebuild — same
  // throttling the native GPS puck's own bearing push uses (1°, ~80ms),
  // since iconRotate is cheap but a live sensor can still fire far faster
  // than that's worth applying.
  final Map<String, ValueListenable<double>> _nativeRotationSources = {};
  final Map<String, VoidCallback> _nativeRotationListeners = {};
  final Map<String, double> _lastPushedRotationDeg = {};
  final Map<String, DateTime> _lastRotationPushAt = {};
  final Map<String, bool> _rotationPushInFlight = {};
  final Map<String, double> _pendingRotationDeg = {};

  void _ensureRotationSubscription(NativeMapMarker marker) {
    final listenable = marker.rotationListenable;
    final current = _nativeRotationSources[marker.id];
    if (listenable == null) {
      _unsubscribeRotation(marker.id);
      return;
    }
    if (identical(current, listenable)) return;
    _unsubscribeRotation(marker.id);
    void listener() => _pushRotation(marker.id, listenable.value);
    listenable.addListener(listener);
    _nativeRotationSources[marker.id] = listenable;
    _nativeRotationListeners[marker.id] = listener;
  }

  void _unsubscribeRotation(String id) {
    final listener = _nativeRotationListeners.remove(id);
    final source = _nativeRotationSources.remove(id);
    if (listener != null && source != null) source.removeListener(listener);
    _lastPushedRotationDeg.remove(id);
    _lastRotationPushAt.remove(id);
    _rotationPushInFlight.remove(id);
    _pendingRotationDeg.remove(id);
  }

  Future<void> _pushRotation(String id, double headingDeg) async {
    final now = DateTime.now();
    final last = _lastPushedRotationDeg[id];
    final delta = last == null
        ? 999.0
        : VehicleMarkerHelper.angularDistance(last, headingDeg).abs();
    final lastPush = _lastRotationPushAt[id];
    if (delta < 1.0 &&
        lastPush != null &&
        now.difference(lastPush).inMilliseconds < 80) {
      return;
    }
    if (_rotationPushInFlight[id] == true) {
      _pendingRotationDeg[id] = headingDeg;
      return;
    }
    final annotation = _nativeAnnotationsById[id];
    final manager = _nativeAnnotationManager;
    if (annotation == null || manager == null) return;

    _lastPushedRotationDeg[id] = headingDeg;
    _lastRotationPushAt[id] = now;
    _rotationPushInFlight[id] = true;
    try {
      annotation.iconRotate = headingDeg;
      await manager.update(annotation);
    } catch (_) {
    } finally {
      _rotationPushInFlight[id] = false;
    }
    final pending = _pendingRotationDeg.remove(id);
    if (pending != null) {
      unawaited(_pushRotation(id, pending));
    }
  }

  Future<void> _syncNativeMarkers() async {
    if (_syncingNativeMarkers) {
      _nativeMarkersSyncPending = true;
      return;
    }
    final mbMap = widget.adapter.mapboxMapInstance;
    if (mbMap == null) return;
    if (widget.nativeMarkers.isEmpty && _nativeAnnotationManager == null) {
      return;
    }
    _syncingNativeMarkers = true;
    try {
      _nativeAnnotationManagerFuture ??= _createNativeAnnotationManager(mbMap);
      final manager = await _nativeAnnotationManagerFuture!;
      if (!mounted) return;
      _nativeAnnotationManager = manager;

      final desired = {for (final m in widget.nativeMarkers) m.id: m};

      for (final id
          in _nativeAnnotationsById.keys
              .where((id) => !desired.containsKey(id))
              .toList()) {
        final annotation = _nativeAnnotationsById.remove(id);
        _lastAppliedNativeMarkers.remove(id);
        _unsubscribeRotation(id);
        _cancelGlide(id);
        _nativeDisplayedCoordinates.remove(id);
        if (annotation != null) {
          try {
            await manager.delete(annotation);
          } catch (_) {}
        }
      }

      for (final marker in desired.values) {
        _ensureRotationSubscription(marker);
        final last = _lastAppliedNativeMarkers[marker.id];
        if (last == marker) continue;
        final point = mb.Point(
          coordinates: mb.Position(
            marker.coordinate.longitude,
            marker.coordinate.latitude,
          ),
        );
        final existing = _nativeAnnotationsById[marker.id];
        try {
          if (existing == null) {
            final created = await manager.create(
              mb.PointAnnotationOptions(
                geometry: point,
                image: marker.image,
                iconSize: marker.iconSize,
                iconRotate: marker.rotationDeg,
              ),
            );
            if (!mounted) return;
            _nativeAnnotationsById[marker.id] = created;
            _nativeDisplayedCoordinates[marker.id] = marker.coordinate;
          } else {
            existing.image = marker.image;
            existing.iconSize = marker.iconSize;
            existing.iconRotate = marker.rotationDeg;
            final from = _nativeDisplayedCoordinates[marker.id];
            final glide =
                marker.glide &&
                from != null &&
                from != marker.coordinate &&
                _approxMeters(from, marker.coordinate) <= _maxGlideMeters;
            if (glide) {
              await manager.update(existing);
              _glideNativeMarker(marker.id, from, marker.coordinate);
            } else {
              _cancelGlide(marker.id);
              existing.geometry = point;
              _nativeDisplayedCoordinates[marker.id] = marker.coordinate;
              await manager.update(existing);
            }
          }
          _lastAppliedNativeMarkers[marker.id] = marker;
        } catch (_) {}
      }
    } finally {
      _syncingNativeMarkers = false;
      if (_nativeMarkersSyncPending && mounted) {
        _nativeMarkersSyncPending = false;
        unawaited(_syncNativeMarkers());
      }
    }
  }

  @override
  void dispose() {
    _throttleTimer?.cancel();
    _isUpdatingMarkers = false;
    _pendingMarkerUpdate = false;
    _freeMarkerPixelNotifier.dispose();
    _customMarkerPixelsNotifier.dispose();
    for (final id in _nativeRotationSources.keys.toList()) {
      _unsubscribeRotation(id);
    }
    for (final timer in _nativeGlideTimers.values) {
      timer.cancel();
    }
    _nativeGlideTimers.clear();
    _nativeTapSubscription?.cancel();
    final mbMap = widget.adapter.mapboxMapInstance;
    final manager = _nativeAnnotationManager;
    if (mbMap != null && manager != null) {
      try {
        mbMap.annotations.removeAnnotationManager(manager);
      } catch (_) {}
    }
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
    // tick) is what actually keeps markers in lockstep with the map for a
    // flat (pitch ~0) camera. But it bails out entirely for a tilted camera
    // (the flat Mercator projection can't account for perspective), which
    // is the camera TripRank actually drives with while recording — so for
    // a tilted camera this async path isn't an occasional drift correction,
    // it's the ONLY thing moving the marker. A 200ms throttle against a
    // 60fps gesture reads as the marker visibly snapping/jumping instead of
    // tracking smoothly. Run it near frame-rate while tilted; the slower
    // throttle is fine once flat, since the sync path is doing the real work.
    final isTilted = (_liveCameraState?.pitch ?? 0).abs() > 0.5;
    final throttle = isTilted
        ? const Duration(milliseconds: 16)
        : const Duration(milliseconds: 200);
    _throttleTimer = Timer(throttle, () {
      if (!mounted) return;
      _updateFreeMarkerPosition();
    });
  }

  // While following, the vehicle marker is drawn locked to the screen
  // center (the camera itself recenters on it, no reprojection involved).
  // The instant a gesture cancels following, rendering switches to the
  // reprojected _freeMarkerPixelNotifier — if that notifier's last value
  // doesn't already match where the marker was visually sitting, the swap
  // itself is a visible snap. Seed it to the same center point right as
  // following stops so the switch is invisible.
  void _seedFreeMarkerAtScreenCenter() {
    final size = _lastViewportSize;
    if (size == null) return;
    _freeMarkerPixelNotifier.value = Offset(
      size.width / 2.0,
      size.height / 2.0 + _lastVerticalAnchorOffset,
    );
  }

  void _updateFreeMarkerPosition() {
    if (!mounted) return;
    if (_isUpdatingMarkers) {
      _pendingMarkerUpdate = true;
      return;
    }

    final mbMap = widget.adapter.mapboxMapInstance;
    if (mbMap == null) return;

    // This platform-channel round trip can resolve after several more
    // camera-change ticks have already moved the map further (common
    // mid-drag). Applying it then would snap the marker back to a stale
    // position for a frame, reading as a jittery "moves left, right, top"
    // glitch while panning. Capture the camera's current generation and
    // drop the result if a newer camera update has already landed.
    final requestedGeneration = _cameraGeneration;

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
      final isStale = requestedGeneration != _cameraGeneration;
      if (mounted && !isStale) {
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
    if (widget.route != oldWidget.route ||
        widget.routeSpeedsKmh != oldWidget.routeSpeedsKmh ||
        widget.routePointColors != oldWidget.routePointColors) {
      widget.adapter.setRoute(
        widget.route,
        speedsKmh: widget.routeSpeedsKmh,
        pointColors: widget.routePointColors,
      );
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
      _nextMarkerUpdateIsDataDriven = true;
      _syncProjectMarkers();
      _scheduleMarkerUpdate();
    }
    if (!listEquals(widget.nativeMarkers, oldWidget.nativeMarkers)) {
      unawaited(_syncNativeMarkers());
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
            // Mapbox Vector Map Widget — native gestures unblocked if interactive.
            // Follow-mode is dropped from onScrollListener/onZoomListener
            // below once an actual pan/pinch is confirmed, not from here:
            // onPointerDown fires for every touch, including a tap that
            // never turns into a drag (e.g. tapping a marker or an overlay
            // button), which was stopping the camera from following the
            // car on a plain tap.
            Listener(
              behavior: HitTestBehavior.translucent,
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
                    widget.adapter.setRoute(
                      widget.route,
                      speedsKmh: widget.routeSpeedsKmh,
                      pointColors: widget.routePointColors,
                    );
                  }
                  _updateFreeMarkerPosition();
                  if (widget.nativeMarkers.isNotEmpty) {
                    unawaited(_syncNativeMarkers());
                  }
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
                    widget.adapter.setRoute(
                      widget.route,
                      speedsKmh: widget.routeSpeedsKmh,
                      pointColors: widget.routePointColors,
                    );
                  }
                },
                onScrollListener: (_) {
                  final wasFollowing = widget.adapter.isFollowing;
                  widget.adapter.stopFollowing();
                  if (wasFollowing) _seedFreeMarkerAtScreenCenter();
                  widget.onGesture?.call();
                  _nextMarkerUpdateIsDataDriven = false;
                  _cameraGeneration++;
                  // See onCameraChangeListener: don't chase a tilted camera
                  // mid-gesture, onMapIdleListener corrects it once settled.
                  if ((_liveCameraState?.pitch ?? 0).abs() <= 0.5) {
                    _scheduleMarkerUpdate();
                  }
                },
                onZoomListener: (_) {
                  final wasFollowing = widget.adapter.isFollowing;
                  widget.adapter.stopFollowing();
                  if (wasFollowing) _seedFreeMarkerAtScreenCenter();
                  widget.onGesture?.call();
                  _nextMarkerUpdateIsDataDriven = false;
                  _cameraGeneration++;
                  if ((_liveCameraState?.pitch ?? 0).abs() <= 0.5) {
                    _scheduleMarkerUpdate();
                  }
                },
                onCameraChangeListener: (cameraChangedEventData) {
                  final camera = cameraChangedEventData.cameraState;
                  _liveCameraState = camera;
                  if (!widget.adapter.isFollowing) {
                    // Synchronous projection from the camera state the SDK
                    // just handed us keeps markers in lockstep with the map
                    // on every frame — but only works for a flat (untilted)
                    // camera; it's a no-op otherwise (see
                    // projectMercatorCoordinate). For a tilted camera there
                    // is no correct per-frame fix without reimplementing
                    // Mapbox's 3D camera projection, which isn't safe to do
                    // without a way to visually verify pixel alignment
                    // against the real renderer. So: don't chase a tilted
                    // camera mid-gesture at all (that chase, via the async
                    // platform-channel path, is what reads as jumping) —
                    // freeze the marker where it is and let onMapIdleListener
                    // below apply one clean correction once the camera
                    // actually settles.
                    _nextMarkerUpdateIsDataDriven = false;
                    _cameraGeneration++;
                    _syncProjectMarkers();
                    final isTilted = camera.pitch.abs() > 0.5;
                    if (!isTilted) _scheduleMarkerUpdate();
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
                // The camera has stopped moving — the one moment a tilted
                // camera's marker position can be corrected properly instead
                // of chased frame-by-frame (see onCameraChangeListener).
                onMapIdleListener: (_) {
                  if (!widget.adapter.isFollowing) {
                    _nextMarkerUpdateIsDataDriven = false;
                    _cameraGeneration++;
                    _updateFreeMarkerPosition();
                  }
                },
              ),
            ),

            // Custom markers (e.g. Friends live locations). Scoped to its
            // own ValueListenableBuilder so a position update repaints only
            // this small subtree, not the whole map view, on every tick.
            ValueListenableBuilder<Map<String, Offset>>(
              valueListenable: _customMarkerPixelsNotifier,
              builder: (context, pixels, _) {
                // A camera pan/zoom/rotate must reposition instantly (zero
                // duration) or the marker visibly swims behind your finger
                // while dragging. A new GPS/presence fix arriving while the
                // camera is still animates smoothly instead, so a few
                // harmless metres of stationary GPS noise doesn't read as a
                // teleport. See _nextMarkerUpdateIsDataDriven above.
                final duration = _nextMarkerUpdateIsDataDriven
                    ? const Duration(milliseconds: 350)
                    : Duration.zero;
                return Stack(
                  children: [
                    for (final marker in widget.customMarkers)
                      if (pixels.containsKey(marker.id))
                        AnimatedPositioned(
                          key: ValueKey(marker.id),
                          duration: duration,
                          curve: Curves.easeOutCubic,
                          left: pixels[marker.id]!.dx - (marker.width / 2.0),
                          top: pixels[marker.id]!.dy - (marker.height / 2.0),
                          width: marker.width,
                          height: marker.height,
                          child: marker.child,
                        ),
                  ],
                );
              },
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

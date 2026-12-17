import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/glb_model_bounds.dart';
import '../domain/map_models.dart';
import '../domain/trip_map_controller.dart';
import '../domain/route_gradient.dart';
import '../domain/trip_map_theme.dart';
import 'map_puck_image_generator.dart';
import 'vehicle_marker_helper.dart';

// No real, continuously-recorded drive ever has two consecutive GPS fixes
// this far apart — recording samples every couple of seconds at normal
// driving speed. A gap past this is a signal glitch (or, in testing, a
// Developer Location teleport), not a road actually driven, so the route
// line breaks there instead of drawing a straight "as the crow flies"
// segment across it.
const double _routeSegmentBreakMeters = 1000.0;

// This car pack's `.glb` exports face this many degrees off from their
// direction of travel at `model-rotation: 0` (visually: pointing hard left
// of straight ahead) — the same fixed-offset correction Mapbox's own
// `location-indicator` examples apply for the same reason. Recalibrate if a
// model still looks rotated after this is applied.
const double _vehicleModelYawOffsetDegrees = 90.0;

double _normalizeDegrees(double degrees) => ((degrees % 360) + 360) % 360;

double _haversineMeters(MapCoordinate a, MapCoordinate b) {
  const earthRadiusMeters = 6371000.0;
  final lat1 = a.latitude * math.pi / 180.0;
  final lat2 = b.latitude * math.pi / 180.0;
  final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
  final dLng = (b.longitude - a.longitude) * math.pi / 180.0;
  final sinDLat = math.sin(dLat / 2);
  final sinDLng = math.sin(dLng / 2);
  final h =
      sinDLat * sinDLat + math.cos(lat1) * math.cos(lat2) * sinDLng * sinDLng;
  final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  return earthRadiusMeters * c;
}

/// Builds LineString/MultiLineString GeoJSON geometry from recorded route
/// points, splitting into separate segments wherever consecutive points are
/// implausibly far apart (see [_routeSegmentBreakMeters]) instead of
/// drawing one continuous line straight across the gap.
Map<String, dynamic> _routeLineGeometry(List<MapCoordinate> route) {
  final segments = <List<List<double>>>[];
  var current = <List<double>>[];
  for (var i = 0; i < route.length; i++) {
    final point = route[i];
    if (current.isNotEmpty &&
        _haversineMeters(route[i - 1], point) > _routeSegmentBreakMeters) {
      if (current.length >= 2) segments.add(current);
      current = [];
    }
    current.add([point.longitude, point.latitude]);
  }
  if (current.length >= 2) segments.add(current);

  if (segments.length <= 1) {
    return {
      'type': 'LineString',
      'coordinates': segments.isEmpty ? <List<double>>[] : segments.first,
    };
  }
  return {'type': 'MultiLineString', 'coordinates': segments};
}

/// Mapbox implementation of [ITripMapController].
///
/// Encapsulates all Mapbox SDK calls behind the provider-agnostic interface.
/// All methods are guarded with safe try/catch blocks so no SDK or network error
/// can ever disrupt trip recording.
class MapboxTripMapAdapter implements ITripMapController {
  mb.MapboxMap? _mapboxMap;
  final VoidCallback? onStateChanged;

  bool _isReady = false;
  MapCameraMode _cameraMode = MapCameraMode.free;
  bool _isFollowing = false;
  MapVehicleState? _lastVehicleState;
  final List<MapCoordinate> _route = [];
  List<double>? _routeSpeedsKmh;
  List<Color>? _routePointColors;

  // Default camera tuning for automotive follow mode
  double _currentZoom = 16.5;
  double _currentPitch = 45.0;
  double _currentBearing = 0.0;

  static const String routeSourceId = 'triprank_route_source';
  static const String routeLayerId = 'triprank_route_layer';
  static const String routeGlowLayerId = 'triprank_route_glow_layer';
  static const String startMarkerSourceId = 'triprank_start_marker_source';
  static const String startMarkerLayerId = 'triprank_start_marker_layer';
  static const String endMarkerSourceId = 'triprank_end_marker_source';
  static const String endMarkerLayerId = 'triprank_end_marker_layer';
  static const String vehicle3dSourceId = 'triprank_vehicle_3d_source';
  static const String vehicle3dLayerId = 'triprank_vehicle_3d_layer';
  static const String extraVehicles3dSourceId =
      'triprank_extra_vehicles_3d_source';
  static const String extraVehicles3dLayerId =
      'triprank_extra_vehicles_3d_layer';

  String? _vehicle3dModelAssetPath;
  String? _appliedVehicle3dModelAssetPath;
  bool _vehicle3dLayerAdded = false;
  bool _isUpdatingVehicle3d = false;
  bool _pendingVehicle3dUpdate = false;

  List<Extra3dVehicleMarker> _extraVehicles3d = const [];
  bool _extraVehicles3dLayerAdded = false;
  bool _isUpdatingExtraVehicles3d = false;
  bool _pendingExtraVehicles3dUpdate = false;
  final Set<String> _registeredExtraModelIds = {};

  bool _isStyleLoaded = false;
  bool get isStyleLoaded => _isStyleLoaded;

  TripMapTheme _theme = TripMapTheme.automotiveDark;

  MapboxTripMapAdapter({this.onStateChanged, TripMapTheme? theme}) {
    if (theme != null) _theme = theme;
  }

  void setTheme(TripMapTheme theme) {
    final oldTheme = _theme;
    _theme = theme;
    if (isReady && _isStyleLoaded && _mapboxMap != null) {
      if (_theme.hideLabels) {
        _hideMapLabels();
      }
      if (!identical(oldTheme.basemapConfig, _theme.basemapConfig)) {
        unawaited(_applyBasemapConfig());
      }
      try {
        _mapboxMap!.location.updateSettings(
          mb.LocationComponentSettings(
            enabled: _theme.showLocationPuck,
            pulsingEnabled:
                _theme.showLocationPuck && !_theme.useNavigationPointer,
            pulsingColor: _puckPulseColor,
            puckBearingEnabled: true,
            puckBearing: mb.PuckBearing.HEADING,
          ),
        );
      } catch (e) {
        debugPrint('[Mapbox] location updateSettings error: $e');
      }
      try {
        _mapboxMap!.scaleBar.updateSettings(
          mb.ScaleBarSettings(enabled: _theme.showScaleBar),
        );
      } catch (e) {
        debugPrint('[Mapbox] scaleBar error: $e');
      }
      try {
        _mapboxMap!.compass.updateSettings(
          mb.CompassSettings(enabled: _theme.showCompass),
        );
      } catch (e) {
        debugPrint('[Mapbox] compass error: $e');
      }
      try {
        _mapboxMap!.logo.updateSettings(
          mb.LogoSettings(
            enabled: _theme.showLogo,
            position: mb.OrnamentPosition.BOTTOM_LEFT,
            marginBottom: _theme.showLogo ? 4 : -200,
            marginLeft: _theme.showLogo ? 8 : -500,
          ),
        );
      } catch (e) {
        debugPrint('[Mapbox] logo error: $e');
      }
      try {
        _mapboxMap!.attribution.updateSettings(
          mb.AttributionSettings(
            enabled: _theme.showAttribution,
            position: mb.OrnamentPosition.BOTTOM_RIGHT,
            marginBottom: _theme.showAttribution ? 4 : -200,
            marginRight: _theme.showAttribution ? 8 : -500,
          ),
        );
      } catch (e) {
        debugPrint('[Mapbox] attribution error: $e');
      }
    }
    if (theme.useNavigationPointer != oldTheme.useNavigationPointer) {
      if (theme.useNavigationPointer) {
        _applyNavigationPointer();
      } else {
        _loadAndApplySavedPinIdentity();
      }
    }
  }

  Future<void> _applyBasemapConfig() async {
    final map = _mapboxMap;
    if (map == null) return;
    for (final entry in _theme.basemapConfig.entries) {
      try {
        await map.style.setStyleImportConfigProperty(
          'basemap',
          entry.key,
          entry.value,
        );
      } catch (e) {
        debugPrint('[Mapbox] basemap config ${entry.key} error: $e');
      }
    }
  }

  void notifyStyleLoaded() {
    _isStyleLoaded = true;
    if (_theme.basemapConfig.isNotEmpty) unawaited(_applyBasemapConfig());
    if (_mapboxMap != null) {
      try {
        _mapboxMap!.location.updateSettings(
          mb.LocationComponentSettings(
            enabled: _theme.showLocationPuck,
            pulsingEnabled:
                _theme.showLocationPuck && !_theme.useNavigationPointer,
            pulsingColor: _puckPulseColor,
            puckBearingEnabled: true,
            puckBearing: mb.PuckBearing.HEADING,
          ),
        );
      } catch (e) {
        debugPrint('[Mapbox] location notifyStyleLoaded error: $e');
      }
      try {
        _mapboxMap!.scaleBar.updateSettings(
          mb.ScaleBarSettings(enabled: _theme.showScaleBar),
        );
      } catch (e) {
        debugPrint('[Mapbox] scaleBar error: $e');
      }
      try {
        _mapboxMap!.compass.updateSettings(
          mb.CompassSettings(enabled: _theme.showCompass),
        );
      } catch (e) {
        debugPrint('[Mapbox] compass error: $e');
      }
      try {
        _mapboxMap!.logo.updateSettings(
          mb.LogoSettings(
            enabled: _theme.showLogo,
            position: mb.OrnamentPosition.BOTTOM_LEFT,
            marginBottom: _theme.showLogo ? 4 : -200,
            marginLeft: _theme.showLogo ? 8 : -500,
          ),
        );
      } catch (e) {
        debugPrint('[Mapbox] logo error: $e');
      }
      try {
        _mapboxMap!.attribution.updateSettings(
          mb.AttributionSettings(
            enabled: _theme.showAttribution,
            position: mb.OrnamentPosition.BOTTOM_RIGHT,
            marginBottom: _theme.showAttribution ? 4 : -200,
            marginRight: _theme.showAttribution ? 8 : -500,
          ),
        );
      } catch (e) {
        debugPrint('[Mapbox] attribution error: $e');
      }
    }
    if (_theme.hideLabels) {
      _hideMapLabels();
    }
    if (_theme.showLocationPuck) {
      if (_theme.useNavigationPointer) {
        _applyNavigationPointer();
      } else {
        _loadAndApplySavedPinIdentity();
      }
    }
    if (_route.length >= 2) {
      _updateRouteSource();
    }
    if (_vehicle3dModelAssetPath != null) {
      _scheduleVehicle3dUpdate();
    }
    if (_extraVehicles3d.isNotEmpty) {
      _scheduleExtraVehicles3dUpdate();
    }
    onStateChanged?.call();
  }

  // Silver, matching the graphite/silver puck images (SDK default is blue).
  static const int _puckPulseColor = 0xFFB8BEC8;

  /// Id of the native marker (annotation) layer, once one exists; the
  /// route trail is anchored below it.
  String? annotationLayerHint;

  bool _lastFollowHeading = false;
  mb.MapboxMap? get mapboxMapInstance => _mapboxMap;
  Uint8List? _customPuckBytes;
  Uint8List? _customConeBytes;

  void attachMapboxMap(mb.MapboxMap map) {
    _mapboxMap = map;
    _isReady = true;

    // Apply scale bar settings
    try {
      map.scaleBar.updateSettings(
        mb.ScaleBarSettings(enabled: _theme.showScaleBar),
      );
    } catch (e) {
      debugPrint('[Mapbox] scaleBar error: $e');
    }

    // Apply compass settings
    try {
      map.compass.updateSettings(
        mb.CompassSettings(enabled: _theme.showCompass),
      );
    } catch (e) {
      debugPrint('[Mapbox] compass error: $e');
    }

    // Apply gestures settings
    try {
      map.gestures.updateSettings(
        mb.GesturesSettings(
          rotateEnabled: _theme.isInteractive,
          pinchToZoomEnabled: _theme.isInteractive,
          scrollEnabled: _theme.isInteractive,
          simultaneousRotateAndPinchToZoomEnabled: _theme.isInteractive,
          pitchEnabled: _theme.isInteractive,
          doubleTapToZoomInEnabled: _theme.isInteractive,
          doubleTouchToZoomOutEnabled: _theme.isInteractive,
          quickZoomEnabled: _theme.isInteractive,
          pinchPanEnabled: _theme.isInteractive,
        ),
      );
    } catch (e) {
      debugPrint('[Mapbox] gestures settings error: $e');
    }

    // Configure unobtrusive logo and attribution placement
    try {
      map.logo.updateSettings(
        mb.LogoSettings(
          enabled: _theme.showLogo,
          position: mb.OrnamentPosition.BOTTOM_LEFT,
          marginBottom: _theme.showLogo ? 4 : -200,
          marginLeft: _theme.showLogo ? 8 : -500,
        ),
      );
      map.attribution.updateSettings(
        mb.AttributionSettings(
          enabled: _theme.showAttribution,
          position: mb.OrnamentPosition.BOTTOM_RIGHT,
          marginBottom: _theme.showAttribution ? 4 : -200,
          marginRight: _theme.showAttribution ? 8 : -500,
        ),
      );
    } catch (e) {
      debugPrint('[Mapbox] logo/attribution settings error: $e');
    }

    // Location component (puck)
    if (_theme.showLocationPuck) {
      try {
        map.location.updateSettings(
          mb.LocationComponentSettings(
            enabled: true,
            pulsingEnabled: false,
            puckBearingEnabled: true,
            puckBearing: mb.PuckBearing.HEADING,
            showAccuracyRing: false,
            locationPuck: mb.LocationPuck(
              locationPuck2D:
                  _customPuckBytes != null && _customConeBytes != null
                  ? mb.DefaultLocationPuck2D(
                      topImage: _customPuckBytes,
                      bearingImage: _customConeBytes,
                    )
                  : mb.DefaultLocationPuck2D(),
            ),
          ),
        );
      } catch (e) {
        debugPrint('[Mapbox] location settings error: $e');
      }
    } else {
      try {
        map.location.updateSettings(
          mb.LocationComponentSettings(enabled: false),
        );
      } catch (_) {}
    }

    debugPrint('[Mapbox] initialized');
    if (_isStyleLoaded) {
      _applyInitialRoute();
      if (_theme.hideLabels) {
        _hideMapLabels();
      }
    }

    if (_theme.showLocationPuck) {
      if (_theme.useNavigationPointer) {
        _applyNavigationPointer();
      } else {
        _loadAndApplySavedPinIdentity();
      }
    }
    onStateChanged?.call();
  }

  void detachMapboxMap() {
    _mapboxMap = null;
    _isReady = false;
    _isStyleLoaded = false;
    _startEndMarkersAdded = false;
    _vehicle3dLayerAdded = false;
    _extraVehicles3dLayerAdded = false;
    _registeredExtraModelIds.clear();
    _route.clear();
  }

  bool get isMapboxAttached => _mapboxMap != null;

  @override
  bool get isReady => _isReady && _mapboxMap != null;

  @override
  MapCameraMode get cameraMode => _cameraMode;

  @override
  bool get isFollowing => _isFollowing;

  List<MapCoordinate> get route => List.unmodifiable(_route);
  MapVehicleState? get vehicleState => _lastVehicleState;
  double get currentZoom => _currentZoom;
  double get currentPitch => _currentPitch;
  double get currentBearing => _currentBearing;

  @override
  Future<void> initialize() async {
    // Initialized when native MapWidget fires onMapCreated
  }

  @override
  void dispose() {
    _isReady = false;
    _mapboxMap = null;
    _route.clear();
    _customPuckBytes = null;
    _customConeBytes = null;
    _vehicle3dLayerAdded = false;
    _appliedVehicle3dModelAssetPath = null;
    _extraVehicles3dLayerAdded = false;
    _registeredExtraModelIds.clear();
  }

  EdgeInsets _viewportPadding = EdgeInsets.zero;
  EdgeInsets get viewportPadding => _viewportPadding;

  @override
  void setViewportPadding(EdgeInsets insets) {
    _viewportPadding = insets;
    if (_isFollowing && _lastVehicleState != null && isReady) {
      _animateToVehicle(
        _lastVehicleState!,
        followHeading: _cameraMode == MapCameraMode.followHeading,
      );
    }
  }

  mb.MbxEdgeInsets get _mapboxCameraPadding {
    // In Mapbox, camera center is placed at (H + top - bottom) / 2 = H/2 + (top - bottom)/2.
    // If dy = (insets.bottom - insets.top) / 2 is the desired downward shift from screen center,
    // we want (top - bottom) / 2 = dy => top - bottom = 2 * dy.
    final dy = (_viewportPadding.bottom - _viewportPadding.top) / 2.0;
    return mb.MbxEdgeInsets(
      top: dy > 0 ? 2 * dy : 0.0,
      bottom: dy < 0 ? 2 * (-dy) : 0.0,
      left: 0.0,
      right: 0.0,
    );
  }

  @override
  Future<void> setCamera(MapCameraState camera) async {
    if (!isReady) return;
    try {
      _currentZoom = camera.zoom;
      _currentPitch = camera.pitch;
      _currentBearing = camera.bearing;

      await _mapboxMap!.setCamera(
        mb.CameraOptions(
          center: mb.Point(
            coordinates: mb.Position(
              camera.center.longitude,
              camera.center.latitude,
            ),
          ),
          padding: _mapboxCameraPadding,
          zoom: camera.zoom,
          bearing: camera.bearing,
          pitch: camera.pitch,
        ),
      );
    } catch (e) {
      debugPrint('[Mapbox] setCamera error: $e');
    }
  }

  @override
  Future<void> followVehicle({
    double? zoom,
    double? pitch,
    double? bearing,
    bool followHeading = false,
  }) async {
    _isFollowing = true;
    _lastFollowHeading = followHeading;
    _cameraMode = followHeading
        ? MapCameraMode.followHeading
        : MapCameraMode.follow;
    debugPrint('[Map] follow enabled (mode: ${_cameraMode.name})');

    if (zoom != null) _currentZoom = zoom;
    if (pitch != null) _currentPitch = pitch;
    if (bearing != null) _currentBearing = bearing;

    _lastCameraCenter = null;
    _consecutiveImplausibleJumps = 0;
    if (_lastVehicleState != null && isReady) {
      await _animateToVehicle(_lastVehicleState!, followHeading: followHeading);
    }
    onStateChanged?.call();
  }

  @override
  void stopFollowing() {
    if (_isFollowing) {
      _isFollowing = false;
      _cameraMode = MapCameraMode.free;
      debugPrint('[Map] follow disabled by gesture');
      onStateChanged?.call();
    }
  }

  @override
  Future<void> recenter({double? zoom, double? pitch}) async {
    _lastCameraCenter = null;
    await followVehicle(
      zoom: zoom ?? _currentZoom,
      pitch: pitch ?? _currentPitch,
      followHeading: _lastFollowHeading,
    );
  }

  DateTime _lastCameraAnimate = DateTime.fromMillisecondsSinceEpoch(0);
  MapCoordinate? _lastCameraCenter;
  double _lastCameraBearing = 0.0;
  double _lastBearingDelta = 0.0;
  DateTime? _lastVehicleUpdateAt;
  int _consecutiveImplausibleJumps = 0;
  // Reject at most this many consecutive "implausible jump" samples before
  // trusting the new fix and resyncing — see the comment at the reject site.
  static const int _maxConsecutiveImplausibleJumps = 3;

  static double _approxMeters(MapCoordinate a, MapCoordinate b) {
    const metersPerDegree = 111320.0;
    final dLat = (a.latitude - b.latitude) * metersPerDegree;
    final dLon =
        (a.longitude - b.longitude) *
        metersPerDegree *
        math.cos(a.latitude * math.pi / 180.0);
    return math.sqrt(dLat * dLat + dLon * dLon);
  }

  @override
  Future<void> setRoute(
    List<MapCoordinate> points, {
    List<double>? speedsKmh,
    List<Color>? pointColors,
  }) async {
    // Avoid rebuilding/updating route if the route coordinates have not changed
    if (_route.length == points.length &&
        _route.isNotEmpty &&
        points.isNotEmpty &&
        listEquals(_routeSpeedsKmh, speedsKmh) &&
        listEquals(_routePointColors, pointColors)) {
      if (_route.first == points.first && _route.last == points.last) {
        return;
      }
    }
    _route.clear();
    _route.addAll(points);
    _routeSpeedsKmh = speedsKmh != null && speedsKmh.length == points.length
        ? speedsKmh
        : null;
    _routePointColors =
        pointColors != null && pointColors.length == points.length
        ? pointColors
        : null;
    if (isReady && _isStyleLoaded && _route.length >= 2) {
      await _updateRouteSource();
    } else if (isReady && _isStyleLoaded && _route.length < 2) {
      await _clearRouteSource();
    }
  }

  Future<void> _clearRouteSource() async {
    final map = _mapboxMap;
    if (map == null) return;
    try {
      final style = map.style;
      if (await style.styleSourceExists(routeSourceId)) {
        await style.setStyleSourceProperty(
          routeSourceId,
          'data',
          jsonEncode({
            'type': 'FeatureCollection',
            'features': <Map<String, dynamic>>[],
          }),
        );
      }
    } catch (e) {
      debugPrint('[Mapbox] clear route source error: $e');
    }
  }

  @override
  Future<void> appendRoutePoint(MapCoordinate point) async {
    _route.add(point);
    if (isReady && _isStyleLoaded && _route.length >= 2) {
      await _updateRouteSource();
    }
  }

  @override
  Future<void> setVehiclePosition(
    MapVehicleState vehicle, {
    bool instant = false,
  }) async {
    final now = DateTime.now();
    final updateIntervalMs = _lastVehicleUpdateAt == null
        ? 300
        : now.difference(_lastVehicleUpdateAt!).inMilliseconds;
    _lastVehicleUpdateAt = now;
    final rawDelta = VehicleMarkerHelper.angularDistance(
      _currentBearing,
      vehicle.bearing,
    );
    // Instantaneous direction change detection:
    // If user reverses steering/movement direction (e.g. right -> left or left -> right),
    // bypass exponential smoothing so the heading connects immediately to the input.
    final isDirectionReversal =
        (_lastBearingDelta > 1.5 && rawDelta < -1.5) ||
        (_lastBearingDelta < -1.5 && rawDelta > 1.5);
    if (rawDelta.abs() > 1.0) {
      _lastBearingDelta = rawDelta;
    }

    // Interpolated display frames have already smoothed the heading. Preserve
    // their exact bearing so the map, route, and Flutter puck share one clock.
    // An instant reposition (replay seek, initial placement) connects the
    // heading immediately too — smoothing across a seek jump would turn the
    // vehicle through whatever angle separates the two unrelated points.
    final t = instant || updateIntervalMs < 100
        ? 1.0
        : (isDirectionReversal ? 1.0 : 0.8);
    final smoothedBearing = VehicleMarkerHelper.interpolateHeading(
      _currentBearing,
      vehicle.bearing,
      t,
    );

    _currentBearing = smoothedBearing;
    _lastVehicleState = vehicle.copyWith(bearing: smoothedBearing);

    if (_vehicle3dModelAssetPath != null && isReady && _isStyleLoaded) {
      _scheduleVehicle3dUpdate();
    }

    if (_isFollowing && isReady) {
      await _animateToVehicle(
        _lastVehicleState!,
        followHeading: _cameraMode == MapCameraMode.followHeading,
        isDirectionReversal: isDirectionReversal,
        updateIntervalMs: updateIntervalMs,
        instant: instant,
      );
    }
  }

  /// Sets (or clears, when null) the Flutter `.glb` asset path used to render
  /// the live/replay vehicle as a 3D model on the Mapbox map.
  Future<void> setVehicle3DModel(String? modelAssetPath) async {
    final normalized = (modelAssetPath == null || modelAssetPath.isEmpty)
        ? null
        : modelAssetPath;
    if (_vehicle3dModelAssetPath == normalized && _vehicle3dLayerAdded) return;
    _vehicle3dModelAssetPath = normalized;
    if (!isReady || !_isStyleLoaded || _mapboxMap == null) return;
    _scheduleVehicle3dUpdate();
  }

  void _scheduleVehicle3dUpdate() {
    if (!isReady || !_isStyleLoaded || _mapboxMap == null) return;
    if (_isUpdatingVehicle3d) {
      _pendingVehicle3dUpdate = true;
      return;
    }
    _isUpdatingVehicle3d = true;
    unawaited(_drainVehicle3dUpdates());
  }

  Future<void> _drainVehicle3dUpdates() async {
    try {
      do {
        _pendingVehicle3dUpdate = false;
        await _applyVehicle3dUpdate();
      } while (_pendingVehicle3dUpdate &&
          isReady &&
          _isStyleLoaded &&
          _mapboxMap != null);
    } finally {
      _isUpdatingVehicle3d = false;
    }
  }

  Future<void> _applyVehicle3dUpdate() async {
    final map = _mapboxMap;
    if (map == null || !_isStyleLoaded) return;
    final style = map.style;
    final assetPath = _vehicle3dModelAssetPath;

    try {
      if (assetPath == null) {
        if (_vehicle3dLayerAdded) {
          if (await style.styleLayerExists(vehicle3dLayerId)) {
            await style.removeStyleLayer(vehicle3dLayerId);
          }
          if (await style.styleSourceExists(vehicle3dSourceId)) {
            await style.removeStyleSource(vehicle3dSourceId);
          }
          _vehicle3dLayerAdded = false;
          _appliedVehicle3dModelAssetPath = null;
        }
        return;
      }

      final state = _lastVehicleState;
      if (state == null) return;

      final pointJson = jsonEncode({
        'type': 'Point',
        'coordinates': [state.position.longitude, state.position.latitude],
      });

      final sourceExists = await style.styleSourceExists(vehicle3dSourceId);
      if (!sourceExists) {
        await style.addSource(
          mb.GeoJsonSource(id: vehicle3dSourceId, data: pointJson),
        );
      } else {
        await style.setStyleSourceProperty(
          vehicle3dSourceId,
          'data',
          pointJson,
        );
      }

      final layerExists = await style.styleLayerExists(vehicle3dLayerId);
      final modelChanged = _appliedVehicle3dModelAssetPath != assetPath;

      if (!layerExists || modelChanged) {
        if (layerExists) {
          await style.removeStyleLayer(vehicle3dLayerId);
        }
        final modelUri = assetPath.startsWith('asset://')
            ? assetPath
            : 'asset://$assetPath';
        final normalizedScale = await GlbModelBounds.viewportScaleForAsset(
          modelUri,
        );
        final groundOffset = await GlbModelBounds.groundOffsetForAsset(
          modelUri,
        );
        final layer = mb.ModelLayer(
          id: vehicle3dLayerId,
          sourceId: vehicle3dSourceId,
          modelId: modelUri,
          modelType: mb.ModelType.LOCATION_INDICATOR,
          modelScaleMode: mb.ModelScaleMode.VIEWPORT,
          modelScale: [normalizedScale, normalizedScale, normalizedScale],
          modelRotation: [
            0.0,
            0.0,
            _normalizeDegrees(state.bearing + _vehicleModelYawOffsetDegrees),
          ],
          // The mesh's own lowest point rarely sits exactly at its origin
          // (see groundOffsetForAsset) — cancel that out so `GROUND`
          // actually anchors the wheels, not wherever the origin happened
          // to land, instead of the car hovering over (or sinking into)
          // the road.
          modelTranslation: [0.0, 0.0, -groundOffset * normalizedScale],
          // Shadows need real terrain/lighting context to read as solid;
          // on this flat, dark automotive map they only ever showed up as
          // a flickering smudge under the car. Off keeps the puck clean.
          modelCastShadows: false,
          modelReceiveShadows: false,
          modelElevationReference: mb.ModelElevationReference.GROUND,
        );
        await style.addLayer(layer);
        // `model-rotation`/`model-translation`/`model-scale` are
        // Transitionable style properties — Mapbox eases each change over
        // ~300ms by default. We already smooth the heading ourselves
        // (see setVehiclePosition) to match the real GPS update cadence;
        // stacking the engine's own easing on top of that double-smooths
        // every update, which is what read as the car's heading and
        // ground contact never quite settling. Updates should snap
        // straight to the value we just computed.
        for (final property in [
          'model-rotation-transition',
          'model-translation-transition',
          'model-scale-transition',
        ]) {
          await style.setStyleLayerProperty(vehicle3dLayerId, property, {
            'duration': 0,
            'delay': 0,
          });
        }
        _vehicle3dLayerAdded = true;
        _appliedVehicle3dModelAssetPath = assetPath;
        // Inform route renderer so future route updates stay anchored beneath
        // the 3D car layer.
        annotationLayerHint = vehicle3dLayerId;
      } else {
        await style.setStyleLayerProperty(vehicle3dLayerId, 'model-rotation', [
          0.0,
          0.0,
          _normalizeDegrees(state.bearing + _vehicleModelYawOffsetDegrees),
        ]);
      }
    } catch (e) {
      debugPrint('[Mapbox] 3D vehicle layer error: $e');
    }
  }

  /// Registers and updates additional 3D `.glb` vehicles (e.g. friends or
  /// Drive Together teammates) rendered alongside the user's own vehicle.
  Future<void> setExtra3dVehicles(List<Extra3dVehicleMarker> markers) async {
    if (listEquals(_extraVehicles3d, markers)) return;
    _extraVehicles3d = List<Extra3dVehicleMarker>.unmodifiable(markers);
    if (!isReady || !_isStyleLoaded || _mapboxMap == null) return;
    _scheduleExtraVehicles3dUpdate();
  }

  static String extraVehicleModelId(String assetPath) =>
      'triprank_extra_model:$assetPath';

  @visibleForTesting
  static Future<String> buildExtra3dVehiclesGeoJson(
    List<Extra3dVehicleMarker> markers,
  ) async {
    final features = <Map<String, dynamic>>[];
    for (final marker in markers) {
      final modelUri = marker.modelAssetPath.startsWith('asset://')
          ? marker.modelAssetPath
          : 'asset://${marker.modelAssetPath}';
      final s = await GlbModelBounds.viewportScaleForAsset(modelUri);
      final groundOffset = await GlbModelBounds.groundOffsetForAsset(modelUri);
      features.add({
        'type': 'Feature',
        'id': marker.id,
        'geometry': {
          'type': 'Point',
          'coordinates': [
            marker.coordinate.longitude,
            marker.coordinate.latitude,
          ],
        },
        'properties': {
          'modelId': extraVehicleModelId(marker.modelAssetPath),
          'scale': [s, s, s],
          'rotation': [
            0.0,
            0.0,
            _normalizeDegrees(marker.bearing + _vehicleModelYawOffsetDegrees),
          ],
          'translation': [0.0, 0.0, -groundOffset * s],
        },
      });
    }
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  void _scheduleExtraVehicles3dUpdate() {
    if (!isReady || !_isStyleLoaded || _mapboxMap == null) return;
    if (_isUpdatingExtraVehicles3d) {
      _pendingExtraVehicles3dUpdate = true;
      return;
    }
    _isUpdatingExtraVehicles3d = true;
    unawaited(_drainExtraVehicles3dUpdates());
  }

  Future<void> _drainExtraVehicles3dUpdates() async {
    try {
      do {
        _pendingExtraVehicles3dUpdate = false;
        await _applyExtraVehicles3dUpdate();
      } while (_pendingExtraVehicles3dUpdate &&
          isReady &&
          _isStyleLoaded &&
          _mapboxMap != null);
    } finally {
      _isUpdatingExtraVehicles3d = false;
    }
  }

  Future<void> _applyExtraVehicles3dUpdate() async {
    final map = _mapboxMap;
    if (map == null || !_isStyleLoaded) return;
    final style = map.style;
    final markers = _extraVehicles3d;

    try {
      if (markers.isEmpty) {
        if (_extraVehicles3dLayerAdded) {
          if (await style.styleLayerExists(extraVehicles3dLayerId)) {
            await style.removeStyleLayer(extraVehicles3dLayerId);
          }
          if (await style.styleSourceExists(extraVehicles3dSourceId)) {
            await style.removeStyleSource(extraVehicles3dSourceId);
          }
          _extraVehicles3dLayerAdded = false;
        }
        return;
      }

      for (final marker in markers) {
        final modelId = extraVehicleModelId(marker.modelAssetPath);
        if (_registeredExtraModelIds.contains(modelId)) continue;
        final modelUri = marker.modelAssetPath.startsWith('asset://')
            ? marker.modelAssetPath
            : 'asset://${marker.modelAssetPath}';
        try {
          await style.addStyleModel(modelId, modelUri);
          _registeredExtraModelIds.add(modelId);
        } catch (e) {
          debugPrint('[Mapbox] addStyleModel error for $modelId: $e');
        }
      }

      final geoJson = await buildExtra3dVehiclesGeoJson(markers);
      if (!isReady || !_isStyleLoaded) return;

      final sourceExists = await style.styleSourceExists(
        extraVehicles3dSourceId,
      );
      if (!sourceExists) {
        await style.addSource(
          mb.GeoJsonSource(id: extraVehicles3dSourceId, data: geoJson),
        );
      } else {
        await style.setStyleSourceProperty(
          extraVehicles3dSourceId,
          'data',
          geoJson,
        );
      }

      final layerExists = await style.styleLayerExists(extraVehicles3dLayerId);
      if (!layerExists) {
        final layer = mb.ModelLayer(
          id: extraVehicles3dLayerId,
          sourceId: extraVehicles3dSourceId,
          modelIdExpression: const ['get', 'modelId'],
          modelType: mb.ModelType.LOCATION_INDICATOR,
          modelScaleMode: mb.ModelScaleMode.VIEWPORT,
          modelScaleExpression: const ['get', 'scale'],
          modelRotationExpression: const ['get', 'rotation'],
          modelTranslationExpression: const ['get', 'translation'],
          modelCastShadows: false,
          modelReceiveShadows: false,
          modelElevationReference: mb.ModelElevationReference.GROUND,
        );
        await style.addLayer(layer);
        // See the matching comment in _applyVehicle3dUpdate: these
        // properties ease by default, which double-smooths on top of the
        // per-feature values we already compute fresh each update.
        for (final property in [
          'model-rotation-transition',
          'model-translation-transition',
          'model-scale-transition',
        ]) {
          await style.setStyleLayerProperty(extraVehicles3dLayerId, property, {
            'duration': 0,
            'delay': 0,
          });
        }
        _extraVehicles3dLayerAdded = true;
      }
    } catch (e) {
      debugPrint('[Mapbox] extra 3D vehicles layer error: $e');
    }
  }

  Future<void> _animateToVehicle(
    MapVehicleState vehicle, {
    required bool followHeading,
    bool isDirectionReversal = false,
    int? updateIntervalMs,
    bool instant = false,
  }) async {
    if (!isReady || _mapboxMap == null) return;
    final now = DateTime.now();

    // Responsive camera throttle: bypass on direction reversal or an
    // instant reposition, otherwise allow 60fps (16ms).
    final throttleMs = (isDirectionReversal || instant) ? 0 : 16;
    if (now.difference(_lastCameraAnimate).inMilliseconds < throttleMs) {
      return; // Throttle native camera platform calls
    }

    final targetBearing = followHeading ? vehicle.bearing : 0.0;
    final targetPitch = followHeading ? _currentPitch : 0.0;

    // The checks below exist only to filter a noisy *continuous* live-GPS
    // feed (reject one bad fix, ignore idling jitter) — they must not run
    // against a deliberate reposition such as trip-replay seeking, where a
    // large, instantaneous jump is the entire point of the call. Without
    // this, scrubbing the replay timeline froze the camera/vehicle marker
    // at the pre-seek spot: the jump's implied speed is enormous (it
    // covers real trip distance in one ~16ms UI frame instead of the
    // minutes the trip actually took), so the "implausible GPS jump" guard
    // silently dropped every seek's camera update.
    if (_lastCameraCenter != null && !instant) {
      final jumpMeters = _approxMeters(_lastCameraCenter!, vehicle.position);

      // Outlier rejection: a single GPS fix placing the vehicle somewhere
      // that would require an implausible speed to reach (consumer GPS
      // occasionally reports a fix tens of meters off, especially stationary
      // indoors/under cover) is far more likely bad data than a real move.
      // Drop just this one sample rather than yanking the camera there and
      // back on the next (corrected) fix.
      //
      // Dropping a sample never advances _lastCameraCenter, though — if the
      // vehicle is genuinely moving fast (or the reference point itself was
      // the bad fix), every subsequent real position is compared against
      // that same stale point, looks like an even bigger "jump", and gets
      // rejected too. Left unbounded this locks the camera (and the route
      // the vehicle visibly drifts off of) in place forever, since nothing
      // ever again looks "plausible" relative to a point it's now moved far
      // away from. Cap consecutive rejections and resync once we hit it —
      // the same reset-after-N-rejects rule live-GPS outlier filters
      // commonly use to recover from a bad reference point.
      final elapsedS = (updateIntervalMs ?? 300) / 1000.0;
      const maxPlausibleMetersPerSecond = 60.0; // ~216 km/h, generous cap
      if (elapsedS > 0 &&
          jumpMeters / elapsedS > maxPlausibleMetersPerSecond &&
          _consecutiveImplausibleJumps < _maxConsecutiveImplausibleJumps) {
        _consecutiveImplausibleJumps++;
        debugPrint(
          '[Mapbox] ignoring implausible GPS jump (${jumpMeters.toStringAsFixed(1)}m in '
          '${elapsedS}s), reject #$_consecutiveImplausibleJumps',
        );
        return;
      }
      _consecutiveImplausibleJumps = 0;

      // Visual deadband check for camera stability: if the vehicle is
      // stationary / idling (< 3.0 km/h), do not snap the camera for
      // ordinary GPS jitter. Consumer GPS commonly drifts several meters
      // even standing still (more under cover/urban canyon), so this needs
      // to comfortably clear that noise floor, not just rounding error.
      if (vehicle.speedKmh < 3.0) {
        const stationaryDeadbandMeters = 8.0;
        final bearingDiff = (targetBearing - _lastCameraBearing).abs();
        final smallBearing = bearingDiff < 4.0 || (360.0 - bearingDiff) < 4.0;
        if (jumpMeters < stationaryDeadbandMeters && smallBearing) {
          return; // Suppress camera jitter while stationary
        }
      }
    }

    _lastCameraAnimate = now;
    _lastCameraCenter = vehicle.position;
    _lastCameraBearing = targetBearing;

    try {
      final cameraOptions = mb.CameraOptions(
        center: mb.Point(
          coordinates: mb.Position(
            vehicle.position.longitude,
            vehicle.position.latitude,
          ),
        ),
        padding: _mapboxCameraPadding,
        zoom: _currentZoom,
        pitch: targetPitch,
        bearing: targetBearing,
      );

      final cadence = updateIntervalMs ?? 300;
      // TripMapView supplies already-interpolated frames at display cadence.
      // Applying another native ease here creates a second animation timeline,
      // making the route lead the puck and causing visible catch-up stutter.
      if (cadence < 100) {
        await _mapboxMap!.setCamera(cameraOptions);
        return;
      }
      final animDuration = isDirectionReversal
          ? 180
          : (cadence * 0.82).round().clamp(180, 900);
      await _mapboxMap!.easeTo(
        cameraOptions,
        mb.MapAnimationOptions(duration: animDuration),
      );
    } catch (_) {
      try {
        await _mapboxMap!.setCamera(
          mb.CameraOptions(
            center: mb.Point(
              coordinates: mb.Position(
                vehicle.position.longitude,
                vehicle.position.latitude,
              ),
            ),
            padding: _mapboxCameraPadding,
            zoom: _currentZoom,
            pitch: targetPitch,
            bearing: targetBearing,
          ),
        );
      } catch (_) {}
    }
  }

  @override
  Future<void> fitRoute(
    List<MapCoordinate> points, {
    double padding = 40.0,
  }) async {
    if (!isReady) return;
    if (points.isEmpty) return;

    final bounds = MapBounds.fromPoints(points);
    if (bounds == null) return;

    try {
      final camera = await _mapboxMap!.cameraForCoordinateBounds(
        mb.CoordinateBounds(
          southwest: mb.Point(
            coordinates: mb.Position(
              bounds.southWest.longitude,
              bounds.southWest.latitude,
            ),
          ),
          northeast: mb.Point(
            coordinates: mb.Position(
              bounds.northEast.longitude,
              bounds.northEast.latitude,
            ),
          ),
          infiniteBounds: false,
        ),
        mb.MbxEdgeInsets(
          top: padding,
          left: padding,
          bottom: padding,
          right: padding,
        ),
        0.0, // bearing
        0.0, // pitch
        16.5, // maxZoom: sensible cap so short routes do not zoom into raw asphalt
        null,
      );
      await _mapboxMap!.setCamera(camera);
    } catch (e) {
      debugPrint('[Mapbox] fitRoute camera bounds fallback: $e');
      // Fallback: calculate reasonable zoom based on coordinate span
      final latSpan = (bounds.northEast.latitude - bounds.southWest.latitude)
          .abs();
      final lonSpan = (bounds.northEast.longitude - bounds.southWest.longitude)
          .abs();
      final maxSpan = math.max(latSpan, lonSpan);
      final double fallbackZoom;
      if (maxSpan > 1.0) {
        fallbackZoom = 8.5; // Very long journey
      } else if (maxSpan > 0.3) {
        fallbackZoom = 10.5; // Inter-city / regional
      } else if (maxSpan > 0.08) {
        fallbackZoom = 12.0; // Medium metro drive
      } else if (maxSpan > 0.02) {
        fallbackZoom = 14.0; // Short neighborhood drive
      } else {
        fallbackZoom = 15.5; // Very short drive
      }
      await setCamera(
        MapCameraState(center: bounds.center, zoom: fallbackZoom),
      );
    }
  }

  @override
  Future<void> setStyle(String styleUri) async {
    if (!isReady) return;
    _isStyleLoaded = false;
    _startEndMarkersAdded = false;
    _vehicle3dLayerAdded = false;
    _extraVehicles3dLayerAdded = false;
    _registeredExtraModelIds.clear();
    try {
      await _mapboxMap!.loadStyleURI(styleUri);
      debugPrint('[Mapbox] style loaded: $styleUri');
    } catch (e) {
      debugPrint('[Mapbox] style load failed: $e');
    }
  }

  @override
  Future<void> setPitch(double pitch) async {
    _currentPitch = pitch;
    if (isReady) {
      try {
        await _mapboxMap!.setCamera(mb.CameraOptions(pitch: pitch));
      } catch (_) {}
    }
  }

  @override
  Future<void> setBearing(double bearing) async {
    _currentBearing = bearing;
    if (isReady) {
      try {
        await _mapboxMap!.setCamera(mb.CameraOptions(bearing: bearing));
      } catch (_) {}
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Incremental GeoJSON Route Source Update (STEP 14)
  // ──────────────────────────────────────────────────────────────────────────

  Future<void> _applyInitialRoute() async {
    if (_route.length >= 2) {
      await _updateRouteSource();
    }
  }

  bool _isUpdatingRoute = false;
  bool _pendingRouteUpdate = false;

  /// Whether the start/end marker sources+layers are currently on the
  /// native map, so repeated route updates (e.g. scrubbing trip replay,
  /// which calls this many times per second) don't re-probe their
  /// existence with 4 extra awaited round trips every single call.
  bool _startEndMarkersAdded = false;

  /// Finds the style layer id of the live location puck (the SDK's
  /// built-in `location-indicator` layer), if it has been created yet.
  /// Used to anchor the route trail layers below it so the puck never
  /// gets visually pierced by the route line drawn under the vehicle.
  Future<String?> _findPuckLayerId() async {
    final map = _mapboxMap;
    if (map == null) return null;
    final hint = annotationLayerHint;
    try {
      final layers = await map.style.getStyleLayers();
      for (final layer in layers) {
        if (layer == null) continue;
        if (layer.type == 'location-indicator') return layer.id;
        if (hint != null && layer.id.contains(hint)) return layer.id;
      }
    } catch (e) {
      debugPrint('[Mapbox] puck layer lookup error: $e');
    }
    return null;
  }

  /// Applies [_route] (and its colors) to the native map, then — if the
  /// route changed again while that was in flight — immediately applies
  /// whatever is current now, repeating until a pass finds nothing new.
  /// This always converges to the latest scrubbed/driven position as fast
  /// as the native side can keep up, instead of leaving a stale polyline
  /// on screen: the previous version re-ran a pending update only after a
  /// fixed 300ms delay, which during trip-replay scrubbing (many calls per
  /// second, each with a very different route length) looked like the
  /// route flickering/snapping to the wrong length while catching up.
  Future<void> _updateRouteSource() async {
    if (!isReady || _route.length < 2) return;
    if (_isUpdatingRoute) {
      _pendingRouteUpdate = true;
      return;
    }
    _isUpdatingRoute = true;
    try {
      do {
        _pendingRouteUpdate = false;
        await _applyRouteUpdate();
      } while (_pendingRouteUpdate && isReady && _route.length >= 2);
    } finally {
      _isUpdatingRoute = false;
    }
  }

  Future<void> _applyRouteUpdate() async {
    try {
      final geoJson = jsonEncode({
        'type': 'Feature',
        'geometry': _routeLineGeometry(_route),
        'properties': {},
      });
      // Explicit per-point colors (e.g. driving quality) win; otherwise
      // color by speed when the theme has speed bands; otherwise flat.
      final bands = _theme.speedColorBands;
      final speeds = _routeSpeedsKmh;
      final pointColors =
          _routePointColors ??
          (speeds != null && bands != null && bands.isNotEmpty
              ? colorsForSpeeds(speeds, bands)
              : null);
      final colorStyle = pointColors == null
          ? null
          : routeColorStyle(_route, pointColors);
      final gradientExpression = colorStyle?.gradient;
      final lineColor = colorStyle?.flat ?? _theme.routeColor;

      if (!isReady || _mapboxMap == null) return;
      final style = _mapboxMap!.style;
      final sourceExists = await style.styleSourceExists(routeSourceId);

      if (!sourceExists) {
        await style.addSource(
          mb.GeoJsonSource(
            id: routeSourceId,
            data: geoJson,
            lineMetrics: gradientExpression != null,
          ),
        );

        // Add outer casing / glow layer below main route
        final casingWidth = _theme.outerRouteWidth > 0
            ? _theme.outerRouteWidth
            : _theme.routeGlowWidth;
        final casingColor = _theme.outerRouteWidth > 0
            ? _theme.outerRouteColor.toARGB32()
            : _theme.routeGlowColor.toARGB32();

        // The route trail must never draw over the live location puck —
        // insert both layers directly below it so the puck always stays
        // visually on top, regardless of which order the two were created
        // in. Only relevant when this map instance even shows a puck
        // (live driving screens); every other map (previews, recap,
        // replay) skips the lookup entirely and uses the plain top-of-
        // stack add below, same as before this existed.
        final puckLayerId =
            _theme.showLocationPuck || annotationLayerHint != null
            ? await _findPuckLayerId()
            : null;

        final glowLayer = mb.LineLayer(
          id: routeGlowLayerId,
          sourceId: routeSourceId,
          lineColor: casingColor,
          lineWidth: casingWidth,
          lineCap: mb.LineCap.ROUND,
          lineJoin: mb.LineJoin.ROUND,
        );
        // Main route line layer — one gradient expression (native,
        // GPU-rendered via the SDK's line-progress mechanism) when the
        // route has per-point colors that vary, otherwise a flat color.
        final mainLayer = mb.LineLayer(
          id: routeLayerId,
          sourceId: routeSourceId,
          lineColor: gradientExpression == null ? lineColor.toARGB32() : null,
          lineGradientExpression: gradientExpression,
          lineWidth: _theme.routeWidth,
          lineCap: mb.LineCap.ROUND,
          lineJoin: mb.LineJoin.ROUND,
        );

        if (puckLayerId != null) {
          // Insert main layer directly below the puck first, then insert
          // the casing directly below the (now-placed) main layer — an
          // unambiguous order regardless of how a shared anchor would
          // otherwise be resolved.
          await style.addLayerAt(
            mainLayer,
            mb.LayerPosition(below: puckLayerId),
          );
          await style.addLayerAt(
            glowLayer,
            mb.LayerPosition(below: routeLayerId),
          );
        } else {
          await style.addLayer(glowLayer);
          await style.addLayer(mainLayer);
        }
      } else {
        // Fast incremental update without recreating layers
        await style.setStyleSourceProperty(routeSourceId, 'data', geoJson);
        try {
          if (gradientExpression != null) {
            await style.setStyleLayerProperty(
              routeLayerId,
              'line-gradient',
              gradientExpression,
            );
          } else if (colorStyle?.flat != null) {
            await style.setStyleLayerProperty(
              routeLayerId,
              'line-color',
              mapboxColorHex(lineColor),
            );
          }
        } catch (e) {
          debugPrint('[Mapbox] route color update note: $e');
        }
      }

      // Add or update subtle start and end markers if enabled. Tracked via
      // _startEndMarkersAdded instead of probing styleSourceExists /
      // styleLayerExists every call — those are 4 extra awaited round
      // trips that add up fast when this runs many times a second (e.g.
      // trip-replay scrubbing).
      if (_theme.showStartEndMarkers && _route.isNotEmpty) {
        final startCoord = _route.first;
        final endCoord = _route.last;

        final startGeoJson = jsonEncode({
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [startCoord.longitude, startCoord.latitude],
          },
          'properties': {},
        });

        final endGeoJson = jsonEncode({
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [endCoord.longitude, endCoord.latitude],
          },
          'properties': {},
        });

        if (!_startEndMarkersAdded) {
          await style.addSource(
            mb.GeoJsonSource(id: startMarkerSourceId, data: startGeoJson),
          );
          await style.addLayer(
            mb.CircleLayer(
              id: startMarkerLayerId,
              sourceId: startMarkerSourceId,
              circleColor: _theme.startMarkerColor.toARGB32(),
              circleRadius: 4.5,
              circleStrokeColor: const Color(0xDD000000).toARGB32(),
              circleStrokeWidth: 2.0,
            ),
          );
          await style.addSource(
            mb.GeoJsonSource(id: endMarkerSourceId, data: endGeoJson),
          );
          await style.addLayer(
            mb.CircleLayer(
              id: endMarkerLayerId,
              sourceId: endMarkerSourceId,
              circleColor: _theme.endMarkerColor.toARGB32(),
              circleRadius: 5.5,
              circleStrokeColor: const Color(0xDD000000).toARGB32(),
              circleStrokeWidth: 2.5,
            ),
          );
          _startEndMarkersAdded = true;
        } else {
          await style.setStyleSourceProperty(
            startMarkerSourceId,
            'data',
            startGeoJson,
          );
          await style.setStyleSourceProperty(
            endMarkerSourceId,
            'data',
            endGeoJson,
          );
        }
      } else if (_startEndMarkersAdded) {
        try {
          if (await style.styleLayerExists(startMarkerLayerId)) {
            await style.removeStyleLayer(startMarkerLayerId);
          }
          if (await style.styleSourceExists(startMarkerSourceId)) {
            await style.removeStyleSource(startMarkerSourceId);
          }
          if (await style.styleLayerExists(endMarkerLayerId)) {
            await style.removeStyleLayer(endMarkerLayerId);
          }
          if (await style.styleSourceExists(endMarkerSourceId)) {
            await style.removeStyleSource(endMarkerSourceId);
          }
        } catch (_) {
        } finally {
          _startEndMarkersAdded = false;
        }
      }
    } catch (e) {
      // Graceful fallback: do not crash if style/source is busy or loading
      debugPrint('[Mapbox] route update note: $e');
    }
  }

  Future<void> _hideMapLabels() async {
    if (!isReady || _mapboxMap == null) return;
    try {
      final style = _mapboxMap!.style;
      final layers = await style.getStyleLayers();
      for (final layer in layers) {
        if (layer == null) continue;
        final id = layer.id.toLowerCase();
        // Never hide our route or marker layers
        if (id.startsWith('triprank_')) continue;
        if (layer.type == 'symbol' ||
            id.contains('label') ||
            id.contains('shield') ||
            id.contains('poi') ||
            id.contains('place') ||
            id.contains('transit') ||
            id.contains('road-name') ||
            id.contains('settlement') ||
            id.contains('motorway-shield')) {
          try {
            await style.setStyleLayerProperty(layer.id, 'visibility', 'none');
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('[Mapbox] hideMapLabels notice: $e');
    }
  }

  Future<void> _loadAndApplySavedPinIdentity() async {
    if (_theme.useNavigationPointer) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pinType = prefs.getString('user_map_pin_type');
      if (pinType == null ||
          pinType == 'minimal_puck' ||
          pinType == 'default') {
        await _applyPrecisionLocationPuck();
        return;
      }
      final avatarId = prefs.getString('user_avatar_id') ?? 'img1';
      final pinEmoji = prefs.getString('user_map_pin_emoji') ?? '😎';
      final pinSkin = prefs.getString('user_map_pin_skin') ?? 'cyber_puck';

      await updateLocationPuckIdentity({
        'pinType': pinType,
        'avatarId': avatarId,
        'pinEmoji': pinEmoji,
        'pinSkin': pinSkin,
      });
    } catch (e) {
      debugPrint('[Mapbox] _loadAndApplySavedPinIdentity note: $e');
      await _applyPrecisionLocationPuck();
    }
  }

  @override
  Future<void> updateLocationPuckIdentity(Map<String, String> identity) async {
    if (_theme.useNavigationPointer) return;
    try {
      final pinType = identity['pinType'];
      if (pinType == null ||
          pinType == 'minimal_puck' ||
          pinType == 'default') {
        await _applyPrecisionLocationPuck();
        return;
      }
      final bytes = await MapPuckImageGenerator.generatePuckBytes(identity);
      final coneBytes =
          await MapPuckImageGenerator.generateMinimalPuckConeBytes();
      _customPuckBytes = bytes;
      _customConeBytes = coneBytes;
      if (!isReady || _mapboxMap == null) return;
      if (!_theme.showLocationPuck) return;

      await _mapboxMap!.location.updateSettings(
        mb.LocationComponentSettings(
          enabled: true,
          pulsingEnabled: false,
          puckBearingEnabled: true,
          puckBearing: mb.PuckBearing.HEADING,
          showAccuracyRing: false,
          locationPuck: mb.LocationPuck(
            locationPuck2D: mb.DefaultLocationPuck2D(
              topImage: bytes,
              bearingImage: coneBytes,
            ),
          ),
        ),
      );
      debugPrint(
        '[Mapbox] location puck updated with custom identity & bearing cone',
      );
    } catch (e) {
      debugPrint('[Mapbox] updateLocationPuckIdentity error: $e');
    }
  }

  Future<void> _applyNavigationPointer() async {
    await _applyPrecisionLocationPuck();
  }

  DateTime _lastPuckBearingPush = DateTime.fromMillisecondsSinceEpoch(0);
  double? _lastPuckBearingDeg;
  bool _puckBearingPushInFlight = false;
  double? _pendingPuckBearingDeg;

  @override
  Future<void> updatePuckBearing(double headingDeg) async {
    if (!isReady || _mapboxMap == null || !_theme.showLocationPuck) return;

    final now = DateTime.now();
    final last = _lastPuckBearingDeg;
    final delta = last == null
        ? 999.0
        : VehicleMarkerHelper.angularDistance(last, headingDeg).abs();
    // Rotating the puck means re-rasterizing its bearing cone, which is far
    // more expensive than a GPU transform, so this is only worth doing when
    // the heading actually moved and not more often than ~12 times/sec —
    // comfortably above what the eye can tell apart for a rotating icon.
    if (delta < 1.0 &&
        now.difference(_lastPuckBearingPush).inMilliseconds < 80) {
      return;
    }

    // Never let two pushes race the native puck at once: if the heading
    // changes again while the previous rasterize-and-apply is still
    // in-flight (most likely exactly while actively turning, since that's
    // when updates come fastest), overlapping calls to
    // `location.updateSettings` can land out of order and leave the native
    // puck briefly rendering a stale/half-applied bearing image — which
    // looks like the cone flickering out around certain headings. Instead,
    // remember the latest requested heading and apply it once the
    // in-flight push finishes.
    if (_puckBearingPushInFlight) {
      _pendingPuckBearingDeg = headingDeg;
      return;
    }

    _lastPuckBearingPush = now;
    _lastPuckBearingDeg = headingDeg;
    _puckBearingPushInFlight = true;
    try {
      await _pushPuckBearing(headingDeg);
    } finally {
      _puckBearingPushInFlight = false;
    }

    final pending = _pendingPuckBearingDeg;
    if (pending != null) {
      _pendingPuckBearingDeg = null;
      unawaited(updatePuckBearing(pending));
    }
  }

  Future<void> _pushPuckBearing(double headingDeg) async {
    try {
      final dotBytes = _customPuckBytes ??=
          await MapPuckImageGenerator.generateMinimalPuckDotBytes();
      final coneBytes =
          await MapPuckImageGenerator.generateMinimalPuckConeBytes(
            headingDeg: headingDeg,
          );
      _customConeBytes = coneBytes;
      await _mapboxMap!.location.updateSettings(
        mb.LocationComponentSettings(
          enabled: true,
          pulsingEnabled: false,
          // We bake the rotation into the bitmap ourselves (caller supplies
          // an already-fused/smoothed heading), so let the SDK leave the
          // puck image alone instead of also rotating it from raw sensors.
          puckBearingEnabled: false,
          showAccuracyRing: false,
          locationPuck: mb.LocationPuck(
            locationPuck2D: mb.DefaultLocationPuck2D(
              topImage: dotBytes,
              bearingImage: coneBytes,
            ),
          ),
        ),
      );
    } catch (e) {
      debugPrint('[Mapbox] updatePuckBearing error: $e');
    }
  }

  Future<void> _applyPrecisionLocationPuck() async {
    try {
      final dotBytes =
          await MapPuckImageGenerator.generateMinimalPuckDotBytes();
      final coneBytes =
          await MapPuckImageGenerator.generateMinimalPuckConeBytes();
      _customPuckBytes = dotBytes;
      _customConeBytes = coneBytes;
      if (!isReady || _mapboxMap == null) return;
      if (!_theme.showLocationPuck) return;

      await _mapboxMap!.location.updateSettings(
        mb.LocationComponentSettings(
          enabled: true,
          pulsingEnabled: false,
          puckBearingEnabled: true,
          puckBearing: mb.PuckBearing.HEADING,
          showAccuracyRing: false,
          locationPuck: mb.LocationPuck(
            locationPuck2D: mb.DefaultLocationPuck2D(
              topImage: dotBytes,
              bearingImage: coneBytes,
            ),
          ),
        ),
      );
      debugPrint(
        '[Mapbox] location puck configured with precision dot and bearing cone',
      );
    } catch (e) {
      debugPrint('[Mapbox] _applyPrecisionLocationPuck error: $e');
    }
  }
}

/// Extension mapping domain [MapCoordinate] to Mapbox [mb.Position].
extension MapCoordinateMapboxExtension on MapCoordinate {
  mb.Position toPosition() => mb.Position(longitude, latitude);

  static MapCoordinate fromPosition(mb.Position pos) =>
      MapCoordinate(pos.lat.toDouble(), pos.lng.toDouble());
}

extension PositionMapCoordinateExtension on mb.Position {
  MapCoordinate toMapCoordinate() =>
      MapCoordinate(lat.toDouble(), lng.toDouble());
}

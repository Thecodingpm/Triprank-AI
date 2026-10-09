import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/map_models.dart';
import '../domain/trip_map_controller.dart';
import 'map_puck_image_generator.dart';
import 'vehicle_marker_helper.dart';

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

  // Default camera tuning for automotive follow mode
  double _currentZoom = 16.5;
  double _currentPitch = 45.0;
  double _currentBearing = 0.0;

  static const String routeSourceId = 'triprank_route_source';
  static const String routeLayerId = 'triprank_route_layer';
  static const String routeGlowLayerId = 'triprank_route_glow_layer';

  MapboxTripMapAdapter({this.onStateChanged});

  bool _lastFollowHeading = false;
  mb.MapboxMap? get mapboxMapInstance => _mapboxMap;
  Uint8List? _customPuckBytes;

  void attachMapboxMap(mb.MapboxMap map) {
    _mapboxMap = map;
    _isReady = true;
    try {
      map.gestures.updateSettings(
        mb.GesturesSettings(
          rotateEnabled: true,
          pinchToZoomEnabled: true,
          scrollEnabled: true,
          simultaneousRotateAndPinchToZoomEnabled: true,
          pitchEnabled: true,
          doubleTapToZoomInEnabled: true,
          doubleTouchToZoomOutEnabled: true,
          quickZoomEnabled: true,
          pinchPanEnabled: true,
        ),
      );
    } catch (e) {
      debugPrint('[Mapbox] gestures settings error: $e');
    }
    try {
      map.location.updateSettings(
        mb.LocationComponentSettings(
          enabled: true,
          pulsingEnabled: true,
          pulsingColor: 0x40007AFF,
          pulsingMaxRadius: 36.0,
          puckBearingEnabled: true,
          puckBearing: mb.PuckBearing.HEADING,
          showAccuracyRing: false,
          locationPuck: mb.LocationPuck(
            locationPuck2D: _customPuckBytes != null
                ? mb.DefaultLocationPuck2D(topImage: _customPuckBytes)
                : mb.DefaultLocationPuck2D(),
          ),
        ),
      );
    } catch (e) {
      debugPrint('[Mapbox] location settings error: $e');
    }
    debugPrint('[Mapbox] initialized');
    _applyInitialRoute();
    _loadAndApplySavedPinIdentity();
    onStateChanged?.call();
  }

  void detachMapboxMap() {
    _mapboxMap = null;
    _isReady = false;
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
    await followVehicle(
      zoom: zoom ?? _currentZoom,
      pitch: pitch ?? _currentPitch,
      followHeading: _lastFollowHeading,
    );
  }

  DateTime _lastCameraAnimate = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Future<void> setRoute(List<MapCoordinate> points) async {
    _route.clear();
    _route.addAll(points);
    await _updateRouteSource();
  }

  @override
  Future<void> appendRoutePoint(MapCoordinate point) async {
    _route.add(point);
    await _updateRouteSource();
  }

  @override
  Future<void> setVehiclePosition(MapVehicleState vehicle) async {
    // Smooth heading wrap (e.g. 359° → 1°)
    final smoothedBearing = VehicleMarkerHelper.interpolateHeading(
      _currentBearing,
      vehicle.bearing,
      0.8,
    );

    _currentBearing = smoothedBearing;
    _lastVehicleState = vehicle.copyWith(bearing: smoothedBearing);

    if (_isFollowing && isReady) {
      await _animateToVehicle(
        _lastVehicleState!,
        followHeading: _cameraMode == MapCameraMode.followHeading,
      );
    }
  }

  Future<void> _animateToVehicle(
    MapVehicleState vehicle, {
    required bool followHeading,
  }) async {
    if (!isReady) return;
    final now = DateTime.now();
    if (now.difference(_lastCameraAnimate).inMilliseconds < 100) {
      return; // Throttle native camera platform calls to 10 Hz
    }
    _lastCameraAnimate = now;

    try {
      final targetBearing = followHeading ? vehicle.bearing : 0.0;
      final targetPitch = followHeading ? _currentPitch : 0.0;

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
        18.0, // maxZoom
        null,
      );
      await _mapboxMap!.setCamera(camera);
    } catch (e) {
      debugPrint('[Mapbox] fitRoute camera bounds fallback: $e');
      // Fallback: center on bounding center with conservative zoom
      await setCamera(
        MapCameraState(
          center: bounds.center,
          zoom: points.length > 50 ? 13.0 : 15.0,
        ),
      );
    }
  }

  @override
  Future<void> setStyle(String styleUri) async {
    if (!isReady) return;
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

  Future<void> _updateRouteSource() async {
    if (!isReady || _route.length < 2) return;
    if (_isUpdatingRoute) {
      _pendingRouteUpdate = true;
      return;
    }
    _isUpdatingRoute = true;

    try {
      final coordinates = _route
          .map((c) => [c.longitude, c.latitude])
          .toList(growable: false);

      final geoJson = jsonEncode({
        'type': 'Feature',
        'geometry': {'type': 'LineString', 'coordinates': coordinates},
        'properties': {},
      });

      if (!isReady || _mapboxMap == null) return;
      final style = _mapboxMap!.style;
      final sourceExists = await style.styleSourceExists(routeSourceId);

      if (!sourceExists) {
        await style.addSource(
          mb.GeoJsonSource(id: routeSourceId, data: geoJson),
        );

        // Add glow layer below main route
        await style.addLayer(
          mb.LineLayer(
            id: routeGlowLayerId,
            sourceId: routeSourceId,
            lineColor: 0x334DB8FF, // Neon cyan with alpha
            lineWidth: 10.0,
            lineCap: mb.LineCap.ROUND,
            lineJoin: mb.LineJoin.ROUND,
          ),
        );

        // Add high-contrast main line layer
        await style.addLayer(
          mb.LineLayer(
            id: routeLayerId,
            sourceId: routeSourceId,
            lineColor: 0xFF4DB8FF,
            lineWidth: 4.5,
            lineCap: mb.LineCap.ROUND,
            lineJoin: mb.LineJoin.ROUND,
          ),
        );
      } else {
        // Fast incremental update without recreating layers
        await style.setStyleSourceProperty(routeSourceId, 'data', geoJson);
      }
    } catch (e) {
      // Graceful fallback: do not crash if style/source is busy or loading
      debugPrint('[Mapbox] route update note: $e');
    } finally {
      _isUpdatingRoute = false;
      if (_pendingRouteUpdate && isReady) {
        _pendingRouteUpdate = false;
        Future.delayed(const Duration(milliseconds: 300), () {
          if (isReady) _updateRouteSource();
        });
      }
    }
  }

  Future<void> _loadAndApplySavedPinIdentity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pinType = prefs.getString('user_map_pin_type') ?? 'avatar';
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
    }
  }

  @override
  Future<void> updateLocationPuckIdentity(Map<String, String> identity) async {
    try {
      final bytes = await MapPuckImageGenerator.generatePuckBytes(identity);
      _customPuckBytes = bytes;
      if (!isReady || _mapboxMap == null) return;

      await _mapboxMap!.location.updateSettings(
        mb.LocationComponentSettings(
          locationPuck: mb.LocationPuck(
            locationPuck2D: mb.DefaultLocationPuck2D(
              topImage: bytes,
            ),
          ),
        ),
      );
      debugPrint('[Mapbox] location puck updated with custom identity');
    } catch (e) {
      debugPrint('[Mapbox] updateLocationPuckIdentity error: $e');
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

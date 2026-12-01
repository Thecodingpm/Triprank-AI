import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:latlong2/latlong.dart' as ll;
import '../domain/map_models.dart';
import '../domain/trip_map_controller.dart';

/// Legacy map adapter wrapping [fm.MapController] behind [ITripMapController].
///
/// Ensures backward compatibility with existing flutter_map raster tile engine
/// whenever Mapbox is disabled or unavailable.
class LegacyTripMapAdapter implements ITripMapController {
  final fm.MapController mapController;
  final VoidCallback? onStateChanged;

  bool _isReady = false;
  MapCameraMode _cameraMode = MapCameraMode.free;
  bool _isFollowing = false;
  MapVehicleState? _lastVehicleState;
  final List<MapCoordinate> _route = [];

  final List<VoidCallback> _listeners = [];

  LegacyTripMapAdapter({fm.MapController? controller, this.onStateChanged})
    : mapController = controller ?? fm.MapController();

  void addListener(VoidCallback listener) {
    _listeners.add(listener);
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }

  void _notifyListeners() {
    onStateChanged?.call();
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  void markReady() {
    _isReady = true;
    debugPrint('[Map] provider=legacy initialized');
    _notifyListeners();
  }

  @override
  bool get isReady => _isReady;

  @override
  MapCameraMode get cameraMode => _cameraMode;

  @override
  bool get isFollowing => _isFollowing;

  MapCoordinate? _lastFittedCenter;

  List<MapCoordinate> get route => List.unmodifiable(_route);
  List<MapCoordinate> get currentRoute => List.unmodifiable(_route);
  MapVehicleState? get vehicleState => _lastVehicleState;
  MapVehicleState? get currentVehicle => _lastVehicleState;

  MapCoordinate get currentCenter =>
      _lastVehicleState?.position ??
      _lastFittedCenter ??
      (_route.isNotEmpty ? _route.last : const MapCoordinate(0, 0));

  @override
  Future<void> initialize() async {
    _isReady = true;
  }

  @override
  void dispose() {
    _isReady = false;
  }

  @override
  Future<void> setCamera(MapCameraState camera) async {
    if (!_isReady) return;
    try {
      mapController.move(
        ll.LatLng(camera.center.latitude, camera.center.longitude),
        camera.zoom,
      );
      if (camera.bearing != 0) {
        mapController.rotate(camera.bearing);
      }
    } catch (e) {
      debugPrint('[LegacyMapAdapter] setCamera error: $e');
    }
  }

  EdgeInsets _viewportPadding = EdgeInsets.zero;
  double _cameraOffsetY = 0.0;

  EdgeInsets get viewportPadding => _viewportPadding;
  double get cameraOffsetY => _cameraOffsetY;

  @override
  void setViewportPadding(EdgeInsets insets) {
    _viewportPadding = insets;
    // Positive dy shifts camera North, moving vehicle marker coordinate DOWN on screen.
    // Center of padded viewport is shifted down by (bottom - top) / 2
    _cameraOffsetY = (insets.bottom - insets.top) / 2.0;
    if (_isFollowing && _lastVehicleState != null && _isReady) {
      _applyFollowCamera(
        _lastVehicleState!,
        followHeading: _cameraMode == MapCameraMode.followHeading,
      );
    }
  }

  void _applyFollowCamera(
    MapVehicleState vehicle, {
    required bool followHeading,
    double? zoom,
    double? bearing,
  }) {
    if (!_isReady) return;
    try {
      final pos = vehicle.position;
      final targetZoom = zoom ?? mapController.camera.zoom;
      mapController.move(
        ll.LatLng(pos.latitude, pos.longitude),
        targetZoom,
        offset: Offset(0, _cameraOffsetY),
      );
      if (followHeading) {
        mapController.rotate(bearing ?? vehicle.bearing);
      }
    } catch (e) {
      debugPrint('[LegacyMapAdapter] follow camera error: $e');
    }
  }

  bool _lastFollowHeading = false;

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

    if (_lastVehicleState != null && _isReady) {
      _applyFollowCamera(
        _lastVehicleState!,
        followHeading: followHeading,
        zoom: zoom,
        bearing: bearing,
      );
    }
    _notifyListeners();
  }

  @override
  void stopFollowing() {
    if (_isFollowing) {
      _isFollowing = false;
      _cameraMode = MapCameraMode.free;
      debugPrint('[Map] follow disabled by gesture');
      _notifyListeners();
    }
  }

  @override
  Future<void> recenter({double? zoom, double? pitch}) async {
    await followVehicle(
      zoom: zoom,
      pitch: pitch,
      followHeading: _lastFollowHeading,
    );
  }

  @override
  Future<void> setRoute(
    List<MapCoordinate> points, {
    List<double>? speedsKmh,
    List<Color>? pointColors,
  }) async {
    // Multi-color gradient lines aren't supported on the flutter_map
    // fallback; speedsKmh/pointColors are accepted only to satisfy the
    // interface.
    _route.clear();
    _route.addAll(points);
    _notifyListeners();
  }

  @override
  Future<void> appendRoutePoint(MapCoordinate point) async {
    _route.add(point);
    _notifyListeners();
  }

  @override
  Future<void> setVehiclePosition(
    MapVehicleState vehicle, {
    bool instant = false,
  }) async {
    _lastVehicleState = vehicle;

    if (_isFollowing && _isReady) {
      _applyFollowCamera(
        vehicle,
        followHeading: _cameraMode == MapCameraMode.followHeading,
      );
    }
    _notifyListeners();
  }

  @override
  Future<void> fitRoute(
    List<MapCoordinate> points, {
    double padding = 40.0,
  }) async {
    if (points.isEmpty) return;

    final bounds = MapBounds.fromPoints(points);
    if (bounds == null) return;
    _lastFittedCenter = bounds.center;

    if (!_isReady) return;

    try {
      final fmBounds = fm.LatLngBounds(
        ll.LatLng(bounds.southWest.latitude, bounds.southWest.longitude),
        ll.LatLng(bounds.northEast.latitude, bounds.northEast.longitude),
      );
      mapController.fitCamera(
        fm.CameraFit.bounds(
          bounds: fmBounds,
          padding: EdgeInsets.all(padding),
          maxZoom: 16.5,
        ),
      );
    } catch (e) {
      debugPrint('[LegacyMapAdapter] fitRoute error: $e');
    }
  }

  @override
  Future<void> setStyle(String styleUri) async {
    // flutter_map styles are managed at TileLayer level
  }

  @override
  Future<void> setPitch(double pitch) async {
    // flutter_map is 2D planar; pitch is ignored gracefully
  }

  @override
  Future<void> setBearing(double bearing) async {
    if (!_isReady) return;
    try {
      mapController.rotate(bearing);
    } catch (_) {}
  }

  @override
  Future<void> updateLocationPuckIdentity(Map<String, String> identity) async {
    // flutter_map uses custom overlay markers; handled at widget layer
  }

  @override
  Future<void> updatePuckBearing(double headingDeg) async {
    // flutter_map has no native location puck; handled at widget layer
  }
}

/// Extension mapping domain [MapCoordinate] to legacy [ll.LatLng].
extension MapCoordinateLegacyExtension on MapCoordinate {
  ll.LatLng toLatLng() => ll.LatLng(latitude, longitude);

  static MapCoordinate fromLatLng(ll.LatLng latLng) =>
      MapCoordinate(latLng.latitude, latLng.longitude);
}

extension LatLngMapCoordinateExtension on ll.LatLng {
  MapCoordinate toMapCoordinate() => MapCoordinate(latitude, longitude);
}

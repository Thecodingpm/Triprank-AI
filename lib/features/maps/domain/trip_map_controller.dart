import 'package:flutter/painting.dart';
import 'map_models.dart';

/// Provider-agnostic map controller interface.
///
/// Implementations (Legacy and Mapbox) encapsulate all native or library-specific
/// controller methods, ensuring that UI and tracking layers never depend directly
/// on Mapbox or flutter_map types.
abstract interface class ITripMapController {
  /// Whether the controller is ready to accept commands.
  bool get isReady;

  /// Current camera mode (free, follow, followHeading).
  MapCameraMode get cameraMode;

  /// Dynamic map viewport padding / camera edge insets to account for overlay UI.
  void setViewportPadding(EdgeInsets insets);

  /// Whether camera is currently actively following the vehicle.
  bool get isFollowing;

  /// Initialize any listeners or resources.
  Future<void> initialize();

  /// Release resources and listeners.
  void dispose();

  /// Programmatically move camera.
  Future<void> setCamera(MapCameraState camera);

  /// Enable auto-following of the vehicle position.
  Future<void> followVehicle({
    double? zoom,
    double? pitch,
    double? bearing,
    bool followHeading = false,
  });

  /// Stop auto-following (e.g. when user gestures or pans).
  void stopFollowing();

  /// Recenter on current vehicle position and re-engage follow mode.
  Future<void> recenter({double? zoom, double? pitch});

  /// Set the full route geometry.
  ///
  /// [pointColors] (one per point, e.g. driving quality) colors the line
  /// point-by-point. Otherwise [speedsKmh] colors it by recorded speed when
  /// the theme has [TripMapTheme.speedColorBands]. Implementations that
  /// can't draw multi-color lines ignore both.
  Future<void> setRoute(
    List<MapCoordinate> points, {
    List<double>? speedsKmh,
    List<Color>? pointColors,
  });

  /// Incrementally append a clean GPS point to the existing route.
  Future<void> appendRoutePoint(MapCoordinate point);

  /// Update the vehicle marker position, bearing, and speed.
  ///
  /// [instant] marks this as a deliberate reposition rather than the next
  /// sample in a continuous live feed — e.g. trip replay seeking/scrubbing,
  /// or placing the marker for the first time. Implementations' live-GPS
  /// safeguards (implausible-jump rejection, stationary-jitter deadband)
  /// exist only to filter noisy continuous tracking and must not swallow an
  /// intentional, possibly large, jump: honor it unconditionally.
  Future<void> setVehiclePosition(
    MapVehicleState vehicle, {
    bool instant = false,
  });

  /// Fit the map viewport to encompass the given route coordinates.
  Future<void> fitRoute(List<MapCoordinate> points, {double padding = 40.0});

  /// Set map style URI.
  Future<void> setStyle(String styleUri);

  /// Adjust camera pitch (degrees, 0 = top-down).
  Future<void> setPitch(double pitch);

  /// Adjust camera bearing (degrees, 0 = north, clockwise).
  Future<void> setBearing(double bearing);

  /// Update the live map location puck appearance (e.g. car avatar PFP, vehicle skin, emoji).
  Future<void> updateLocationPuckIdentity(Map<String, String> identity);

  /// Rotate the native location puck to a caller-supplied heading (degrees,
  /// 0 = true north, clockwise), bypassing the SDK's own compass/GPS-course
  /// tracking. Used when the app drives bearing itself (e.g. a fused,
  /// smoothed heading) instead of the raw device sensor.
  Future<void> updatePuckBearing(double headingDeg);
}

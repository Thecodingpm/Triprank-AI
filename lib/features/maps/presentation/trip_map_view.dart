import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import '../domain/map_config.dart';
import '../domain/map_models.dart';
import '../domain/trip_map_controller.dart';
import '../domain/trip_map_theme.dart';
import 'legacy_trip_map_adapter.dart';
import 'legacy_trip_map_view.dart';
import 'mapbox_trip_map_adapter.dart';
import 'mapbox_trip_map_view.dart';
import 'vehicle_motion_interpolator.dart';

/// Unified, provider-agnostic map widget for TripRank.
///
/// Automatically switches between [LegacyTripMapView] (flutter_map raster tiles)
/// and [MapboxTripMapView] (Mapbox vector tiles) based on the configured [MapConfig]
/// and token availability.
class TripMapView extends StatefulWidget {
  final MapProviderType? provider;
  final MapConfig? config;
  final List<MapCoordinate> route;

  /// Per-point speed (km/h), one entry per [route] point. Used only when
  /// [theme] sets `speedColorBands` and the Mapbox provider is active;
  /// ignored otherwise.
  final List<double>? routeSpeedsKmh;

  /// Per-point route colors (one per [route] point), e.g. from
  /// `RouteVisualization.pointColors`; takes precedence over speed coloring.
  final List<Color>? routePointColors;

  /// Overrides the configured Mapbox style for this map only.
  final String? styleUri;

  /// When set, the vehicle is drawn as an upright native marker with this
  /// image at the same smoothed position the camera follows, instead of
  /// the SDK puck (which lies flat and squashes on a tilted map).
  final Uint8List? selfMarkerImage;

  /// Screen-relative rotation (degrees) for [selfMarkerImage].
  final ValueListenable<double>? selfMarkerRotation;

  /// Optional 3D `.glb` Flutter asset path rendered via Mapbox's ModelLayer
  /// instead of a 2D marker when Mapbox is active.
  final String? vehicleModelAssetPath;

  /// Optional extra 3D `.glb` vehicles (e.g. friends / convoy participants).
  final List<Extra3dVehicleMarker> extra3dVehicles;
  final MapVehicleState? vehicleState;
  final MapCameraMode cameraMode;
  final TripMapTheme theme;
  final void Function(ITripMapController controller)? onMapReady;
  final VoidCallback? onGesture;
  final void Function(MapCameraState camera)? onCameraChanged;
  final bool showStartEndMarkers;
  final MapCoordinate? initialCenter;
  final double initialZoom;
  final EdgeInsets viewportPadding;
  final List<MapCustomMarker> customMarkers;
  final List<NativeMapMarker> nativeMarkers;
  final Widget Function(BuildContext context, MapVehicleState vehicle)?
  vehicleBuilder;
  final bool smoothVehicleMotion;
  final bool useNativeLocationPuck;

  const TripMapView({
    super.key,
    this.provider,
    this.config,
    this.route = const [],
    this.routeSpeedsKmh,
    this.routePointColors,
    this.styleUri,
    this.selfMarkerImage,
    this.selfMarkerRotation,
    this.vehicleModelAssetPath,
    this.extra3dVehicles = const [],
    this.vehicleState,
    this.cameraMode = MapCameraMode.free,
    this.theme = TripMapTheme.automotiveDark,
    this.onMapReady,
    this.onGesture,
    this.onCameraChanged,
    this.showStartEndMarkers = true,
    this.initialCenter,
    this.initialZoom = 16.0,
    this.viewportPadding = EdgeInsets.zero,
    this.customMarkers = const [],
    this.nativeMarkers = const [],
    this.vehicleBuilder,
    this.smoothVehicleMotion = false,
    this.useNativeLocationPuck = false,
  });

  @override
  State<TripMapView> createState() => _TripMapViewState();
}

class _TripMapViewState extends State<TripMapView>
    with SingleTickerProviderStateMixin {
  late final MapConfig _effectiveConfig;
  late final MapProviderType _effectiveProvider;

  LegacyTripMapAdapter? _legacyAdapter;
  MapboxTripMapAdapter? _mapboxAdapter;
  bool _mapboxInitError = false;
  late final AnimationController _motionController;
  MapVehicleState? _displayVehicle;
  MapVehicleState? _motionBegin;
  MapVehicleState? _motionEnd;
  DateTime? _lastTargetArrival;
  DateTime _lastMotionFrame = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _gestureIdleTimer;
  bool _isGesturing = false;

  @override
  void initState() {
    super.initState();
    _effectiveConfig = widget.config ?? MapConfig.defaults;
    _effectiveProvider = widget.provider ?? _effectiveConfig.provider;
    _displayVehicle = widget.vehicleState;
    _motionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addListener(_onMotionTick);

    _setupAdapters();
    if (widget.route.isNotEmpty) {
      _activeController?.setRoute(
        widget.route,
        speedsKmh: widget.routeSpeedsKmh,
        pointColors: widget.routePointColors,
      );
    }
    if (widget.vehicleState != null) {
      _activeController?.setVehiclePosition(
        widget.vehicleState!,
        instant: true,
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _activeController != null) {
        widget.onMapReady?.call(_activeController!);
      }
    });
  }

  void _onMotionTick() {
    final begin = _motionBegin;
    final end = _motionEnd;
    if (!mounted || begin == null || end == null) return;
    // Skip rebuilds while the user is actively dragging the map: the native
    // gesture is already competing for frame time, and the vehicle marker
    // catches up to its current interpolated position as soon as the
    // gesture ends.
    if (_isGesturing) return;
    final now = DateTime.now();
    if (!_motionController.isCompleted &&
        now.difference(_lastMotionFrame).inMilliseconds < 16) {
      return;
    }
    _lastMotionFrame = now;
    final interpolated = VehicleMotionInterpolator.interpolate(
      begin,
      end,
      Curves.linear.transform(_motionController.value),
    );
    setState(() {
      _displayVehicle = interpolated;
    });
    _activeController?.setVehiclePosition(interpolated);
  }

  void _handleGesture() {
    _isGesturing = true;
    _gestureIdleTimer?.cancel();
    _gestureIdleTimer = Timer(const Duration(milliseconds: 180), () {
      _isGesturing = false;
    });
    widget.onGesture?.call();
  }

  void _moveToVehicle(MapVehicleState target) {
    if (!widget.smoothVehicleMotion || _displayVehicle == null) {
      _motionController.stop();
      setState(() => _displayVehicle = target);
      // No glide to animate here — either this caller never wants one
      // (replay seeking/scrubbing, previews) or there's no prior position
      // to glide from. Mark it instant so the adapter's live-GPS-only
      // jump/jitter guards don't mistake a deliberate reposition for a
      // suspicious continuous-tracking sample and silently drop it.
      _activeController?.setVehiclePosition(target, instant: true);
      return;
    }
    final now = DateTime.now();
    final cadence = _lastTargetArrival == null
        ? 900
        : now.difference(_lastTargetArrival!).inMilliseconds;
    _lastTargetArrival = now;
    _motionBegin = _displayVehicle;
    _motionEnd = target;
    _motionController.duration = Duration(
      milliseconds: cadence.clamp(250, 1100),
    );
    _motionController.forward(from: 0);
  }

  List<MapCoordinate> get _displayRoute {
    final route = widget.route;
    final vehicle = _displayVehicle;
    if (!widget.smoothVehicleMotion || route.isEmpty || vehicle == null) {
      return route;
    }
    final result = List<MapCoordinate>.of(route);
    final target = _motionEnd?.position ?? vehicle.position;
    if (result.last == target) {
      result[result.length - 1] = vehicle.position;
    } else if (result.last != vehicle.position &&
        !_withinMeters(result.last, vehicle.position, 3.0)) {
      // Skip sub-3 m gaps: while parked this used to draw a short phantom
      // line from the first route point to GPS noise around the vehicle.
      result.add(vehicle.position);
    }
    return result;
  }

  static bool _withinMeters(MapCoordinate a, MapCoordinate b, double meters) {
    const metersPerDegree = 111320.0;
    final dLat = (a.latitude - b.latitude) * metersPerDegree;
    final dLon =
        (a.longitude - b.longitude) *
        metersPerDegree *
        math.cos(a.latitude * math.pi / 180.0);
    return dLat * dLat + dLon * dLon <= meters * meters;
  }

  void _setupAdapters() {
    if (_shouldUseMapbox) {
      try {
        if (_effectiveConfig.mapboxAccessToken.isNotEmpty) {
          mb.MapboxOptions.setAccessToken(_effectiveConfig.mapboxAccessToken);
        }
        bool lastMapboxReady = false;
        _mapboxAdapter = MapboxTripMapAdapter(
          onStateChanged: () {
            if (mounted) {
              final ready = _mapboxAdapter?.isReady == true;
              final becameReady = ready && !lastMapboxReady;
              if (ready != lastMapboxReady) {
                lastMapboxReady = ready;
                setState(() {});
              }
              if (becameReady) {
                if (_displayVehicle != null) {
                  _mapboxAdapter?.setVehiclePosition(
                    _displayVehicle!,
                    instant: true,
                  );
                }
                _mapboxAdapter?.setVehicle3DModel(widget.vehicleModelAssetPath);
                _mapboxAdapter?.setExtra3dVehicles(widget.extra3dVehicles);
                if (_displayRoute.isNotEmpty) {
                  _mapboxAdapter?.setRoute(
                    _displayRoute,
                    speedsKmh: widget.routeSpeedsKmh,
                    pointColors: widget.routePointColors,
                  );
                }
                widget.onMapReady?.call(_mapboxAdapter!);
              }
            }
          },
        );
        _mapboxAdapter!.setViewportPadding(widget.viewportPadding);
        _mapboxAdapter!.setVehicle3DModel(widget.vehicleModelAssetPath);
        _mapboxAdapter!.setExtra3dVehicles(widget.extra3dVehicles);
        debugPrint('[Map] provider=mapbox');
      } catch (e) {
        debugPrint('[Mapbox] token/init error: $e — fallback to legacy');
        _mapboxInitError = true;
        _setupLegacyAdapter();
      }
    } else {
      _setupLegacyAdapter();
    }
  }

  void _setupLegacyAdapter() {
    bool lastLegacyReady = false;
    _legacyAdapter = LegacyTripMapAdapter(
      onStateChanged: () {
        if (mounted) {
          final ready = _legacyAdapter?.isReady == true;
          final becameReady = ready && !lastLegacyReady;
          if (ready != lastLegacyReady) {
            lastLegacyReady = ready;
            setState(() {});
          }
          if (becameReady) {
            if (_displayVehicle != null) {
              _legacyAdapter?.setVehiclePosition(
                _displayVehicle!,
                instant: true,
              );
            }
            if (_displayRoute.isNotEmpty) {
              _legacyAdapter?.setRoute(_displayRoute);
            }
            widget.onMapReady?.call(_legacyAdapter!);
          }
        }
      },
    );
    _legacyAdapter!.setViewportPadding(widget.viewportPadding);
    debugPrint('[Map] provider=legacy');
  }

  bool get _shouldUseMapbox =>
      !_mapboxInitError &&
      _effectiveProvider == MapProviderType.mapbox &&
      _effectiveConfig.mapboxAccessToken.isNotEmpty;

  @override
  void didUpdateWidget(TripMapView oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.viewportPadding != oldWidget.viewportPadding) {
      _activeController?.setViewportPadding(widget.viewportPadding);
    }

    if (widget.vehicleModelAssetPath != oldWidget.vehicleModelAssetPath) {
      _mapboxAdapter?.setVehicle3DModel(widget.vehicleModelAssetPath);
    }

    if (!listEquals(widget.extra3dVehicles, oldWidget.extra3dVehicles)) {
      _mapboxAdapter?.setExtra3dVehicles(widget.extra3dVehicles);
    }

    if (widget.cameraMode != oldWidget.cameraMode) {
      if (widget.cameraMode == MapCameraMode.free) {
        _activeController?.stopFollowing();
      } else {
        _activeController?.followVehicle(
          followHeading: widget.cameraMode == MapCameraMode.followHeading,
        );
      }
    }

    final routeChanged =
        widget.route.length != oldWidget.route.length ||
        widget.routeSpeedsKmh != oldWidget.routeSpeedsKmh ||
        widget.routePointColors != oldWidget.routePointColors ||
        (widget.route.isNotEmpty &&
            oldWidget.route.isNotEmpty &&
            widget.route.last != oldWidget.route.last);

    if (routeChanged && !widget.smoothVehicleMotion) {
      _activeController?.setRoute(
        widget.route,
        speedsKmh: widget.routeSpeedsKmh,
        pointColors: widget.routePointColors,
      );
    }
    if (widget.vehicleState != oldWidget.vehicleState &&
        widget.vehicleState != null) {
      _moveToVehicle(widget.vehicleState!);
    }
  }

  ITripMapController? get _activeController =>
      _shouldUseMapbox ? _mapboxAdapter : _legacyAdapter;

  @override
  void dispose() {
    _gestureIdleTimer?.cancel();
    _motionController.dispose();
    _legacyAdapter?.dispose();
    _mapboxAdapter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_shouldUseMapbox && _mapboxAdapter != null) {
      final has3dVehicle = widget.vehicleModelAssetPath != null;
      return MapboxTripMapView(
        adapter: _mapboxAdapter!,
        route: _displayRoute,
        routeSpeedsKmh: widget.routeSpeedsKmh,
        routePointColors: widget.routePointColors,
        vehicleState: _displayVehicle,
        cameraMode: widget.cameraMode,
        theme: widget.theme,
        onGesture: _handleGesture,
        onCameraChanged: widget.onCameraChanged,
        showStartEndMarkers: widget.showStartEndMarkers,
        initialCenter: widget.initialCenter,
        initialZoom: widget.initialZoom,
        styleUri: widget.styleUri ?? _effectiveConfig.mapboxStyleUri,
        viewportPadding: widget.viewportPadding,
        customMarkers: widget.customMarkers,
        nativeMarkers: [
          ...widget.nativeMarkers,
          if (!has3dVehicle &&
              widget.selfMarkerImage != null &&
              _displayVehicle != null)
            NativeMapMarker(
              id: '__self__',
              coordinate: _displayVehicle!.position,
              image: widget.selfMarkerImage!,
              rotationListenable: widget.selfMarkerRotation,
              glide: false,
            ),
        ],
        vehicleBuilder: has3dVehicle ? null : widget.vehicleBuilder,
        useNativeLocationPuck: widget.useNativeLocationPuck,
      );
    }

    // Default & Fallback: Legacy flutter_map
    return LegacyTripMapView(
      adapter:
          _legacyAdapter ??
          LegacyTripMapAdapter(
            onStateChanged: () {
              if (mounted) setState(() {});
            },
          ),
      route: _displayRoute,
      vehicleState: _displayVehicle,
      cameraMode: widget.cameraMode,
      theme: widget.theme,
      onGesture: _handleGesture,
      onCameraChanged: widget.onCameraChanged,
      showStartEndMarkers: widget.showStartEndMarkers,
      initialCenter: widget.initialCenter,
      initialZoom: widget.initialZoom,
      customMarkers: widget.customMarkers,
      vehicleBuilder: widget.vehicleBuilder,
    );
  }
}

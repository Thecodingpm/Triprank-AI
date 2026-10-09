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

/// Unified, provider-agnostic map widget for TripRank.
///
/// Automatically switches between [LegacyTripMapView] (flutter_map raster tiles)
/// and [MapboxTripMapView] (Mapbox vector tiles) based on the configured [MapConfig]
/// and token availability.
class TripMapView extends StatefulWidget {
  final MapProviderType? provider;
  final MapConfig? config;
  final List<MapCoordinate> route;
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
  final Widget Function(BuildContext context, MapVehicleState vehicle)? vehicleBuilder;

  const TripMapView({
    super.key,
    this.provider,
    this.config,
    this.route = const [],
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
    this.vehicleBuilder,
  });

  @override
  State<TripMapView> createState() => _TripMapViewState();
}

class _TripMapViewState extends State<TripMapView> {
  late final MapConfig _effectiveConfig;
  late final MapProviderType _effectiveProvider;

  LegacyTripMapAdapter? _legacyAdapter;
  MapboxTripMapAdapter? _mapboxAdapter;
  bool _mapboxInitError = false;

  @override
  void initState() {
    super.initState();
    _effectiveConfig = widget.config ?? MapConfig.defaults;
    _effectiveProvider = widget.provider ?? _effectiveConfig.provider;

    _setupAdapters();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _activeController != null) {
        widget.onMapReady?.call(_activeController!);
      }
    });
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
              if (ready != lastMapboxReady) {
                lastMapboxReady = ready;
                setState(() {});
              }
              if (ready) {
                widget.onMapReady?.call(_mapboxAdapter!);
              }
            }
          },
        );
        _mapboxAdapter!.setViewportPadding(widget.viewportPadding);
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
          if (ready != lastLegacyReady) {
            lastLegacyReady = ready;
            setState(() {});
          }
          if (ready) {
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

    if (widget.onMapReady != oldWidget.onMapReady &&
        _activeController != null) {
      widget.onMapReady?.call(_activeController!);
    }

    if (widget.viewportPadding != oldWidget.viewportPadding) {
      _activeController?.setViewportPadding(widget.viewportPadding);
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
        (widget.route.isNotEmpty &&
            oldWidget.route.isNotEmpty &&
            widget.route.last != oldWidget.route.last);

    if (routeChanged && widget.route.isNotEmpty) {
      _activeController?.setRoute(widget.route);
    }
    if (widget.vehicleState != oldWidget.vehicleState &&
        widget.vehicleState != null) {
      _activeController?.setVehiclePosition(widget.vehicleState!);
    }
  }

  ITripMapController? get _activeController =>
      _shouldUseMapbox ? _mapboxAdapter : _legacyAdapter;

  @override
  void dispose() {
    _legacyAdapter?.dispose();
    _mapboxAdapter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_shouldUseMapbox && _mapboxAdapter != null) {
      return MapboxTripMapView(
        adapter: _mapboxAdapter!,
        route: widget.route,
        vehicleState: widget.vehicleState,
        cameraMode: widget.cameraMode,
        theme: widget.theme,
        onGesture: widget.onGesture,
        onCameraChanged: widget.onCameraChanged,
        showStartEndMarkers: widget.showStartEndMarkers,
        initialCenter: widget.initialCenter,
        initialZoom: widget.initialZoom,
        styleUri: _effectiveConfig.mapboxStyleUri,
        viewportPadding: widget.viewportPadding,
        customMarkers: widget.customMarkers,
        vehicleBuilder: widget.vehicleBuilder,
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
      route: widget.route,
      vehicleState: widget.vehicleState,
      cameraMode: widget.cameraMode,
      theme: widget.theme,
      onGesture: widget.onGesture,
      onCameraChanged: widget.onCameraChanged,
      showStartEndMarkers: widget.showStartEndMarkers,
      initialCenter: widget.initialCenter,
      initialZoom: widget.initialZoom,
      customMarkers: widget.customMarkers,
      vehicleBuilder: widget.vehicleBuilder,
    );
  }
}

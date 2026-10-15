import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:latlong2/latlong.dart' as ll;
import '../domain/map_models.dart';
import '../domain/trip_map_theme.dart';
import '../domain/trip_preview_map_style.dart';
import 'legacy_trip_map_adapter.dart';
import 'vehicle_marker_helper.dart';
import 'automotive_location_puck.dart';

/// Legacy FlutterMap widget implementation using raster tiles.
class LegacyTripMapView extends StatefulWidget {
  final LegacyTripMapAdapter adapter;
  final List<MapCoordinate> route;
  final MapVehicleState? vehicleState;
  final MapCameraMode cameraMode;
  final TripMapTheme theme;
  final VoidCallback? onGesture;
  final void Function(MapCameraState camera)? onCameraChanged;
  final bool showStartEndMarkers;
  final MapCoordinate? initialCenter;
  final double initialZoom;

  const LegacyTripMapView({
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
    this.customMarkers = const [],
    this.vehicleBuilder,
  });

  final List<MapCustomMarker> customMarkers;
  final Widget Function(BuildContext context, MapVehicleState vehicle)?
  vehicleBuilder;

  @override
  State<LegacyTripMapView> createState() => _LegacyTripMapViewState();
}

class _LegacyTripMapViewState extends State<LegacyTripMapView> {
  double _currentHeading = 0.0;
  MapCoordinate? _currentPos;

  @override
  void initState() {
    super.initState();
    _currentHeading = widget.vehicleState?.bearing ?? 0.0;
    _currentPos = widget.vehicleState?.position;
  }

  @override
  void didUpdateWidget(LegacyTripMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.vehicleState != null &&
        widget.vehicleState != oldWidget.vehicleState) {
      // Smooth heading wrap
      _currentHeading = VehicleMarkerHelper.interpolateHeading(
        _currentHeading,
        widget.vehicleState!.bearing,
        1.0,
      );
      _currentPos = widget.vehicleState!.position;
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

    final effectiveRoute = widget.route.isNotEmpty
        ? widget.route
        : widget.adapter.route;

    final effectiveVehicle = widget.vehicleState ?? widget.adapter.vehicleState;
    final isInteractive = widget.theme.isInteractive;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (isInteractive) {
          widget.adapter.stopFollowing();
          widget.onGesture?.call();
        }
      },
      child: fm.FlutterMap(
        mapController: widget.adapter.mapController,
        options: fm.MapOptions(
          initialCenter: ll.LatLng(
            effectiveCenter.latitude,
            effectiveCenter.longitude,
          ),
          initialZoom: widget.initialZoom,
          backgroundColor: const Color(0xFF07090D),
          interactionOptions: fm.InteractionOptions(
            flags: isInteractive
                ? fm.InteractiveFlag.all
                : fm.InteractiveFlag.none,
          ),
          onMapReady: () {
            widget.adapter.markReady();
            if (widget.cameraMode != MapCameraMode.free &&
                effectiveVehicle != null) {
              widget.adapter.followVehicle(
                followHeading: widget.cameraMode == MapCameraMode.followHeading,
              );
            }
          },
          onPositionChanged: (pos, hasGesture) {
            if (hasGesture && isInteractive) {
              widget.adapter.stopFollowing();
              widget.onGesture?.call();
            }
            if (widget.onCameraChanged != null) {
              widget.onCameraChanged!(
                MapCameraState(
                  center: MapCoordinate(
                    pos.center.latitude,
                    pos.center.longitude,
                  ),
                  zoom: pos.zoom,
                  bearing: pos.rotation,
                ),
              );
            }
          },
        ),
        children: [
          // If labels should be hidden (e.g. Dashboard preview), use label-free dark tiles
          if (widget.theme.hideLabels)
            fm.TileLayer(
              urlTemplate: TripPreviewMapStyle.rasterDarkNoLabels,
              userAgentPackageName: 'com.trippulse.trip_pulse_ai',
              maxZoom: 19,
              keepBuffer: 8,
              tileSize: 256,
              errorTileCallback: (tile, error, stackTrace) {},
              fallbackUrl: TripPreviewMapStyle.rasterDarkNoLabelsFallback,
            )
          else
            fm.TileLayer(
              urlTemplate:
                  'https://api.mapbox.com/styles/v1/mapbox/dark-v11/tiles/256/{z}/{x}/{y}@2x?access_token=pk.eyJ1IjoiMTB4ZW9uIiwiYSI6ImNtdXIxczE5MzBoaTEyeHNibGoxbWxhbXQifQ.7C8dFMMhv5MACptySiK3Xg',
              userAgentPackageName: 'com.trippulse.trip_pulse_ai',
              maxZoom: 19,
              keepBuffer: 8,
              tileSize: 256,
              errorTileCallback: (tile, error, stackTrace) {},
              fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            ),

          // Route polyline with casing & amber core
          if (effectiveRoute.length >= 2)
            fm.PolylineLayer(
              polylines: [
                // Outer casing layer
                if (widget.theme.outerRouteWidth > 0)
                  fm.Polyline(
                    points: effectiveRoute
                        .map((p) => ll.LatLng(p.latitude, p.longitude))
                        .toList(),
                    color: widget.theme.outerRouteColor,
                    strokeWidth: widget.theme.outerRouteWidth,
                  )
                else if (widget.theme.routeGlowWidth > 0)
                  fm.Polyline(
                    points: effectiveRoute
                        .map((p) => ll.LatLng(p.latitude, p.longitude))
                        .toList(),
                    color: widget.theme.routeGlowColor,
                    strokeWidth: widget.theme.routeGlowWidth,
                  ),
                // Main route layer
                fm.Polyline(
                  points: effectiveRoute
                      .map((p) => ll.LatLng(p.latitude, p.longitude))
                      .toList(),
                  color: widget.theme.routeColor.withValues(
                    alpha: widget.theme.routeOpacity,
                  ),
                  strokeWidth: widget.theme.routeWidth,
                ),
              ],
            ),

          // Custom, Start, End & Vehicle Markers
          fm.MarkerLayer(
            markers: [
              // Custom Markers (e.g. Friends live locations)
              ...widget.customMarkers.map(
                (m) => fm.Marker(
                  point: ll.LatLng(
                    m.coordinate.latitude,
                    m.coordinate.longitude,
                  ),
                  width: m.width,
                  height: m.height,
                  alignment: m.alignment,
                  child: m.child,
                ),
              ),

              // Start Marker
              if (widget.showStartEndMarkers && effectiveRoute.length >= 2)
                fm.Marker(
                  point: ll.LatLng(
                    effectiveRoute.first.latitude,
                    effectiveRoute.first.longitude,
                  ),
                  width: widget.theme.hideLabels ? 12 : 22,
                  height: widget.theme.hideLabels ? 12 : 22,
                  child: widget.theme.hideLabels
                      ? Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.theme.startMarkerColor,
                            border: Border.all(color: Colors.black, width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.5),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.theme.startMarkerColor,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: widget.theme.startMarkerColor.withValues(
                                  alpha: 0.6,
                                ),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.play_arrow_rounded,
                              size: 12,
                              color: Colors.black,
                            ),
                          ),
                        ),
                ),

              // End Marker (if trip finished or route preview)
              if (widget.showStartEndMarkers &&
                  effectiveRoute.length >= 2 &&
                  widget.cameraMode == MapCameraMode.free)
                fm.Marker(
                  point: ll.LatLng(
                    effectiveRoute.last.latitude,
                    effectiveRoute.last.longitude,
                  ),
                  width: widget.theme.hideLabels ? 14 : 22,
                  height: widget.theme.hideLabels ? 14 : 22,
                  child: widget.theme.hideLabels
                      ? Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.transparent,
                            border: Border.all(
                              color: widget.theme.endMarkerColor,
                              width: 2.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.5),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Container(
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: widget.theme.endMarkerColor,
                              ),
                            ),
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.theme.endMarkerColor,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: widget.theme.endMarkerColor.withValues(
                                  alpha: 0.6,
                                ),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.stop_rounded,
                              size: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                ),

              // Vehicle Marker (Navigation Arrow or Custom Vehicle Builder)
              if (effectiveVehicle != null && widget.theme.showLocationPuck)
                fm.Marker(
                  point: ll.LatLng(
                    effectiveVehicle.position.latitude,
                    effectiveVehicle.position.longitude,
                  ),
                  width: widget.vehicleBuilder != null
                      ? 120
                      : 96 * widget.theme.vehicleScale,
                  height: widget.vehicleBuilder != null
                      ? 120
                      : 96 * widget.theme.vehicleScale,
                  alignment: Alignment.center,
                  child: widget.vehicleBuilder != null
                      ? widget.vehicleBuilder!(context, effectiveVehicle)
                      : _VehicleNavigationArrow(
                          heading: _currentHeading,
                          color: widget.theme.vehicleColor,
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VehicleNavigationArrow extends StatelessWidget {
  final double heading;
  final Color color;

  const _VehicleNavigationArrow({required this.heading, required this.color});

  @override
  Widget build(BuildContext context) =>
      AutomotiveLocationPuck(heading: heading, size: 96);
}

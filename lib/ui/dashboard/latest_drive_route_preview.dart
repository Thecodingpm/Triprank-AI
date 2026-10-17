import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/maps/domain/map_config.dart';
import '../../features/maps/domain/map_models.dart';
import '../../features/maps/domain/trip_map_controller.dart';
import '../../features/maps/domain/trip_preview_map_style.dart';
import '../../features/maps/presentation/trip_map_view.dart';
import '../../features/trip_recording/models/trip.dart';
import '../../features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

/// Clean, automotive-dark route preview card for the TripRank Dashboard.
///
/// Designed as a premium static preview (reminiscent of Strava activity previews
/// combined with TripRank's black & amber aesthetic):
/// - Clean dark map base with zero text or label clutter.
/// - Prominent warm amber recorded route with subtle dark separation casing.
/// - Minimal start/end dot markers (no oversized pins).
/// - Automatically fitted to camera bounds (~65–80% usable card area).
/// - Non-interactive within dashboard (tap opens full recap / details).
/// - Shared renderer for both Demo and Real trips.
class LatestDriveRoutePreview extends ConsumerStatefulWidget {
  /// Cleaned list of coordinates forming the trip route.
  final List<MapCoordinate> route;

  /// Optional start coordinate override (defaults to [route.firstOrNull]).
  final MapCoordinate? startCoordinate;

  /// Optional end coordinate override (defaults to [route.lastOrNull]).
  final MapCoordinate? endCoordinate;

  /// Whether this preview is displaying demo data.
  final bool isDemo;

  /// Whether route is currently loading.
  final bool isLoading;

  /// Optional trip ID used for lazy cloud route downloading if route is empty.
  final String? tripId;

  /// Callback when user taps the preview card.
  final VoidCallback? onTap;

  /// Card aspect ratio (defaults to 1.85 ~ cinematic 16:9).
  final double aspectRatio;

  /// Camera bounds edge padding in logical pixels.
  final double padding;

  /// Whether to attempt lazy cloud route fetch if route is empty.
  final bool enableLazyFetch;

  /// Optional map provider override (e.g. MapProviderType.legacy for tests).
  final MapProviderType? mapProvider;

  /// Optional map configuration override.
  final MapConfig? mapConfig;

  const LatestDriveRoutePreview({
    super.key,
    required this.route,
    this.startCoordinate,
    this.endCoordinate,
    this.isDemo = false,
    this.isLoading = false,
    this.tripId,
    this.enableLazyFetch = false,
    this.mapProvider,
    this.mapConfig,
    this.onTap,
    this.aspectRatio = 1.85,
    this.padding = 32.0,
  });

  /// Factory constructor to create preview from a domain [Trip].
  factory LatestDriveRoutePreview.fromTrip({
    Key? key,
    required Trip trip,
    bool isDemo = false,
    bool isLoading = false,
    bool enableLazyFetch = false,
    MapProviderType? mapProvider,
    MapConfig? mapConfig,
    VoidCallback? onTap,
    double aspectRatio = 1.85,
    double padding = 32.0,
  }) {
    final cleanRoute = trip.route
        .where(
          (p) =>
              p.latitude.isFinite &&
              p.longitude.isFinite &&
              p.latitude.abs() <= 90 &&
              p.longitude.abs() <= 180,
        )
        .map((p) => MapCoordinate(p.latitude, p.longitude))
        .toList();

    return LatestDriveRoutePreview(
      key: key ?? ValueKey(trip.id),
      route: cleanRoute,
      startCoordinate: cleanRoute.firstOrNull,
      endCoordinate: cleanRoute.lastOrNull,
      isDemo: isDemo,
      isLoading: isLoading,
      tripId: trip.id,
      enableLazyFetch: enableLazyFetch,
      mapProvider: mapProvider,
      mapConfig: mapConfig,
      onTap: onTap,
      aspectRatio: aspectRatio,
      padding: padding,
    );
  }

  @override
  ConsumerState<LatestDriveRoutePreview> createState() =>
      _LatestDriveRoutePreviewState();
}

class _LatestDriveRoutePreviewState
    extends ConsumerState<LatestDriveRoutePreview> {
  ITripMapController? _controller;
  bool _fitted = false;
  List<MapCoordinate> _lazyRoute = const [];
  bool _isFetchingLazyRoute = false;

  List<MapCoordinate> get _effectiveRoute =>
      widget.route.isNotEmpty ? widget.route : _lazyRoute;

  bool get _effectiveLoading => widget.isLoading || _isFetchingLazyRoute;

  @override
  void initState() {
    super.initState();
    _checkLazyFetch();
  }

  @override
  void didUpdateWidget(LatestDriveRoutePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.route, widget.route) ||
        oldWidget.tripId != widget.tripId) {
      _fitted = false;
      _lazyRoute = const [];
      _checkLazyFetch();
      if (_controller != null && _effectiveRoute.length >= 2) {
        _fitCamera(_controller!);
      }
    }
  }

  void _checkLazyFetch() {
    if (widget.enableLazyFetch &&
        widget.route.isEmpty &&
        widget.tripId != null &&
        !widget.isDemo &&
        !widget.isLoading &&
        !_isFetchingLazyRoute) {
      _fetchLazyCloudRoute(widget.tripId!);
    }
  }

  Future<void> _fetchLazyCloudRoute(String tripId) async {
    setState(() {
      _isFetchingLazyRoute = true;
    });

    try {
      final repo = ref.read(tripRepositoryProvider);
      final trip = await repo.getTripById(tripId);
      if (trip != null && trip.route.isNotEmpty && mounted) {
        final clean = trip.route
            .where(
              (p) =>
                  p.latitude.isFinite &&
                  p.longitude.isFinite &&
                  p.latitude.abs() <= 90 &&
                  p.longitude.abs() <= 180,
            )
            .map((p) => MapCoordinate(p.latitude, p.longitude))
            .toList();

        setState(() {
          _lazyRoute = clean;
          _isFetchingLazyRoute = false;
        });

        if (_controller != null && clean.length >= 2) {
          _fitCamera(_controller!);
        }
        return;
      }
    } catch (e) {
      debugPrint('[LatestDriveRoutePreview] lazy fetch error: $e');
    }

    if (mounted) {
      setState(() {
        _isFetchingLazyRoute = false;
      });
    }
  }

  void _fitCamera(ITripMapController controller) {
    final route = _effectiveRoute;
    if (route.length < 2 || !controller.isReady) return;

    _fitted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.isReady) return;
      controller.setRoute(route);
      controller.fitRoute(route, padding: widget.padding);
    });
  }

  @override
  Widget build(BuildContext context) {
    final route = _effectiveRoute;
    final hasMapPoint = route.isNotEmpty;
    final hasRoute = route.length >= 2;
    final bounds = hasRoute ? MapBounds.fromPoints(route) : null;
    final initialCenter = bounds?.center ?? route.firstOrNull;

    return Semantics(
      button: true,
      label: 'Latest drive route preview',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF222222), width: 1.0),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: AspectRatio(
              aspectRatio: widget.aspectRatio,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: _buildBody(hasMapPoint, hasRoute, route, initialCenter),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    bool hasMapPoint,
    bool hasRoute,
    List<MapCoordinate> route,
    MapCoordinate? initialCenter,
  ) {
    if (_effectiveLoading) {
      return const _DarkLoadingSurface();
    }

    if (!hasMapPoint) {
      return const _EmptyRouteFallback();
    }

    return Stack(
      key: ValueKey('preview-map-${route.length}'),
      fit: StackFit.expand,
      children: [
        // Static route preview map with dedicated label-free automotive styling
        IgnorePointer(
          child: TripMapView(
            key: ValueKey('map-${widget.tripId ?? route.first.hashCode}'),
            provider: widget.mapProvider,
            config: widget.mapConfig,
            route: route,
            initialCenter: initialCenter,
            initialZoom: hasRoute ? 16 : 15,
            theme: TripPreviewMapStyle.previewTheme,
            showStartEndMarkers: hasRoute,
            customMarkers: hasRoute
                ? const []
                : [
                    MapCustomMarker(
                      id: 'recorded-location',
                      coordinate: route.first,
                      width: 18,
                      height: 18,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(color: Colors.black, width: 3),
                        ),
                      ),
                    ),
                  ],
            cameraMode: MapCameraMode.free,
            onMapReady: (controller) {
              _controller = controller;
              if (hasRoute) {
                controller.setRoute(route);
              }
              if (!_fitted && controller.isReady) {
                _fitCamera(controller);
              }
            },
          ),
        ),
      ],
    );
  }
}

/// Premium dark placeholder while route is being lazily fetched.
class _DarkLoadingSurface extends StatelessWidget {
  const _DarkLoadingSurface();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D0E12),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    TripPreviewMapStyle.amberAccent.withValues(alpha: 0.8),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Loading route preview…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.5),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fallback surface when a trip has no recorded GPS points.
class _EmptyRouteFallback extends StatelessWidget {
  const _EmptyRouteFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0F1115),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.alt_route_rounded,
              size: 26,
              color: Colors.white.withValues(alpha: 0.25),
            ),
            const SizedBox(height: 8),
            Text(
              'Route unavailable',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

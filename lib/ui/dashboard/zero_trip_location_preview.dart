import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/location/social_location_source.dart';
import '../../features/maps/domain/map_config.dart';
import '../../features/maps/domain/map_models.dart';
import '../../features/maps/domain/trip_preview_map_style.dart';
import '../../features/maps/presentation/trip_map_view.dart';
import 'dashboard_overview.dart';

/// Clean, real Mapbox current-location preview card for brand-new TripRank users
/// with zero recorded trips.
///
/// Principles:
/// - ABSOLUTELY NO FAKE DATA: No fake routes, no fake history, no fake coordinates.
/// - Shows user's REAL current position using the existing [socialLocationProvider].
/// - Displays the restrained copy:
///     "YOUR FIRST ROUTE STARTS HERE"
///     "Start a drive and your route will appear here."
/// - The real map remains the visual focus behind a subtle bottom gradient overlay.
/// - Graceful fallback when location permission is not granted or temporarily locating.
class ZeroTripLocationPreview extends ConsumerWidget {
  final MapProviderType? mapProvider;
  final MapConfig? mapConfig;
  final double aspectRatio;
  final VoidCallback? onTap;

  const ZeroTripLocationPreview({
    super.key,
    this.mapProvider,
    this.mapConfig,
    this.aspectRatio = 1.85,
    this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locationState = ref.watch(socialLocationProvider);
    final location = locationState.valueOrNull;
    final sample = location?.sample;
    final hasRealLocation =
        location?.status == SocialLocationStatus.ready && sample != null;

    return Semantics(
      label: 'Your first route preview',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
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
              aspectRatio: aspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasRealLocation)
                    _buildRealLocationMap(sample)
                  else if (location?.status == SocialLocationStatus.locating)
                    const _ZeroTripLocatingSurface()
                  else
                    const _ZeroTripDarkSurface(),
                  _buildRestrainedOverlay(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRealLocationMap(SocialLocationSample sample) {
    final coordinate = MapCoordinate(sample.latitude, sample.longitude);
    return IgnorePointer(
      child: TripMapView(
        key: const ValueKey('zero-trip-current-location-map'),
        provider: mapProvider,
        config: mapConfig,
        route: const [], // ABSOLUTELY NO FAKE ROUTE
        initialCenter: coordinate,
        initialZoom: 15.5,
        theme: TripPreviewMapStyle.previewTheme.copyWith(
          showLocationPuck: true,
          isInteractive: false,
        ),
        vehicleState: MapVehicleState(
          position: coordinate,
          bearing: sample.heading.isFinite ? sample.heading : 0.0,
        ),
        cameraMode: MapCameraMode.free,
        showStartEndMarkers: false,
      ),
    );
  }

  Widget _buildRestrainedOverlay() {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 14),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Color(0xB3000000),
              Color(0xF2000000),
            ],
            stops: [0.0, 0.45, 1.0],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'YOUR FIRST ROUTE STARTS HERE',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.95),
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 3),
            const Text(
              'Start a drive and your route will appear here.',
              style: TextStyle(
                color: DashboardOverview.secondary,
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZeroTripLocatingSurface extends StatelessWidget {
  const _ZeroTripLocatingSurface();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0F1115),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: TripPreviewMapStyle.amberAccent.withValues(alpha: 0.8),
                boxShadow: [
                  BoxShadow(
                    color: TripPreviewMapStyle.amberAccent.withValues(alpha: 0.4),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Locating position…',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.4),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _ZeroTripDarkSurface extends StatelessWidget {
  const _ZeroTripDarkSurface();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF111216),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.explore_outlined,
              size: 28,
              color: Colors.white.withValues(alpha: 0.22),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

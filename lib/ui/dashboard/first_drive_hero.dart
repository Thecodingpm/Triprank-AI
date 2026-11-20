import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../features/location/social_location_source.dart';
import '../../features/maps/domain/map_models.dart';
import '../../features/maps/domain/trip_map_controller.dart';
import '../../features/maps/domain/trip_preview_map_style.dart';
import '../../features/maps/presentation/trip_map_view.dart';
import '../widgets/slide_to_confirm.dart';
import '../widgets/text_morph.dart';

/// Dashboard for a signed-in user with no recorded trips yet: one clear
/// action over a full-screen live map of where they actually are, instead of
/// a page of zeroed-out stats.
class FirstDriveHero extends ConsumerStatefulWidget {
  final Widget header;
  final Key startKey;
  final Future<void> Function() onStartTrip;

  const FirstDriveHero({
    super.key,
    required this.header,
    required this.startKey,
    required this.onStartTrip,
  });

  @override
  ConsumerState<FirstDriveHero> createState() => _FirstDriveHeroState();
}

class _FirstDriveHeroState extends ConsumerState<FirstDriveHero> {
  // Where the user's position sits on screen, as fractions of width/height:
  // right of center and mid-height, the open area between the top-left
  // headline and the bottom slider.
  static const double _markerX = 0.64;
  static const double _markerY = 0.56;
  // Country level: a phone-width view spans roughly 20 degrees of longitude,
  // enough for the user's whole country and its neighbours.
  static const double _zoom = 3.8;

  ITripMapController? _map;
  bool _mapReady = false;
  Size _size = Size.zero;

  /// Camera center that puts [user] at the marker point on screen instead
  /// of dead center, using Web Mercator's degrees per logical pixel (512px
  /// tiles) at [_zoom].
  MapCoordinate _cameraCenterFor(MapCoordinate user) {
    final degreesPerPixel = 360 / (512 * math.pow(2, _zoom));
    final dx = (_markerX - 0.5) * _size.width;
    final dy = (_markerY - 0.5) * _size.height;
    return MapCoordinate(
      user.latitude +
          dy * degreesPerPixel * math.cos(user.latitude * math.pi / 180),
      user.longitude - dx * degreesPerPixel,
    );
  }

  void _recenter(SocialLocationSample sample) {
    HapticFeedback.selectionClick();
    _map?.setCamera(
      MapCameraState(
        center: _cameraCenterFor(
          MapCoordinate(sample.latitude, sample.longitude),
        ),
        zoom: _zoom,
      ),
    );
  }

  // Once permission/service is truly denied, the OS will not show its
  // native prompt again — only Settings can grant it back, so that's the
  // only actionable thing we can offer instead of a blank screen.
  Future<void> _handleLocationAction(SocialLocationStatus status) async {
    HapticFeedback.selectionClick();
    if (status == SocialLocationStatus.serviceDisabled) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = ref.watch(socialLocationProvider).valueOrNull;
    final sample = location?.status == SocialLocationStatus.ready
        ? location?.sample
        : null;
    final needsLocationAction = switch (location?.status) {
      SocialLocationStatus.serviceDisabled ||
      SocialLocationStatus.permissionDenied ||
      SocialLocationStatus.permissionDeniedForever ||
      SocialLocationStatus.unavailable => true,
      _ => false,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final height = constraints.maxHeight;
        final topInset = MediaQuery.paddingOf(context).top;

        return Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF0B0B0D))),
            if (sample != null)
              Positioned.fill(
                child: AnimatedOpacity(
                  opacity: _mapReady ? 1 : 0,
                  duration: const Duration(milliseconds: 500),
                  child: TripMapView(
                    key: const ValueKey('first-drive-location-map'),
                    route: const [],
                    initialCenter: _cameraCenterFor(
                      MapCoordinate(sample.latitude, sample.longitude),
                    ),
                    initialZoom: _zoom,
                    theme: TripPreviewMapStyle.previewTheme.copyWith(
                      // The map's own puck tracks real GPS and stays put on
                      // the map while it's panned, zoomed or rotated.
                      showLocationPuck: true,
                      isInteractive: true,
                      hideLabels: false,
                    ),
                    useNativeLocationPuck: true,
                    cameraMode: MapCameraMode.free,
                    showStartEndMarkers: false,
                    onMapReady: (controller) {
                      _map = controller;
                      if (mounted && !_mapReady) {
                        setState(() => _mapReady = true);
                      }
                    },
                  ),
                ),
              ),
            // Darken the left side, where the headline sits, and leave the
            // map clear on the right.
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [Color(0xD9000000), Colors.transparent],
                      stops: [0.0, 0.6],
                    ),
                  ),
                ),
              ),
            ),
            // Top for the header and headline, bottom for the slider.
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xCC000000),
                        Colors.transparent,
                        Colors.transparent,
                        Colors.black,
                      ],
                      stops: [0.0, 0.32, 0.72, 0.96],
                    ),
                  ),
                ),
              ),
            ),
            // Stand-in until the real map and its own puck are up.
            if (!_mapReady && needsLocationAction)
              Positioned(
                left: 24,
                right: 24,
                top: height * _markerY - 70,
                child: _LocationIssueCard(
                  status: location!.status,
                  message: location.message,
                  onOpenSettings: () => _handleLocationAction(location.status),
                ),
              )
            else if (!_mapReady)
              Positioned(
                left: _size.width * _markerX - 80,
                top: height * _markerY - 80,
                width: 160,
                height: 160,
                child: IgnorePointer(
                  child: _LocationPulse(
                    locating:
                        location == null ||
                        location.status == SocialLocationStatus.locating,
                    hasLocation: sample != null,
                  ),
                ),
              ),
            Positioned.fill(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                // Empty space between the headline and slider passes touches
                // through to the map underneath.
                hitTestBehavior: HitTestBehavior.deferToChild,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: height),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SafeArea(bottom: false, child: widget.header),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(24, 28, 24, 0),
                          child: _FirstDriveHeadline(),
                        ),
                        // Keeps the marker's open area clear on short screens.
                        const Spacer(),
                        const SizedBox(height: 120),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                          child: SlideToConfirm(
                            key: widget.startKey,
                            label: 'Slide to start your first drive',
                            onConfirm: widget.onStartTrip,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_mapReady && sample != null)
              Positioned(
                top: topInset + 14,
                right: 16,
                child: Semantics(
                  button: true,
                  label: 'Back to my location',
                  child: GestureDetector(
                    onTap: () => _recenter(sample),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xE6111111),
                        border: Border.all(color: const Color(0xFF2A2A2A)),
                      ),
                      child: const Icon(
                        Icons.near_me_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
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

class _FirstDriveHeadline extends StatelessWidget {
  const _FirstDriveHeadline();

  static const _headlineStyle = TextStyle(
    color: Colors.white,
    fontSize: 46,
    fontWeight: FontWeight.w600,
    height: 1.04,
    letterSpacing: -1.6,
  );

  // Light-to-deep metallic gold, top to bottom.
  static const _gold = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF7E3A1), Color(0xFFE0B556), Color(0xFFB0812C)],
    stops: [0.0, 0.55, 1.0],
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          label: 'Make every drive count.',
          excludeSemantics: true,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Make\nevery drive', style: _headlineStyle),
              // Shrinks rather than overflows with very large text sizes.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: TextMorph(
                  words: ['count.', 'safer.', 'smoother.', 'smarter.'],
                  style: _headlineStyle,
                  gradient: _gold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shown in place of the map when location is unavailable for a reason the
/// user can actually fix — permission denied, service off, or a transient
/// failure. The OS will not re-show its own permission prompt once denied,
/// so Settings is the only real next step we can offer.
class _LocationIssueCard extends StatelessWidget {
  final SocialLocationStatus status;
  final String? message;
  final VoidCallback onOpenSettings;

  const _LocationIssueCard({
    required this.status,
    required this.message,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final icon = status == SocialLocationStatus.serviceDisabled
        ? Icons.location_off_rounded
        : Icons.location_disabled_rounded;
    final buttonLabel = status == SocialLocationStatus.serviceDisabled
        ? 'Turn on location'
        : 'Open Settings';
    // Unavailable is transient and self-heals via the background retry
    // loop, so there's nothing useful for the user to tap.
    final showButton = status != SocialLocationStatus.unavailable;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: const Color(0xE6111111),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2A2A2A)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: const Color(0xFFE0B556), size: 28),
          const SizedBox(height: 10),
          Text(
            message ?? 'We need your location to show the map.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
          if (showButton) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onOpenSettings,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE0B556),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  buttonLabel,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The user's position: a solid ring-and-dot marker with a soft expanding
/// pulse while live location is available.
class _LocationPulse extends StatefulWidget {
  final bool locating;
  final bool hasLocation;

  const _LocationPulse({required this.locating, required this.hasLocation});

  @override
  State<_LocationPulse> createState() => _LocationPulseState();
}

class _LocationPulseState extends State<_LocationPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  // Only pulse while the marker is actually shown and motion is allowed.
  void _syncPulse() {
    if (!widget.hasLocation || MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(_LocationPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.hasLocation) {
      return Center(
        child: widget.locating
            ? Text(
                'Locating you…',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              )
            : const SizedBox.shrink(),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOut.transform(_controller.value);
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 44 + 116 * t,
              height: 44 + 116 * t,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.14 * (1 - t)),
              ),
            ),
            child!,
          ],
        );
      },
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: Colors.black, width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.35),
              blurRadius: 14,
            ),
          ],
        ),
        child: Center(
          child: Container(
            width: 12,
            height: 12,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black,
            ),
          ),
        ),
      ),
    );
  }
}

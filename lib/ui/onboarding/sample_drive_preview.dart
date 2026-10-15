import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'sample_route.dart';

/// Real dark street tiles with a road-following demo route, never user data.
class SampleDrivePreview extends StatefulWidget {
  final bool active;
  final bool motorbike;
  final bool showCaption;
  final double height;
  final TileProvider? tileProvider;
  final List<LatLng>? route;
  const SampleDrivePreview({
    super.key,
    this.active = true,
    this.motorbike = false,
    this.showCaption = true,
    this.height = 260,
    this.tileProvider,
    this.route,
  });
  @override
  State<SampleDrivePreview> createState() => _SampleDrivePreviewState();
}

class _SampleDrivePreviewState extends State<SampleDrivePreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  final _map = MapController();
  NetworkTileProvider _network = NetworkTileProvider(silenceExceptions: true);

  List<LatLng> get _effectiveRoute =>
      (widget.route != null && widget.route!.length >= 2)
      ? widget.route!
      : sampleRoute;

  late List<double> _lengths = _calcLengths();

  List<double> _calcLengths() {
    final r = _effectiveRoute;
    return List.generate(
      r.length - 1,
      (i) => const Distance().as(LengthUnit.Meter, r[i], r[i + 1]),
    );
  }

  Timer? _timeout;
  bool _loaded = false;
  bool _animationStarted = false;
  bool _failed = false;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _startTimeout();
  }

  void _startTimeout() {
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 12), () {
      if (mounted && !_loaded) setState(() => _failed = true);
    });
  }

  void _tileReady() {
    if (_loaded) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loaded) return;
      _timeout?.cancel();
      setState(() {
        _loaded = true;
        _failed = false;
      });
      _startRouteAnimation();
    });
  }

  void _startRouteAnimation() {
    if (!_loaded || !widget.active || _animationStarted) return;
    _animationStarted = true;
    if (MediaQuery.of(context).disableAnimations) {
      _animation.value = 1;
    } else {
      _animation.forward();
    }
  }

  @override
  void didUpdateWidget(SampleDrivePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.route, widget.route)) {
      _lengths = _calcLengths();
      final route = _effectiveRoute;
      _map.move(route[route.length ~/ 2], 14);
      _animationStarted = false;
      _animation.value = 0;
      _startRouteAnimation();
    }
    if (!oldWidget.active && widget.active) _startRouteAnimation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded && MediaQuery.of(context).disableAnimations) {
      _animation.value = 1;
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _animation.dispose();
    _map.dispose();
    super.dispose();
  }

  List<LatLng> _visibleRoute(double fraction) {
    final route = _effectiveRoute;
    var remaining = _lengths.fold<double>(0, (a, b) => a + b) * fraction;
    final points = <LatLng>[route.first];
    for (var i = 0; i < _lengths.length; i++) {
      if (remaining >= _lengths[i]) {
        points.add(route[i + 1]);
        remaining -= _lengths[i];
      } else {
        final t = _lengths[i] == 0 ? 0.0 : remaining / _lengths[i];
        points.add(
          LatLng(
            route[i].latitude + (route[i + 1].latitude - route[i].latitude) * t,
            route[i].longitude +
                (route[i + 1].longitude - route[i].longitude) * t,
          ),
        );
        break;
      }
    }
    return points;
  }

  Widget _dot({bool filled = true}) => Container(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: filled ? Colors.white : const Color(0xFF151515),
      border: Border.all(color: Colors.white, width: 2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final route = _effectiveRoute;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: widget.height,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    backgroundColor: const Color(0xFF111315),
                    initialCenter: route[route.length ~/ 2],
                    initialZoom: 14,
                    initialCameraFit: CameraFit.bounds(
                      bounds: LatLngBounds.fromPoints(route),
                      padding: const EdgeInsets.fromLTRB(36, 32, 36, 44),
                    ),
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    TileLayer(
                      key: ValueKey(_attempt),
                      urlTemplate:
                          'https://api.mapbox.com/styles/v1/mapbox/dark-v11/tiles/256/{z}/{x}/{y}@2x?access_token=${MapConfig.defaults.mapboxAccessToken}',
                      userAgentPackageName: 'com.trippulse.trip_pulse_ai',
                      tileProvider: widget.tileProvider ?? _network,
                      tileDisplay: const TileDisplay.instantaneous(),
                      tileBuilder: (context, tileWidget, tile) =>
                          ListenableBuilder(
                            listenable: tile,
                            builder: (context, _) {
                              if (tile.loadFinishedAt != null &&
                                  !tile.loadError &&
                                  (tile.imageInfo?.image.width ?? 0) > 1) {
                                _tileReady();
                              }
                              return tileWidget;
                            },
                          ),
                      errorTileCallback: (tile, error, stack) {},
                    ),
                    if (_loaded)
                      AnimatedBuilder(
                        animation: _animation,
                        builder: (context, _) {
                          final animatedRoute = _visibleRoute(
                            Curves.easeInOut.transform(_animation.value),
                          );
                          return Stack(
                            children: [
                              PolylineLayer(
                                polylines: [
                                  Polyline(
                                    points: route,
                                    strokeWidth: 2,
                                    color: const Color(0x55FFFFFF),
                                  ),
                                  Polyline(
                                    points: animatedRoute,
                                    strokeWidth: 3,
                                    color: Colors.white,
                                  ),
                                ],
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: route.first,
                                    width: 10,
                                    height: 10,
                                    child: _dot(filled: false),
                                  ),
                                  Marker(
                                    point: animatedRoute.last,
                                    width: 12,
                                    height: 12,
                                    child: _dot(),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    RichAttributionWidget(
                      showFlutterMapAttribution: false,
                      popupBackgroundColor: const Color(0xFF171717),
                      openButton: (context, open) => IconButton(
                        onPressed: open,
                        icon: const Icon(
                          Icons.info_outline,
                          color: Colors.white54,
                          size: 16,
                        ),
                      ),
                      attributions: [
                        TextSourceAttribution(
                          '© Mapbox',
                          onTap: () => launchUrl(
                            Uri.parse('https://www.mapbox.com/about/maps/'),
                          ),
                        ),
                        TextSourceAttribution(
                          '© OpenStreetMap',
                          onTap: () => launchUrl(
                            Uri.parse(
                              'https://www.openstreetmap.org/copyright',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (widget.showCaption)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC111111),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: const Text(
                        'EXAMPLE ROUTE',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                if (!_loaded)
                  Positioned.fill(
                    child: ColoredBox(
                      color: const Color(0xFF111315),
                      child: Center(
                        child: _failed
                            ? TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _failed = false;
                                    _attempt++;
                                    _network = NetworkTileProvider(
                                      silenceExceptions: true,
                                    );
                                  });
                                  _startTimeout();
                                },
                                icon: const Icon(
                                  Icons.refresh,
                                  color: Colors.white,
                                ),
                                label: const Text(
                                  'Retry map',
                                  style: TextStyle(color: Colors.white),
                                ),
                              )
                            : const Text(
                                'Loading map…',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 13,
                                ),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

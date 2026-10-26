import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'sample_route.dart';

/// A real street-map preview using road-following sample geometry.
///
/// The widget stays mounted before this onboarding step becomes visible, so
/// its tiles are normally already in memory when the user reaches the screen.
/// No loading overlay is shown; cached/arriving tiles render progressively.
class SampleDrivePreview extends StatefulWidget {
  final bool active;
  final bool motorbike;
  final bool showCaption;
  final double height;
  final TileProvider? tileProvider;
  final List<LatLng>? route;
  final String? countryCode;

  const SampleDrivePreview({
    super.key,
    this.active = true,
    this.motorbike = false,
    this.showCaption = true,
    this.height = 260,
    this.tileProvider,
    this.route,
    this.countryCode,
  });

  @override
  State<SampleDrivePreview> createState() => _SampleDrivePreviewState();
}

class _SampleDrivePreviewState extends State<SampleDrivePreview>
    with SingleTickerProviderStateMixin {
  final NetworkTileProvider _network = NetworkTileProvider(
    silenceExceptions: true,
  );
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  SampleDriveData get _data => sampleDriveForCountry(widget.countryCode);

  List<LatLng> get _route => widget.route != null && widget.route!.length >= 2
      ? widget.route!
      : _data.route;

  LatLngBounds get _cameraBounds {
    final bounds = LatLngBounds.fromPoints(_route);
    final latitudeMargin = (bounds.north - bounds.south) * 0.24;
    final longitudeMargin = (bounds.east - bounds.west) * 0.24;
    return LatLngBounds(
      LatLng(bounds.north + latitudeMargin, bounds.east + longitudeMargin),
      LatLng(bounds.south - latitudeMargin, bounds.west - longitudeMargin),
    );
  }

  late List<double> _lengths = _calculateLengths();

  List<double> _calculateLengths() => List.generate(
    _route.length - 1,
    (index) =>
        const Distance().as(LengthUnit.Meter, _route[index], _route[index + 1]),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startAnimation());
  }

  void _startAnimation() {
    if (!mounted || !widget.active) return;
    if (MediaQuery.of(context).disableAnimations) {
      _animation.value = 1;
    } else {
      _animation.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(SampleDrivePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.countryCode != widget.countryCode ||
        !listEquals(oldWidget.route, widget.route)) {
      _lengths = _calculateLengths();
      _animation.value = 0;
    }
    if (!oldWidget.active && widget.active) _startAnimation();
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  List<LatLng> _visibleRoute(double fraction) {
    var remaining =
        _lengths.fold<double>(0, (total, length) => total + length) * fraction;
    final points = <LatLng>[_route.first];
    for (var index = 0; index < _lengths.length; index++) {
      if (remaining >= _lengths[index]) {
        points.add(_route[index + 1]);
        remaining -= _lengths[index];
      } else {
        final amount = _lengths[index] == 0 ? 0.0 : remaining / _lengths[index];
        points.add(
          LatLng(
            _route[index].latitude +
                (_route[index + 1].latitude - _route[index].latitude) * amount,
            _route[index].longitude +
                (_route[index + 1].longitude - _route[index].longitude) *
                    amount,
          ),
        );
        break;
      }
    }
    return points;
  }

  Widget _marker({required bool filled}) => Container(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: filled ? Colors.white : const Color(0xFF17191B),
      border: Border.all(color: Colors.white, width: 1.5),
      boxShadow: filled
          ? const [BoxShadow(color: Color(0x99000000), blurRadius: 6)]
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final route = _route;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            FlutterMap(
              key: ValueKey('sample-map-${data.countryCode}'),
              options: MapOptions(
                backgroundColor: const Color(0xFF101214),
                initialCenter: route[route.length ~/ 2],
                initialZoom: 13,
                initialCameraFit: CameraFit.bounds(
                  bounds: _cameraBounds,
                  padding: const EdgeInsets.all(10),
                ),
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.none,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://basemaps.cartocdn.com/dark_nolabels/{z}/{x}/{y}@2x.png',
                  userAgentPackageName: 'com.trippulse.trip_pulse_ai',
                  tileProvider: widget.tileProvider ?? _network,
                  tileDisplay: const TileDisplay.instantaneous(),
                  errorTileCallback: (tile, error, stackTrace) {},
                ),
                AnimatedBuilder(
                  animation: _animation,
                  builder: (context, _) {
                    final visible = _visibleRoute(
                      Curves.easeInOutCubic.transform(_animation.value),
                    );
                    return Stack(
                      children: [
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: route,
                              strokeWidth: 4.5,
                              color: const Color(0xDD050607),
                            ),
                            Polyline(
                              points: route,
                              strokeWidth: 2,
                              color: const Color(0x66FFFFFF),
                            ),
                            Polyline(
                              points: visible,
                              strokeWidth: 2.25,
                              color: const Color(0xFFF5F5F5),
                            ),
                          ],
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: route.first,
                              width: 9,
                              height: 9,
                              child: _marker(filled: false),
                            ),
                            Marker(
                              point: visible.last,
                              width: 10,
                              height: 10,
                              child: _marker(filled: true),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
            const Positioned(
              right: 7,
              bottom: 5,
              child: Text(
                '© OpenStreetMap · © CARTO',
                style: TextStyle(
                  color: Color(0x668F9499),
                  fontSize: 7,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

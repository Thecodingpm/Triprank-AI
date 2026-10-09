import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// An illustrative, offline map rendered by the BSD-licensed flutter_map.
/// Coordinates are demo geometry, not a recorded journey or real street data.
class SampleDrivePreview extends StatefulWidget {
  final bool motorbike;
  const SampleDrivePreview({super.key, this.motorbike = false});
  @override
  State<SampleDrivePreview> createState() => _SampleDrivePreviewState();
}

class _SampleDrivePreviewState extends State<SampleDrivePreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation;
  static LatLng _point(double x, double y) =>
      LatLng(31.52 + y * .014, 74.35 + x * .018);
  late final List<LatLng> _route = [
    _point(-.8, -.65),
    _point(-.42, -.65),
    _point(-.37, -.61),
    _point(-.35, -.55),
    _point(-.35, .05),
    _point(-.3, .12),
    _point(-.23, .15),
    _point(.23, .15),
    _point(.3, .2),
    _point(.35, .28),
    _point(.35, .6),
    _point(.42, .66),
    _point(.8, .66),
  ];
  late final List<double> _lengths = List.generate(
    _route.length - 1,
    (i) => const Distance().as(LengthUnit.Meter, _route[i], _route[i + 1]),
  );

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _animation.value = 1;
    } else if (_animation.status == AnimationStatus.dismissed) {
      _animation.forward();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  Widget _label(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xE6111114),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Color(0xFFBEBEC5),
        fontSize: 9,
        letterSpacing: 1,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Illustrative sample drive on a street map, from start to finish',
    child: Container(
      height: 280,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF35353B)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: _animation,
            builder: (context, _) {
              var remaining =
                  _lengths.fold<double>(0, (a, b) => a + b) * _animation.value;
              var segment = 0;
              while (segment < _lengths.length - 1 &&
                  remaining > _lengths[segment]) {
                remaining -= _lengths[segment];
                segment++;
              }
              final fraction = (remaining / _lengths[segment]).clamp(0.0, 1.0);
              final from = _route[segment], to = _route[segment + 1];
              final position = LatLng(
                from.latitude + (to.latitude - from.latitude) * fraction,
                from.longitude + (to.longitude - from.longitude) * fraction,
              );
              final bearing = math.atan2(
                to.longitude - from.longitude,
                to.latitude - from.latitude,
              );
              final traveled = [..._route.take(segment + 1), position];
              final streets = <List<LatLng>>[
                for (final y in [-.9, -.65, -.15, .15, .66, .95])
                  [_point(-1.4, y), _point(1.4, y)],
                for (final x in [-1.05, -.7, -.35, 0.0, .35, .8, 1.15])
                  [_point(x, -1.3), _point(x, 1.3)],
                [
                  _point(-1.4, .85),
                  _point(-.65, .42),
                  _point(.12, -.18),
                  _point(1.4, -.85),
                ],
              ];
              return FlutterMap(
                options: MapOptions(
                  initialCenter: _point(0, 0),
                  initialZoom: 14.6,
                  initialCameraFit: CameraFit.bounds(
                    bounds: LatLngBounds.fromPoints([
                      _point(-1.15, -.9),
                      _point(1.15, .95),
                    ]),
                    padding: const EdgeInsets.fromLTRB(20, 46, 20, 32),
                  ),
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none,
                  ),
                  backgroundColor: const Color(0xFF101113),
                ),
                children: [
                  PolygonLayer(
                    polygons: [
                      for (final x in [-1.0, -.65, -.3, .05, .4, .85])
                        for (final y in [-.55, -.05, .26, .76])
                          Polygon(
                            points: [
                              _point(x, y),
                              _point(x + .23, y),
                              _point(x + .23, y + .22),
                              _point(x, y + .22),
                            ],
                            color: const Color(0xFF1C1D20),
                            borderColor: const Color(0xFF222326),
                            borderStrokeWidth: 1,
                          ),
                      Polygon(
                        points: [
                          _point(.42, -.55),
                          _point(.72, -.55),
                          _point(.72, -.25),
                          _point(.42, -.25),
                        ],
                        color: const Color(0xFF202C27),
                      ),
                    ],
                  ),
                  PolylineLayer(
                    polylines: [
                      for (final street in streets)
                        Polyline(
                          points: street,
                          color: const Color(0xFF323439),
                          strokeWidth: 6,
                        ),
                      Polyline(
                        points: _route,
                        color: const Color(0xFF5C5E65),
                        strokeWidth: 6,
                      ),
                      Polyline(
                        points: traveled,
                        color: Colors.white,
                        strokeWidth: 4,
                      ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _route.first,
                        width: 18,
                        height: 18,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF101113),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                        ),
                      ),
                      Marker(
                        point: _route.last,
                        width: 26,
                        height: 26,
                        child: const Icon(
                          Icons.flag_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      Marker(
                        point: position,
                        width: 44,
                        height: 44,
                        child: Transform.rotate(
                          angle: bearing,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.white.withValues(alpha: .2),
                                  blurRadius: 16,
                                  spreadRadius: 3,
                                ),
                              ],
                            ),
                            child: Icon(
                              widget.motorbike
                                  ? Icons.two_wheeler_rounded
                                  : Icons.navigation_rounded,
                              color: Colors.black,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          Positioned(left: 16, top: 16, child: _label('SAMPLE DRIVE')),
          Positioned(
            right: 16,
            bottom: 14,
            child: TextButton(
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xE6111114),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () {
                if (!MediaQuery.of(context).disableAnimations) {
                  _animation.forward(from: 0);
                }
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.replay_rounded, size: 14),
                  SizedBox(width: 6),
                  Text('Replay', style: TextStyle(fontSize: 11)),
                ],
              ),
            ),
          ),
          Positioned(left: 16, bottom: 20, child: _label('ILLUSTRATIVE MAP')),
        ],
      ),
    ),
  );
}

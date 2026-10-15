import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/presentation/mapbox_trip_map_view.dart';

MapCustomMarker marker(String id, double latitude, double longitude) {
  return MapCustomMarker(
    id: id,
    coordinate: MapCoordinate(latitude, longitude),
    child: const SizedBox(),
  );
}

void main() {
  test('coordinate changes require custom marker reprojection', () {
    final previous = [marker('friend', 31.5, 74.3)];
    final next = [marker('friend', 31.5005, 74.3005)];

    expect(customMarkerCoordinatesChanged(previous, next), isTrue);
  });

  test('unchanged coordinates avoid custom marker reprojection', () {
    final previous = [marker('friend', 31.5, 74.3)];
    final next = [marker('friend', 31.5, 74.3)];

    expect(customMarkerCoordinatesChanged(previous, next), isFalse);
  });

  test('adding or removing a marker requires reprojection', () {
    final one = [marker('friend-a', 31.5, 74.3)];
    final two = [
      marker('friend-a', 31.5, 74.3),
      marker('friend-b', 31.6, 74.4),
    ];

    expect(customMarkerCoordinatesChanged(one, two), isTrue);
    expect(customMarkerCoordinatesChanged(two, one), isTrue);
  });
}

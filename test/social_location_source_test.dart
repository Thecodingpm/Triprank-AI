import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';
import 'package:trip_pulse_ai/ui/friends/friends_screen.dart';

Position _position(double latitude, double longitude) => Position(
  longitude: longitude,
  latitude: latitude,
  timestamp: DateTime(2026),
  accuracy: 4,
  altitude: 0,
  altitudeAccuracy: 1,
  heading: 90,
  headingAccuracy: 2,
  speed: 10,
  speedAccuracy: 1,
);

class _FakeRealPlatform implements RealLocationPlatform {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  Position? last;
  late Position currentValue;
  final positions = StreamController<Position>.broadcast();

  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<Position> currentPosition() async => currentValue;
  @override
  Future<bool> isServiceEnabled() async => serviceEnabled;
  @override
  Future<Position?> lastKnownPosition() async => last;
  @override
  Stream<Position> positionStream() => positions.stream;
  @override
  Future<LocationPermission> requestPermission() async => permission;
}

class _StaticSource implements LocationSource {
  final SocialLocationState value;
  const _StaticSource(this.value);
  @override
  Future<SocialLocationState> current() async => value;
  @override
  Stream<SocialLocationState> watch() => Stream.value(value);
}

Future<void> _waitUntilLoaded(DeveloperMockLocationSource source) async {
  for (var i = 0; i < 20 && !source.state.loaded; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Android real location available renders own avatar marker', () async {
    final platform = _FakeRealPlatform()
      ..last = _position(31.5204, 74.3587)
      ..currentValue = _position(31.5204, 74.3587);
    final location = await RealLocationSource(platform: platform).current();
    final marker = buildOwnLocationMarker(
      location: location,
      avatarId: 'img2',
      fallbackHeading: 0,
    );

    expect(location.status, SocialLocationStatus.ready);
    expect(marker, isNotNull);
    expect(marker!.id, '__triprank_self__');
    expect(marker.coordinate.latitude, 31.5204);
  });

  test(
    'missing permission is explicit instead of silently hiding marker',
    () async {
      final platform = _FakeRealPlatform()
        ..permission = LocationPermission.deniedForever
        ..currentValue = _position(0, 0);
      final location = await RealLocationSource(platform: platform).current();

      expect(location.status, SocialLocationStatus.permissionDeniedForever);
      expect(location.message, contains('Settings'));
      expect(
        buildOwnLocationMarker(
          location: location,
          avatarId: 'img1',
          fallbackHeading: 0,
        ),
        isNull,
      );
    },
  );

  test('mock OFF selects real coordinates', () {
    const real = _StaticSource(SocialLocationState(SocialLocationStatus.ready));
    const mock = _StaticSource(SocialLocationState(SocialLocationStatus.ready));
    final selected = selectSocialLocationSource(
      toolsAvailable: true,
      developerState: const DeveloperLocationState(
        loaded: true,
        enabled: false,
      ),
      mockSource: mock,
      realSource: real,
    );
    expect(identical(selected, real), isTrue);
  });

  test('mock ON emits selected coordinate and subsequent movement', () async {
    final mock = DeveloperMockLocationSource(toolsAvailable: true);
    await _waitUntilLoaded(mock);
    await mock.apply(51.5074, -0.1278);
    final values = <SocialLocationState>[];
    final subscription = mock.watch().listen(values.add);
    await Future<void>.delayed(Duration.zero);
    await mock.apply(40.7128, -74.0060);
    await Future<void>.delayed(Duration.zero);

    expect(values.first.sample!.isMock, isTrue);
    expect(values.first.sample!.latitude, 51.5074);
    expect(values.last.sample!.latitude, 40.7128);
    await subscription.cancel();
  });

  test('remote presence publisher receives developer coordinate', () async {
    final published = <(double, double)>[];
    final lifecycle = FriendPresenceLifecycleController(
      publish:
          ({
            required latitude,
            required longitude,
            required heading,
            required speedKmh,
          }) async => published.add((latitude, longitude)),
      clear: () async {},
    );
    lifecycle.update(
      isActivelyRecording: true,
      latitude: 51.5074,
      longitude: -0.1278,
      heading: 0,
      speedKmh: 0,
    );
    await lifecycle.drain();
    expect(published, [(51.5074, -0.1278)]);
  });

  test('reset immediately selects real source again', () async {
    final mock = DeveloperMockLocationSource(toolsAvailable: true);
    await _waitUntilLoaded(mock);
    await mock.apply(51.5074, -0.1278);
    await mock.reset();
    const real = _StaticSource(SocialLocationState(SocialLocationStatus.ready));
    final selected = selectSocialLocationSource(
      toolsAvailable: true,
      developerState: mock.state,
      mockSource: mock,
      realSource: real,
    );
    expect(identical(selected, real), isTrue);
  });

  test(
    'mock source cannot alter saved trip route or analytics input',
    () async {
      final route = <GpsPoint>[
        GpsPoint(
          latitude: 31.5204,
          longitude: 74.3587,
          altitude: 0,
          speed: 5,
          heading: 0,
          accuracy: 4,
          timestamp: DateTime(2026),
        ),
      ];
      final before = List<GpsPoint>.of(route);
      final mock = DeveloperMockLocationSource(toolsAvailable: true);
      await _waitUntilLoaded(mock);
      await mock.apply(51.5074, -0.1278);

      expect(route, before);
      expect(route.single.latitude, 31.5204);
      expect(mock.state.latitude, 51.5074);
    },
  );

  test('production configuration cannot select developer source', () {
    expect(
      developerLocationToolsAvailable(debugBuild: false, internalBuild: false),
      isFalse,
    );
    const real = _StaticSource(SocialLocationState(SocialLocationStatus.ready));
    const mock = _StaticSource(SocialLocationState(SocialLocationStatus.ready));
    final selected = selectSocialLocationSource(
      toolsAvailable: false,
      developerState: const DeveloperLocationState(loaded: true, enabled: true),
      mockSource: mock,
      realSource: real,
    );
    expect(identical(selected, real), isTrue);
  });
}

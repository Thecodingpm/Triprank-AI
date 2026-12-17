import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

const bool _internalLocationTools = bool.fromEnvironment(
  'TRIPRANK_INTERNAL_TOOLS',
  defaultValue: false,
);

/// Runtime-only unlock for developer tools (mock location, simulated drive)
/// in a standard release build. Toggled by the hidden version-tap gesture in
/// Profile → About, so App Store reviewers can reach these tools without a
/// special build. Not persisted — resets on app restart.
bool reviewerToolsUnlocked = false;

bool developerLocationToolsAvailable({
  bool debugBuild = kDebugMode,
  bool internalBuild = _internalLocationTools,
}) => debugBuild || internalBuild || reviewerToolsUnlocked;

enum SocialLocationStatus {
  locating,
  ready,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  unavailable,
}

class SocialLocationSample {
  final double latitude;
  final double longitude;
  final double heading;
  final double speedKmh;
  final double accuracyMeters;
  final DateTime timestamp;
  final bool isMock;

  const SocialLocationSample({
    required this.latitude,
    required this.longitude,
    required this.heading,
    required this.speedKmh,
    required this.accuracyMeters,
    required this.timestamp,
    this.isMock = false,
  });

  factory SocialLocationSample.fromPosition(Position position) =>
      SocialLocationSample(
        latitude: position.latitude,
        longitude: position.longitude,
        heading: position.heading.isFinite && position.heading >= 0
            ? position.heading
            : 0,
        speedKmh: position.speed.isFinite && position.speed > 0
            ? position.speed * 3.6
            : 0,
        accuracyMeters: position.accuracy,
        timestamp: position.timestamp,
      );
}

class SocialLocationState {
  final SocialLocationStatus status;
  final SocialLocationSample? sample;
  final String? message;

  const SocialLocationState(this.status, {this.sample, this.message});

  bool get hasLocation =>
      status == SocialLocationStatus.ready && sample != null;
}

abstract class LocationSource {
  Stream<SocialLocationState> watch();
  Future<SocialLocationState> current();
}

abstract class RealLocationPlatform {
  Future<bool> isServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<Position?> lastKnownPosition();
  Future<Position> currentPosition();
  Stream<Position> positionStream();
}

class GeolocatorLocationPlatform implements RealLocationPlatform {
  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  @override
  Future<Position> currentPosition() => Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 8),
    ),
  );

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<Position?> lastKnownPosition() => Geolocator.getLastKnownPosition();

  @override
  Stream<Position> positionStream() => Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 2,
    ),
  );

  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();
}

class RealLocationSource implements LocationSource {
  final RealLocationPlatform platform;

  RealLocationSource({RealLocationPlatform? platform})
    : platform = platform ?? GeolocatorLocationPlatform();

  Future<SocialLocationState?> _permissionFailure() async {
    if (!await platform.isServiceEnabled()) {
      return const SocialLocationState(
        SocialLocationStatus.serviceDisabled,
        message: 'Turn on Location Services to show your position.',
      );
    }
    var permission = await platform.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await platform.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return const SocialLocationState(
        SocialLocationStatus.permissionDeniedForever,
        message: 'Allow location in Settings to show your position.',
      );
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      return const SocialLocationState(
        SocialLocationStatus.permissionDenied,
        message: 'Location permission is needed to show your position.',
      );
    }
    return null;
  }

  @override
  Future<SocialLocationState> current() async {
    try {
      final failure = await _permissionFailure();
      if (failure != null) return failure;
      final last = await platform.lastKnownPosition();
      if (last != null) {
        return SocialLocationState(
          SocialLocationStatus.ready,
          sample: SocialLocationSample.fromPosition(last),
        );
      }
      final position = await platform.currentPosition();
      return SocialLocationState(
        SocialLocationStatus.ready,
        sample: SocialLocationSample.fromPosition(position),
      );
    } catch (_) {
      return const SocialLocationState(
        SocialLocationStatus.unavailable,
        message: 'Current location is temporarily unavailable.',
      );
    }
  }

  @override
  Stream<SocialLocationState> watch() async* {
    // Self-healing: a failure here (cold GPS fix, permission granted a
    // moment after launch, a dropped position stream, etc.) used to close
    // this stream for good, leaving the UI stuck on "temporarily
    // unavailable" until the app was force-restarted. Instead, keep
    // retrying in the background so it recovers on its own once the
    // transient condition clears.
    while (true) {
      yield const SocialLocationState(SocialLocationStatus.locating);
      final initial = await current();
      yield initial;
      if (initial.hasLocation) {
        try {
          await for (final position in platform.positionStream()) {
            if (!position.latitude.isFinite || !position.longitude.isFinite) {
              continue;
            }
            yield SocialLocationState(
              SocialLocationStatus.ready,
              sample: SocialLocationSample.fromPosition(position),
            );
          }
        } catch (_) {
          yield const SocialLocationState(
            SocialLocationStatus.unavailable,
            message: 'Live location updates stopped. Tap to retry.',
          );
        }
      }
      await Future.delayed(const Duration(seconds: 4));
    }
  }
}

class DeveloperLocationState {
  final bool loaded;
  final bool enabled;
  final double latitude;
  final double longitude;

  const DeveloperLocationState({
    this.loaded = false,
    this.enabled = false,
    this.latitude = 51.5074,
    this.longitude = -0.1278,
  });

  DeveloperLocationState copyWith({
    bool? loaded,
    bool? enabled,
    double? latitude,
    double? longitude,
  }) => DeveloperLocationState(
    loaded: loaded ?? this.loaded,
    enabled: enabled ?? this.enabled,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
  );
}

class DeveloperMockLocationSource extends StateNotifier<DeveloperLocationState>
    implements LocationSource {
  static const _enabledKey = 'developer_mock_location_enabled';
  static const _latitudeKey = 'developer_mock_location_latitude';
  static const _longitudeKey = 'developer_mock_location_longitude';

  final bool toolsAvailable;

  DeveloperMockLocationSource({bool? toolsAvailable})
    : toolsAvailable = toolsAvailable ?? developerLocationToolsAvailable(),
      super(const DeveloperLocationState()) {
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!toolsAvailable) {
      state = const DeveloperLocationState(loaded: true);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    state = DeveloperLocationState(
      loaded: true,
      enabled: prefs.getBool(_enabledKey) ?? false,
      latitude: prefs.getDouble(_latitudeKey) ?? 51.5074,
      longitude: prefs.getDouble(_longitudeKey) ?? -0.1278,
    );
  }

  Future<void> setEnabled(bool enabled) async {
    if (!toolsAvailable) return;
    state = state.copyWith(loaded: true, enabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, enabled);
  }

  Future<void> apply(double latitude, double longitude) async {
    if (!toolsAvailable ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw ArgumentError('Enter valid latitude and longitude values.');
    }
    state = state.copyWith(
      loaded: true,
      enabled: true,
      latitude: latitude,
      longitude: longitude,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, true);
    await prefs.setDouble(_latitudeKey, latitude);
    await prefs.setDouble(_longitudeKey, longitude);
  }

  Future<void> reset() => setEnabled(false);

  Future<void> nudge({required double latitude, required double longitude}) =>
      apply(state.latitude + latitude, state.longitude + longitude);

  SocialLocationState get _locationState => SocialLocationState(
    SocialLocationStatus.ready,
    sample: SocialLocationSample(
      latitude: state.latitude,
      longitude: state.longitude,
      heading: 0,
      speedKmh: 0,
      accuracyMeters: 1,
      timestamp: DateTime.now(),
      isMock: true,
    ),
  );

  @override
  Future<SocialLocationState> current() async => _locationState;

  @override
  Stream<SocialLocationState> watch() async* {
    yield _locationState;
    yield* stream.where((next) => next.enabled).map((_) => _locationState);
  }
}

final realLocationSourceProvider = Provider<LocationSource>(
  (_) => RealLocationSource(),
);

final developerMockLocationProvider =
    StateNotifierProvider<DeveloperMockLocationSource, DeveloperLocationState>(
      (_) => DeveloperMockLocationSource(),
    );

LocationSource selectSocialLocationSource({
  required bool toolsAvailable,
  required DeveloperLocationState developerState,
  required LocationSource mockSource,
  required LocationSource realSource,
}) {
  if (toolsAvailable && developerState.enabled) return mockSource;
  return realSource;
}

final selectedSocialLocationSourceProvider = Provider<LocationSource>((ref) {
  final developerState = ref.watch(developerMockLocationProvider);
  final developerSource = ref.read(developerMockLocationProvider.notifier);
  return selectSocialLocationSource(
    toolsAvailable: developerSource.toolsAvailable,
    developerState: developerState,
    mockSource: developerSource,
    realSource: ref.watch(realLocationSourceProvider),
  );
});

final socialLocationProvider = StreamProvider<SocialLocationState>((ref) {
  return ref.watch(selectedSocialLocationSourceProvider).watch();
});

const developerLocationPresets = <String, (double, double)>{
  'London': (51.5074, -0.1278),
  'New York': (40.7128, -74.0060),
  'Los Angeles': (34.0522, -118.2437),
  'Dubai': (25.2048, 55.2708),
  'Lahore': (31.5204, 74.3587),
};

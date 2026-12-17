import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Isolated Flutter <-> WidgetKit App Group bridge for the iOS home-screen widget.
class HomeWidgetSyncService {
  HomeWidgetSyncService._()
    : _channel = const MethodChannel('triprank/home_widget');

  @visibleForTesting
  HomeWidgetSyncService.withChannel(this._channel, {bool? forceIosPlatform})
    : _forceIosPlatform = forceIosPlatform;

  static final HomeWidgetSyncService instance = HomeWidgetSyncService._();

  static const double _kmToMiles = 0.621371;

  final MethodChannel _channel;
  bool? _forceIosPlatform;

  bool get _isSupportedPlatform {
    if (_forceIosPlatform != null) return _forceIosPlatform!;
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.iOS;
  }

  /// Writes streak/score/latest-trip stats into shared App Group defaults and
  /// tells WidgetKit to reload timelines.
  Future<void> syncStats({
    required int streakDays,
    required int totalTrips,
    required double overallScore,
    required double lastTripDistanceKm,
    required double lastTripScore,
    required String lastTripAddress,
    bool isImperial = false,
  }) async {
    if (!_isSupportedPlatform) return;
    final displayDistance = isImperial
        ? lastTripDistanceKm * _kmToMiles
        : lastTripDistanceKm;
    try {
      await _channel.invokeMethod<bool>('updateWidgetData', <String, dynamic>{
        'streakDays': streakDays < 0 ? 0 : streakDays,
        'totalTrips': totalTrips < 0 ? 0 : totalTrips,
        'overallScore': overallScore.isFinite ? overallScore : 0.0,
        'lastTripDistance': displayDistance.isFinite ? displayDistance : 0.0,
        'distanceUnit': isImperial ? 'mi' : 'km',
        'lastTripScore': lastTripScore.isFinite ? lastTripScore : 0.0,
        'lastTripAddress': lastTripAddress.trim().isNotEmpty
            ? lastTripAddress.trim()
            : 'No recent trip',
      });
    } on MissingPluginException {
      // Ignore in widget tests / non-iOS runners.
    } on PlatformException {
      // Ignore shared App Group failures gracefully.
    } catch (_) {}
  }
}

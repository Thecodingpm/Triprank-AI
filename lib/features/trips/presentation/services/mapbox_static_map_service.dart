import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';

/// Mercator camera framing shared identically by Mapbox Static Images requests
/// and the Story card route overlay painter so roads and tracks align to the pixel.
class StaticMapCamera {
  final double centerLat;
  final double centerLng;
  final double zoom;

  const StaticMapCamera({
    required this.centerLat,
    required this.centerLng,
    required this.zoom,
  });

  static double mercatorX(double lngDeg) => (lngDeg + 180.0) / 360.0;

  static double mercatorY(double latDeg) {
    final clamped = latDeg.clamp(-85.05112878, 85.05112878);
    final latRad = clamped * math.pi / 180.0;
    return 0.5 -
        math.log(math.tan(math.pi / 4.0 + latRad / 2.0)) / (2.0 * math.pi);
  }

  static double inverseMercatorLng(double x) => x * 360.0 - 180.0;

  static double inverseMercatorLat(double y) {
    final n = math.pi - 2.0 * math.pi * y;
    return 180.0 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
  }

  /// Projects [lat]/[lng] into pixel coordinates on a surface of [viewportWidth]
  /// by [viewportHeight] rendered at `worldScale` = `baseTileSize * 2^zoom`.
  ///
  /// For Mapbox Static Images (512px reference tile size), pass [baseTileSize]
  /// equal to `512.0 * (viewportWidth / apiLogicalWidth)`.
  OffsetPoint project(
    double lat,
    double lng, {
    required double viewportWidth,
    required double viewportHeight,
    double baseTileSize = 512.0,
  }) {
    final worldSize = baseTileSize * math.pow(2.0, zoom);
    final px =
        viewportWidth * 0.5 +
        (mercatorX(lng) - mercatorX(centerLng)) * worldSize;
    final py =
        viewportHeight * 0.5 +
        (mercatorY(lat) - mercatorY(centerLat)) * worldSize;
    return OffsetPoint(px, py);
  }

  /// Computes a camera whose route fits comfortably inside the unobstructed
  /// region above the Story summary card.
  static StaticMapCamera fitRoute({
    required List<GpsPoint> route,
    double apiWidth = 540,
    double apiHeight = 960,
    double leftPad = 56,
    double rightPad = 56,
    double topPad = 115,
    double bottomPad = 455,
  }) {
    if (route.isEmpty) {
      return const StaticMapCamera(centerLat: 0, centerLng: 0, zoom: 12);
    }

    var minX = mercatorX(route.first.longitude);
    var maxX = minX;
    var minY = mercatorY(route.first.latitude);
    var maxY = minY;

    for (final p in route.skip(1)) {
      final x = mercatorX(p.longitude);
      final y = mercatorY(p.latitude);
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }

    final spanX = math.max(maxX - minX, 1e-6);
    final spanY = math.max(maxY - minY, 1e-6);
    final availW = math.max(apiWidth - leftPad - rightPad, 60.0);
    final availH = math.max(apiHeight - topPad - bottomPad, 60.0);

    final zoomX = math.log(availW / (512.0 * spanX)) / math.ln2;
    final zoomY = math.log(availH / (512.0 * spanY)) / math.ln2;
    final zoom = math.min(zoomX, zoomY).clamp(2.0, 15.6);

    final worldSize = 512.0 * math.pow(2.0, zoom);
    final routeMidX = (minX + maxX) * 0.5;
    final routeMidY = (minY + maxY) * 0.5;

    // Shift camera center so the route's vertical midpoint lands in the center
    // of the visible window [topPad .. apiHeight - bottomPad].
    final targetCenterPxY = topPad + availH * 0.5;
    final offsetFromViewportCenterY = targetCenterPxY - apiHeight * 0.5;
    final centerMercY = routeMidY - offsetFromViewportCenterY / worldSize;

    final targetCenterPxX = leftPad + availW * 0.5;
    final offsetFromViewportCenterX = targetCenterPxX - apiWidth * 0.5;
    final centerMercX = routeMidX - offsetFromViewportCenterX / worldSize;

    return StaticMapCamera(
      centerLat: inverseMercatorLat(centerMercY.clamp(0.05, 0.95)),
      centerLng: inverseMercatorLng(centerMercX),
      zoom: zoom,
    );
  }
}

class OffsetPoint {
  final double dx;
  final double dy;
  const OffsetPoint(this.dx, this.dy);
}

/// Fetches and caches dark Mapbox Static Images for shareable Story cards.
class MapboxStaticMapService {
  MapboxStaticMapService._();

  static final Map<String, Uint8List> _cache = <String, Uint8List>{};
  static const int _maxCacheEntries = 12;

  static Uri? buildStaticDarkMapUri({
    required StaticMapCamera camera,
    String accessToken = MapConfig.defaultMapboxToken,
    int width = 540,
    int height = 960,
  }) {
    final token = accessToken.trim();
    if (token.isEmpty) return null;
    final lng = camera.centerLng.toStringAsFixed(6);
    final lat = camera.centerLat.toStringAsFixed(6);
    final zoom = camera.zoom.toStringAsFixed(2);
    return Uri.parse(
      'https://api.mapbox.com/styles/v1/mapbox/dark-v11/static/'
      '$lng,$lat,$zoom,0/${width}x$height@2x'
      '?attribution=false&logo=false&access_token=$token',
    );
  }

  static Future<Uint8List?> fetchDarkMapSnapshot({
    required List<GpsPoint> route,
    String? accessToken,
    http.Client? client,
  }) async {
    if (route.length < 2) return null;

    final resolvedToken = (accessToken != null && accessToken.trim().isNotEmpty)
        ? accessToken.trim()
        : MapConfig.defaults.mapboxAccessToken.trim();
    if (resolvedToken.isEmpty) return null;

    final camera = StaticMapCamera.fitRoute(route: route);
    final cacheKey =
        '${camera.centerLat.toStringAsFixed(5)}_'
        '${camera.centerLng.toStringAsFixed(5)}_'
        '${camera.zoom.toStringAsFixed(2)}';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final uri = buildStaticDarkMapUri(
      camera: camera,
      accessToken: resolvedToken,
    );
    if (uri == null) return null;

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final response = await httpClient
          .get(uri)
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        if (_cache.length >= _maxCacheEntries) {
          _cache.remove(_cache.keys.first);
        }
        _cache[cacheKey] = response.bodyBytes;
        return response.bodyBytes;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) httpClient.close();
    }
  }
}

import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import '../domain/map_config.dart';
import '../domain/map_models.dart';

/// Post-trip road-snapping service backed by the Mapbox Map Matching API.
///
/// Snaps recorded GPS coordinates to the nearest drivable road network so
/// completed trip routes follow actual streets and curves rather than cutting
/// through buildings due to urban multipath or GPS drift.
///
/// Safe by design:
/// - Never blocks trip saving or UI rendering.
/// - Caches snapped routes in memory by [tripId] so repeated views are instant.
/// - Falls back immediately to the original [rawRoute] if offline, unconfigured,
///   or if Mapbox returns no confident matching.
class RouteMapMatchingService {
  RouteMapMatchingService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 6),
            ),
          );

  static final RouteMapMatchingService instance = RouteMapMatchingService();

  /// Mapbox Map Matching v5 accepts up to 100 coordinates per request.
  static const int maxPointsPerRequest = 95;

  final Dio _dio;
  final Map<String, List<MapCoordinate>> _cache = {};

  /// Returns a cached road-snapped route for [tripId] if available.
  List<MapCoordinate>? getCached(String tripId) => _cache[tripId];

  /// Snaps [rawRoute] to the road network using Mapbox Map Matching v5.
  ///
  /// Returns [rawRoute] unchanged if [rawRoute] has fewer than 2 points,
  /// [accessToken] is empty, or the API call fails.
  Future<List<MapCoordinate>> snapToRoad({
    required String tripId,
    required List<MapCoordinate> rawRoute,
    String? accessToken,
  }) async {
    if (rawRoute.length < 2) return rawRoute;

    final cached = _cache[tripId];
    if (cached != null) return cached;

    final token = (accessToken != null && accessToken.isNotEmpty)
        ? accessToken
        : MapConfig.defaults.mapboxAccessToken;
    if (token.isEmpty) return rawRoute;

    try {
      final sampled = downsampleForMatching(rawRoute, maxPoints: 300);
      final chunks = _chunkWithOverlap(sampled, maxPointsPerRequest);
      final snapped = <MapCoordinate>[];

      for (final chunk in chunks) {
        final matchedChunk = await _matchChunk(chunk, token);
        if (matchedChunk == null || matchedChunk.length < 2) {
          // If any chunk fails to match, fall back to the original chunk
          // rather than dropping geometry.
          _appendDeduplicated(snapped, chunk);
        } else {
          _appendDeduplicated(snapped, matchedChunk);
        }
      }

      if (snapped.length < 2) return rawRoute;
      _cache[tripId] = List.unmodifiable(snapped);
      return _cache[tripId]!;
    } catch (e) {
      debugPrint('[MapMatching] Fallback to raw route: $e');
      return rawRoute;
    }
  }

  Future<List<MapCoordinate>?> _matchChunk(
    List<MapCoordinate> chunk,
    String token,
  ) async {
    final coordsParam = chunk
        .map(
          (c) =>
              '${c.longitude.toStringAsFixed(6)},${c.latitude.toStringAsFixed(6)}',
        )
        .join(';');
    final radiuses = List.filled(chunk.length, '25').join(';');

    final url =
        'https://api.mapbox.com/matching/v5/mapbox/driving/$coordsParam';

    final response = await _dio.get<Map<String, dynamic>>(
      url,
      queryParameters: {
        'access_token': token,
        'geometries': 'geojson',
        'overview': 'full',
        'steps': 'false',
        'tidy': 'true',
        'radiuses': radiuses,
      },
    );

    final data = response.data;
    if (data == null || data['code'] != 'Ok') return null;

    final matchings = data['matchings'];
    if (matchings is! List || matchings.isEmpty) return null;

    final first = matchings.first;
    if (first is! Map) return null;

    final geometry = first['geometry'];
    if (geometry is! Map) return null;

    final coords = geometry['coordinates'];
    if (coords is! List) return null;

    final result = <MapCoordinate>[];
    for (final item in coords) {
      if (item is List && item.length >= 2) {
        final lng = (item[0] as num).toDouble();
        final lat = (item[1] as num).toDouble();
        result.add(MapCoordinate(lat, lng));
      }
    }
    return result.length >= 2 ? result : null;
  }

  /// Downsamples [route] uniformly while preserving start and end points.
  static List<MapCoordinate> downsampleForMatching(
    List<MapCoordinate> route, {
    int maxPoints = 300,
  }) {
    if (route.length <= maxPoints || maxPoints < 2) return route;
    final out = <MapCoordinate>[route.first];
    final step = (route.length - 1) / (maxPoints - 1);
    for (int i = 1; i < maxPoints - 1; i++) {
      final idx = (i * step).round().clamp(1, route.length - 2);
      out.add(route[idx]);
    }
    out.add(route.last);
    return out;
  }

  static List<List<MapCoordinate>> _chunkWithOverlap(
    List<MapCoordinate> points,
    int chunkSize,
  ) {
    if (points.length <= chunkSize) return [points];
    final chunks = <List<MapCoordinate>>[];
    int start = 0;
    while (start < points.length) {
      final end = math.min(start + chunkSize, points.length);
      chunks.add(points.sublist(start, end));
      if (end == points.length) break;
      start = end - 1; // 1-point overlap for seamless stitching
    }
    return chunks;
  }

  static void _appendDeduplicated(
    List<MapCoordinate> target,
    List<MapCoordinate> addition,
  ) {
    for (final pt in addition) {
      if (target.isEmpty ||
          target.last.latitude != pt.latitude ||
          target.last.longitude != pt.longitude) {
        target.add(pt);
      }
    }
  }

  /// Maps per-point colors from [rawRoute] onto [snappedRoute] by index ratio
  /// so speed-gradient coloring still works after road snapping changes the
  /// vertex count.
  static List<Color>? mapColorsToSnappedRoute({
    required List<Color>? rawColors,
    required int snappedLength,
  }) {
    if (rawColors == null || rawColors.isEmpty || snappedLength <= 0) {
      return null;
    }
    if (rawColors.length == snappedLength) return rawColors;
    if (snappedLength == 1) return [rawColors.first];

    return List<Color>.generate(snappedLength, (i) {
      final t = i / (snappedLength - 1);
      final rawIdx = (t * (rawColors.length - 1)).round().clamp(
        0,
        rawColors.length - 1,
      );
      return rawColors[rawIdx];
    });
  }
}

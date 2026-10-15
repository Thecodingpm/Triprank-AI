import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';

/// Clean, compact destination search and selection sheet for Drive Together.
///
/// Supports place search via Mapbox Geocoding or native platform geocoding fallback,
/// plus explicit "Just Drive" selection without a destination.
class DestinationSearchSheet extends StatefulWidget {
  final DriveTogetherDestination? currentDestination;

  const DestinationSearchSheet({super.key, this.currentDestination});

  static Future<DriveTogetherDestination?> show(
    BuildContext context, {
    DriveTogetherDestination? currentDestination,
  }) {
    return showModalBottomSheet<DriveTogetherDestination?>(
      context: context,
      backgroundColor: const Color(0xFF111318),
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => DestinationSearchSheet(
        currentDestination: currentDestination,
      ),
    );
  }

  @override
  State<DestinationSearchSheet> createState() => _DestinationSearchSheetState();
}

class _DestinationSearchSheetState extends State<DestinationSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  final Dio _dio = Dio(
    BaseOptions(connectTimeout: const Duration(seconds: 5), receiveTimeout: const Duration(seconds: 5)),
  );
  Timer? _debounce;
  bool _searching = false;
  List<DriveTogetherDestination> _results = const [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.currentDestination != null) {
      _controller.text = widget.currentDestination!.name;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _dio.close();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      setState(() {
        _results = const [];
        _searching = false;
        _errorMessage = null;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), () => _searchPlaces(trimmed));
  }

  Future<void> _searchPlaces(String query) async {
    setState(() {
      _searching = true;
      _errorMessage = null;
    });

    try {
      final token = MapConfig.defaultMapboxToken;
      if (token.isNotEmpty) {
        final url =
            'https://api.mapbox.com/geocoding/v5/mapbox.places/${Uri.encodeComponent(query)}.json';
        final response = await _dio.get<Map<String, dynamic>>(
          url,
          queryParameters: {
            'access_token': token,
            'autocomplete': 'true',
            'limit': '5',
          },
        );

        final features = response.data?['features'] as List? ?? const [];
        final parsed = <DriveTogetherDestination>[];
        for (final item in features) {
          if (item is! Map) continue;
          final placeName = item['place_name'] as String? ?? item['text'] as String? ?? '';
          final center = item['center'] as List?;
          final id = item['id'] as String?;
          if (center != null && center.length >= 2) {
            final lon = (center[0] as num).toDouble();
            final lat = (center[1] as num).toDouble();
            if (DriveTogetherDestination.isValidCoordinate(lat, lon) && placeName.isNotEmpty) {
              parsed.add(
                DriveTogetherDestination(
                  name: placeName,
                  latitude: lat,
                  longitude: lon,
                  placeId: id,
                ),
              );
            }
          }
        }

        if (parsed.isNotEmpty) {
          if (mounted) {
            setState(() {
              _results = parsed;
              _searching = false;
            });
          }
          return;
        }
      }

      // Native platform geocoding fallback
      final locations = await geocoding.locationFromAddress(query);
      final fallbackResults = <DriveTogetherDestination>[];
      for (final loc in locations.take(5)) {
        if (DriveTogetherDestination.isValidCoordinate(loc.latitude, loc.longitude)) {
          fallbackResults.add(
            DriveTogetherDestination(
              name: query,
              latitude: loc.latitude,
              longitude: loc.longitude,
            ),
          );
        }
      }

      if (mounted) {
        setState(() {
          _results = fallbackResults;
          _searching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _searching = false;
          _errorMessage = 'No results found. Try another place.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Where are you going?',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, null),
                child: const Text(
                  'Just Drive',
                  style: TextStyle(
                    color: Color(0xFF4DB8FF),
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Search input field
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF181B22),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.search_rounded,
                  color: Colors.white54,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    autofocus: widget.currentDestination == null,
                    onChanged: _onQueryChanged,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: const InputDecoration(
                      hintText: 'Search place or address...',
                      hintStyle: TextStyle(color: Colors.white38, fontSize: 13),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                if (_searching)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white70,
                    ),
                  )
                else if (_controller.text.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _controller.clear();
                      _onQueryChanged('');
                    },
                    child: const Icon(
                      Icons.close_rounded,
                      color: Colors.white54,
                      size: 18,
                    ),
                  ),
              ],
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorMessage!,
              style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 12),
            ),
          ],
          const SizedBox(height: 14),
          // Results list or current destination pill
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: _results.isNotEmpty
                ? ListView.separated(
                    shrinkWrap: true,
                    itemCount: _results.length,
                    separatorBuilder: (_, _) => Divider(
                      color: Colors.white.withValues(alpha: 0.06),
                      height: 1,
                    ),
                    itemBuilder: (context, index) {
                      final item = _results[index];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.location_on_rounded,
                          color: Color(0xFF4DB8FF),
                          size: 20,
                        ),
                        title: Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => Navigator.pop(context, item),
                      );
                    },
                  )
                : widget.currentDestination != null
                    ? Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF14171E),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF4DB8FF).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              color: Color(0xFF4DB8FF),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Current: ${widget.currentDestination!.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => Navigator.pop(context, null),
                              child: const Text(
                                'Clear',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: Text(
                            'Type a destination above or tap "Just Drive"',
                            style: TextStyle(color: Colors.white38, fontSize: 12),
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

class HeatmapPoint {
  final double latitude;
  final double longitude;
  final double weight; // intensity 0-1
  final DrivingEventType? eventType;

  const HeatmapPoint({
    required this.latitude,
    required this.longitude,
    required this.weight,
    this.eventType,
  });
}

class HeatmapCluster {
  final double centerLat;
  final double centerLng;
  final int eventCount;
  final double avgIntensity;
  final Map<DrivingEventType, int> eventBreakdown;

  const HeatmapCluster({
    required this.centerLat,
    required this.centerLng,
    required this.eventCount,
    required this.avgIntensity,
    required this.eventBreakdown,
  });
}

class HeatmapData {
  final List<HeatmapPoint> points;
  final List<HeatmapCluster> clusters;
  final int totalEvents;
  final double centerLat;
  final double centerLng;
  final Map<DrivingEventType, int> eventTypeCounts;
  final List<String> insights;

  const HeatmapData({
    required this.points,
    required this.clusters,
    required this.totalEvents,
    required this.centerLat,
    required this.centerLng,
    required this.eventTypeCounts,
    required this.insights,
  });
}

class HeatmapEngine {
  static const _clusterRadiusDeg = 0.005; // ~500 meters

  HeatmapData generateHeatmap(
    List<Trip> trips, {
    DrivingEventType? filterType,
  }) {
    final allEvents = <DrivingEvent>[];
    for (final trip in trips) {
      if (trip.status == TripStatus.completed) {
        for (final event in trip.events) {
          if (event.isNegative) {
            if (filterType == null || event.type == filterType) {
              allEvents.add(event);
            }
          }
        }
      }
    }

    if (allEvents.isEmpty) {
      return const HeatmapData(
        points: [],
        clusters: [],
        totalEvents: 0,
        centerLat: 0,
        centerLng: 0,
        eventTypeCounts: {},
        insights: [
          'No driving events recorded yet. Start driving to build your heatmap!',
        ],
      );
    }

    // Generate heatmap points
    final points = allEvents
        .map(
          (e) => HeatmapPoint(
            latitude: e.latitude,
            longitude: e.longitude,
            weight: e.intensity,
            eventType: e.type,
          ),
        )
        .toList();

    // Calculate center
    final avgLat =
        allEvents.map((e) => e.latitude).reduce((a, b) => a + b) /
        allEvents.length;
    final avgLng =
        allEvents.map((e) => e.longitude).reduce((a, b) => a + b) /
        allEvents.length;

    // Cluster nearby events
    final clusters = _clusterEvents(allEvents);

    // Event type breakdown
    final typeCounts = <DrivingEventType, int>{};
    for (final event in allEvents) {
      typeCounts[event.type] = (typeCounts[event.type] ?? 0) + 1;
    }

    // Insights
    final insights = <String>[];
    if (clusters.isNotEmpty) {
      final hotspot = clusters.first;
      insights.add(
        'Your hotspot area has ${hotspot.eventCount} events. Consider alternative routes.',
      );
    }

    final sortedTypes = typeCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (sortedTypes.isNotEmpty) {
      insights.add(
        'Most common event: ${_eventTypeName(sortedTypes.first.key)} (${sortedTypes.first.value} occurrences).',
      );
    }

    if (clusters.length > 3) {
      insights.add(
        '${clusters.length} problem zones identified. Review each cluster for patterns.',
      );
    }

    return HeatmapData(
      points: points,
      clusters: clusters,
      totalEvents: allEvents.length,
      centerLat: avgLat,
      centerLng: avgLng,
      eventTypeCounts: typeCounts,
      insights: insights,
    );
  }

  List<HeatmapCluster> _clusterEvents(List<DrivingEvent> events) {
    final clusters = <HeatmapCluster>[];
    final assigned = List<bool>.filled(events.length, false);

    for (int i = 0; i < events.length; i++) {
      if (assigned[i]) continue;

      final clusterEvents = <DrivingEvent>[events[i]];
      assigned[i] = true;

      for (int j = i + 1; j < events.length; j++) {
        if (assigned[j]) continue;
        final dLat = (events[i].latitude - events[j].latitude).abs();
        final dLng = (events[i].longitude - events[j].longitude).abs();
        if (dLat < _clusterRadiusDeg && dLng < _clusterRadiusDeg) {
          clusterEvents.add(events[j]);
          assigned[j] = true;
        }
      }

      if (clusterEvents.length >= 2) {
        final cLat =
            clusterEvents.map((e) => e.latitude).reduce((a, b) => a + b) /
            clusterEvents.length;
        final cLng =
            clusterEvents.map((e) => e.longitude).reduce((a, b) => a + b) /
            clusterEvents.length;
        final avgIntensity =
            clusterEvents.map((e) => e.intensity).reduce((a, b) => a + b) /
            clusterEvents.length;

        final breakdown = <DrivingEventType, int>{};
        for (final e in clusterEvents) {
          breakdown[e.type] = (breakdown[e.type] ?? 0) + 1;
        }

        clusters.add(
          HeatmapCluster(
            centerLat: cLat,
            centerLng: cLng,
            eventCount: clusterEvents.length,
            avgIntensity: avgIntensity,
            eventBreakdown: breakdown,
          ),
        );
      }
    }

    clusters.sort((a, b) => b.eventCount.compareTo(a.eventCount));
    return clusters;
  }

  String _eventTypeName(DrivingEventType type) {
    switch (type) {
      case DrivingEventType.harshBraking:
        return 'Harsh Braking';
      case DrivingEventType.harshAcceleration:
        return 'Harsh Acceleration';
      case DrivingEventType.sharpTurn:
        return 'Sharp Turn';
      case DrivingEventType.suddenStop:
        return 'Sudden Stop';
      case DrivingEventType.highGForce:
        return 'High G-Force';
      case DrivingEventType.speeding:
        return 'Speeding';
      case DrivingEventType.phoneUsage:
        return 'Phone Usage';
      case DrivingEventType.smoothDriving:
        return 'Smooth Driving';
      case DrivingEventType.efficientRoute:
        return 'Efficient Route';
    }
  }
}

final heatmapEngineProvider = Provider<HeatmapEngine>((ref) {
  return HeatmapEngine();
});

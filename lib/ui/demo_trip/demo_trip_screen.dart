import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';
import 'package:trip_pulse_ai/ui/onboarding/sample_drive_preview.dart';

import 'package:trip_pulse_ai/features/trips/domain/demo_trip_fixture.dart';

final demoTripEnabledProvider = StateProvider<bool>((ref) => false);

// Reusable memory-only fixtures from DemoTripFixture.
Trip createDemoTrip() => DemoTripFixture.defaultDemoTrip;
List<Trip> createDemoTrips() => DemoTripFixture.sampleDrives;
DriverScoreState createDemoScore() => DemoTripFixture.demoScore;

class DemoTripScreen extends ConsumerStatefulWidget {
  const DemoTripScreen({super.key});
  @override
  ConsumerState<DemoTripScreen> createState() => _DemoTripScreenState();
}

class _DemoTripScreenState extends ConsumerState<DemoTripScreen> {
  late final List<Trip> trips = createDemoTrips();
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: const Text('Demo dashboard'),
      actions: [
        TextButton(
          onPressed: () {
            ref.read(demoTripEnabledProvider.notifier).state = false;
            Navigator.of(context).pop();
          },
          child: const Text('Exit demo', style: TextStyle(color: Colors.white)),
        ),
      ],
    ),
    body: SingleChildScrollView(
      child: Column(
        children: [
          DashboardOverview(
            previewScore: createDemoScore(),
            previewTrips: trips,
            showActions: false,
            startKey: const ValueKey('demo-start'),
            battleKey: const ValueKey('demo-battle'),
            onStartTrip: () {},
            onViewTrip: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DemoTripDetails(
                  trip: trips.first,
                  allTrips: trips,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class DemoTripDetails extends ConsumerStatefulWidget {
  final Trip trip;
  final List<Trip>? allTrips;
  const DemoTripDetails({super.key, required this.trip, this.allTrips});

  @override
  ConsumerState<DemoTripDetails> createState() => _DemoTripDetailsState();
}

class _DemoTripDetailsState extends ConsumerState<DemoTripDetails> {
  late Trip _selectedTrip = widget.trip;
  late final List<Trip> _trips = widget.allTrips ?? [_selectedTrip];

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(unitProvider);
    final routePoints = _selectedTrip.route
        .map((p) => LatLng(p.latitude, p.longitude))
        .toList();
    final dateFormat = DateFormat('MMM d, h:mm a');

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Demo trip'),
        actions: [
          TextButton(
            onPressed: () {
              ref.read(demoTripEnabledProvider.notifier).state = false;
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Demo data cleared'),
                  duration: Duration(seconds: 2),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text('Clear demo', style: TextStyle(color: Colors.white70)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text(
            _selectedTrip.name ??
                '${_selectedTrip.startAddress ?? 'Start'} → ${_selectedTrip.endAddress ?? 'End'}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            dateFormat.format(_selectedTrip.startTime),
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
          const SizedBox(height: 20),
          SampleDrivePreview(
            key: ValueKey(_selectedTrip.id),
            route: routePoints,
          ),
          const SizedBox(height: 24),
          for (final entry in <String, String>{
            'Distance': units.formatDistance(_selectedTrip.distanceKm),
            'Duration': '${_selectedTrip.duration.inMinutes} min',
            'Average speed': units.formatSpeed(_selectedTrip.analytics!.avgSpeedKmh),
            'Driver score': '${_selectedTrip.analytics!.overallScore.round()} / 100',
          }.entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                entry.key,
                style: const TextStyle(color: Colors.white54),
              ),
              trailing: Text(
                entry.value,
                style: const TextStyle(color: Colors.white, fontSize: 18),
              ),
            ),
          if (_trips.length > 1) ...[
            const SizedBox(height: 28),
            Text(
              'ALL SAMPLE DRIVES (${_trips.length})',
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            for (final t in _trips) ...[
              Builder(
                builder: (context) {
                  final isSelected = t.id == _selectedTrip.id;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _selectedTrip = t),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.1)
                            : const Color(0xFF111111),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? Colors.white54
                              : const Color(0xFF222222),
                          width: isSelected ? 1.5 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked
                                : Icons.route_outlined,
                            size: 18,
                            color: isSelected ? Colors.white : Colors.white38,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.name ?? 'Sample drive',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${units.formatDistance(t.distanceKm)} · ${t.duration.inMinutes} min · ${dateFormat.format(t.startTime)}',
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${t.analytics?.overallScore.round() ?? 0} pts',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
          const SizedBox(height: 24),
          const Text(
            'Demo only. These trips do not affect your history or rankings.',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

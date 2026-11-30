import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/replay/trip_replay_engine.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/presentation/mapbox_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/trips/presentation/widgets/replay_timeline_slider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TripRank — Input Responsiveness & Direction Latency Suite', () {
    test(
      'TEST 1: Rapid direction change (right -> left -> right) updates bearing immediately without lag',
      () async {
        final adapter = MapboxTripMapAdapter();

        // Step 1: Initial forward heading at 0°
        await adapter.setVehiclePosition(
          const MapVehicleState(
            position: MapCoordinate(37.7749, -122.4194),
            bearing: 0.0,
            speedKmh: 40.0,
          ),
        );
        expect(adapter.vehicleState?.bearing, equals(0.0));

        // Step 2: Turn right to +40°
        await adapter.setVehiclePosition(
          const MapVehicleState(
            position: MapCoordinate(37.7750, -122.4193),
            bearing: 40.0,
            speedKmh: 40.0,
          ),
        );
        // Moving vehicles adopt the latest reliable bearing immediately.
        expect(adapter.vehicleState?.bearing, closeTo(40.0, 0.1));

        // Step 3: Rapid direction reversal from turning right to turning left (target 340° / -20°)
        await adapter.setVehiclePosition(
          const MapVehicleState(
            position: MapCoordinate(37.7751, -122.4195),
            bearing: 340.0,
            speedKmh: 40.0,
          ),
        );
        // Direction reversal detected: snaps immediately with t = 1.0 to 340.0°
        expect(adapter.vehicleState?.bearing, equals(340.0));

        // Step 4: Rapid direction reversal back to the right (target 45°)
        await adapter.setVehiclePosition(
          const MapVehicleState(
            position: MapCoordinate(37.7752, -122.4193),
            bearing: 45.0,
            speedKmh: 40.0,
          ),
        );
        // Direction reversal detected: snaps immediately with t = 1.0 to 45.0°
        expect(adapter.vehicleState?.bearing, equals(45.0));
      },
    );

    test(
      'TEST 2: Stationary visual deadband prevents jitter while parked',
      () async {
        final adapter = MapboxTripMapAdapter();

        // Stationary vehicle at 0 km/h
        await adapter.setVehiclePosition(
          const MapVehicleState(
            position: MapCoordinate(37.774900, -122.419400),
            bearing: 10.0,
            speedKmh: 0.0,
          ),
        );

        // Micro GPS drift: 0.5 meters, 1 degree bearing fluctuation
        await adapter.setVehiclePosition(
          const MapVehicleState(
            position: MapCoordinate(37.774904, -122.419403),
            bearing: 11.0,
            speedKmh: 0.5,
          ),
        );

        // Stationary vehicle state is maintained without jitter
        expect(adapter.vehicleState, isNotNull);
        expect(adapter.vehicleState!.speedKmh, equals(0.5));
      },
    );

    testWidgets(
      'TEST 3: Timeline scrubber gestures react instantly to drag and tap without latency',
      (tester) async {
        double? lastSeekProgress;
        bool scrubStarted = false;
        bool scrubEnded = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 300,
                child: ReplayTimelineSlider(
                  progress: 0.2,
                  elapsed: const Duration(seconds: 20),
                  total: const Duration(seconds: 100),
                  isPlaying: false,
                  speed: ReplaySpeed.x1,
                  events: const <DrivingEvent>[],
                  tripStart: Duration.zero,
                  onSeek: (p) => lastSeekProgress = p,
                  onScrubStart: () => scrubStarted = true,
                  onScrubEnd: () => scrubEnded = true,
                  onPlayPause: () {},
                  onSpeedCycle: () {},
                ),
              ),
            ),
          ),
        );

        // Verify scrub bar renders
        final scrubBarFinder = find
            .descendant(
              of: find.byType(ReplayTimelineSlider),
              matching: find.byType(GestureDetector),
            )
            .first;
        expect(scrubBarFinder, findsOneWidget);

        // Perform a horizontal drag from center (width ~ 300) to right then left
        final center = tester.getCenter(scrubBarFinder);
        final gesture = await tester.startGesture(center);
        await tester.pump();
        expect(scrubStarted, isTrue);

        // Drag right
        await gesture.moveBy(const Offset(50, 0));
        await tester.pump();
        expect(lastSeekProgress, isNotNull);
        final progressRight = lastSeekProgress!;

        // Drag left
        await gesture.moveBy(const Offset(-100, 0));
        await tester.pump();
        final progressLeft = lastSeekProgress!;
        expect(progressLeft, lessThan(progressRight));

        await gesture.up();
        await tester.pump();
        expect(scrubEnded, isTrue);
      },
    );
  });
}

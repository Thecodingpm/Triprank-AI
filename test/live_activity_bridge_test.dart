import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/services/live_activity/home_widget_sync_service.dart';
import 'package:trip_pulse_ai/services/live_activity/trip_live_activity_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TripLiveActivityService', () {
    const channel = MethodChannel('triprank/live_activity_test');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    test(
      'no-ops cleanly on non-iOS platforms without invoking channel',
      () async {
        var invoked = false;
        messenger.setMockMethodCallHandler(channel, (_) async {
          invoked = true;
          return null;
        });

        final service = TripLiveActivityService.withChannel(
          channel,
          forceIosPlatform: false,
        );
        final availability = await service.checkAvailability();
        final started = await service.startTrip(
          tripId: 't1',
          startTime: DateTime(2026, 12, 2, 10, 0),
        );
        await service.updateTrip(
          speedKmh: 60,
          distanceKm: 1.5,
          elapsed: const Duration(minutes: 2),
        );
        await service.endTrip();

        expect(availability.supported, isFalse);
        expect(started, isFalse);
        expect(invoked, isFalse);
      },
    );

    test(
      'handles denied permission gracefully without starting activity',
      () async {
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'requestPermission') {
            return {'supported': true, 'enabled': false};
          }
          return null;
        });

        final service = TripLiveActivityService.withChannel(
          channel,
          forceIosPlatform: true,
        );
        final started = await service.startTrip(
          tripId: 't2',
          startTime: DateTime(2026, 12, 2, 10, 0),
        );

        expect(started, isFalse);
        expect(calls, ['requestPermission']);
      },
    );

    test(
      'starts, updates with unit conversion, and ends Live Activity',
      () async {
        final log = <MethodCall>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          log.add(call);
          switch (call.method) {
            case 'requestPermission':
              return {'supported': true, 'enabled': true};
            case 'startActivity':
              return {'started': true, 'activityId': 'act-123'};
            case 'updateActivity':
            case 'endActivity':
              return true;
            default:
              return null;
          }
        });

        final service = TripLiveActivityService.withChannel(
          channel,
          forceIosPlatform: true,
        );

        final started = await service.startTrip(
          tripId: 'trip-99',
          startTime: DateTime(2026, 12, 2, 10, 0),
          speedKmh: 100,
          distanceKm: 10,
          elapsed: const Duration(seconds: 30),
          isImperial: true,
        );
        expect(started, isTrue);

        await service.updateTrip(
          speedKmh: 80,
          distanceKm: 12,
          elapsed: const Duration(minutes: 2),
          isPaused: true,
          isImperial: false,
        );
        await service.endTrip();

        expect(log.map((c) => c.method).toList(), [
          'requestPermission',
          'startActivity',
          'updateActivity',
          'endActivity',
        ]);

        final startArgs = log[1].arguments as Map<Object?, Object?>;
        expect(startArgs['tripId'], 'trip-99');
        expect(startArgs['speedUnit'], 'mph');
        expect(startArgs['distanceUnit'], 'mi');
        expect(startArgs['speed'], closeTo(62.1371, 0.01));
        expect(startArgs['distance'], closeTo(6.21371, 0.01));

        final updateArgs = log[2].arguments as Map<Object?, Object?>;
        expect(updateArgs['speedUnit'], 'km/h');
        expect(updateArgs['distanceUnit'], 'km');
        expect(updateArgs['speed'], 80.0);
        expect(updateArgs['distance'], 12.0);
        expect(updateArgs['elapsedSeconds'], 120);
        expect(updateArgs['isPaused'], isTrue);
      },
    );
  });

  group('HomeWidgetSyncService', () {
    const channel = MethodChannel('triprank/home_widget_test');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('syncs streak and latest trip stats via App Group bridge', () async {
      MethodCall? captured;
      messenger.setMockMethodCallHandler(channel, (call) async {
        captured = call;
        return true;
      });

      final syncService = HomeWidgetSyncService.withChannel(
        channel,
        forceIosPlatform: true,
      );

      await syncService.syncStats(
        streakDays: 5,
        totalTrips: 18,
        overallScore: 92.4,
        lastTripDistanceKm: 16.0,
        lastTripScore: 95.0,
        lastTripAddress: 'Downtown → Airport',
        isImperial: false,
      );

      expect(captured, isNotNull);
      expect(captured!.method, 'updateWidgetData');
      final args = captured!.arguments as Map<Object?, Object?>;
      expect(args['streakDays'], 5);
      expect(args['totalTrips'], 18);
      expect(args['overallScore'], 92.4);
      expect(args['lastTripDistance'], 16.0);
      expect(args['distanceUnit'], 'km');
      expect(args['lastTripAddress'], 'Downtown → Airport');
    });
  });
}

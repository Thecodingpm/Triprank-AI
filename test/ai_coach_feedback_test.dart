import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/ai/ai_driving_coach.dart';
import 'package:trip_pulse_ai/core/ai/models/coach_report.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/scoring/models/driver_score.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/ui/ai_coach/widgets/trip_feedback_view.dart';

void main() {
  group('AiDrivingCoach plain-English trip feedback', () {
    final coach = AiDrivingCoach();

    test('produces specific, jargon-free insights with timing context', () {
      final start = DateTime(2026, 10, 15, 8, 30);
      final analytics = const TripAnalytics(
        overallScore: 71,
        brakingScore: 62,
        accelerationScore: 76,
        corneringScore: 84,
        speedScore: 88,
        focusScore: 100,
        smoothnessScore: 78,
        stabilityScore: 82,
        harshBrakingCount: 3,
        harshAccelerationCount: 1,
        sharpTurnCount: 0,
        suddenStopCount: 0,
        highGForceCount: 0,
        speedingCount: 0,
        phoneUsageCount: 0,
        maxSpeedKmh: 76,
        avgSpeedKmh: 41,
        totalDistanceKm: 12.4,
        totalDuration: Duration(minutes: 18),
        fuelEfficiencyEstimate: 7.4,
        grade: 'B',
      );

      final events = [
        DrivingEvent(
          id: 'e1',
          type: DrivingEventType.harshBraking,
          latitude: 37.77,
          longitude: -122.41,
          intensity: 0.8,
          timestamp: start.add(const Duration(minutes: 2)),
        ),
        DrivingEvent(
          id: 'e2',
          type: DrivingEventType.harshBraking,
          latitude: 37.78,
          longitude: -122.42,
          intensity: 0.7,
          timestamp: start.add(const Duration(minutes: 9)),
        ),
        DrivingEvent(
          id: 'e3',
          type: DrivingEventType.harshBraking,
          latitude: 37.79,
          longitude: -122.43,
          intensity: 0.9,
          timestamp: start.add(const Duration(minutes: 16)),
        ),
        DrivingEvent(
          id: 'e4',
          type: DrivingEventType.harshAcceleration,
          latitude: 37.775,
          longitude: -122.415,
          intensity: 0.6,
          timestamp: start.add(const Duration(minutes: 5)),
        ),
      ];

      final trip = Trip(
        id: 'trip-1',
        startTime: start,
        endTime: start.add(const Duration(minutes: 18)),
        status: TripStatus.completed,
        route: const [],
        events: events,
        analytics: analytics,
        startAddress: 'Oak St',
        endAddress: 'Downtown',
      );

      final report = coach.generateTripReport(trip);

      expect(report.routeLabel, 'Oak St → Downtown');
      expect(report.headline, isNotEmpty);
      expect(report.summary, isNotEmpty);
      expect(report.breakdown.harshBrakingCount, 3);
      expect(report.breakdown.harshAccelerationCount, 1);

      final brakingInsight = report.insights.firstWhere(
        (i) => i.title.toLowerCase().contains('hard stop'),
      );
      expect(brakingInsight.message, contains('3 times'));
      expect(brakingInsight.message, contains('Oak St'));
      expect(brakingInsight.actionableAdvice, isNotNull);

      // Should not include jargon or synthetic fuel estimate clutter
      for (final insight in report.insights) {
        expect(insight.message, isNot(contains('L/100km')));
        expect(
          insight.message.toLowerCase(),
          isNot(contains('lateral g-force')),
        );
        expect(insight.title, isNot(startsWith('Trip Grade:')));
      }

      expect(report.improvementTips, isNotEmpty);
      expect(report.improvementTips.length, lessThanOrEqualTo(2));
    });

    test('builds positive takeaway for clean, composed drives', () {
      final start = DateTime(2026, 10, 16, 17, 15);
      final analytics = const TripAnalytics(
        overallScore: 95,
        brakingScore: 98,
        accelerationScore: 95,
        corneringScore: 96,
        speedScore: 94,
        focusScore: 100,
        smoothnessScore: 96,
        stabilityScore: 95,
        harshBrakingCount: 0,
        harshAccelerationCount: 0,
        sharpTurnCount: 0,
        suddenStopCount: 0,
        highGForceCount: 0,
        speedingCount: 0,
        phoneUsageCount: 0,
        maxSpeedKmh: 68,
        avgSpeedKmh: 45,
        totalDistanceKm: 9.2,
        totalDuration: Duration(minutes: 12),
        fuelEfficiencyEstimate: 5.8,
        grade: 'A+',
      );

      final trip = Trip(
        id: 'trip-clean',
        startTime: start,
        endTime: start.add(const Duration(minutes: 12)),
        status: TripStatus.completed,
        route: const [],
        events: const [],
        analytics: analytics,
      );

      final report = coach.generateTripReport(trip);

      expect(report.headline, isNotEmpty);
      expect(report.summary, isNotEmpty);
      expect(
        report.insights.any((i) => i.priority == InsightPriority.positive),
        isTrue,
      );
    });
  });

  group('TripFeedbackView layout & hierarchy', () {
    TripFeedbackReport buildSampleReport() {
      return TripFeedbackReport(
        tripId: 't-ui',
        tripDate: DateTime(2026, 10, 15, 8, 30),
        duration: const Duration(minutes: 22),
        distanceKm: 14.6,
        overallScore: 78,
        grade: 'B+',
        level: DriverLevel.advanced,
        routeLabel: 'Maple Ave → Tech Park',
        headline: 'Mostly smooth, with 2 late stops',
        summary:
            'Your pace stayed steady overall, with two late brake applications near traffic.',
        avgSpeedKmh: 40,
        maxSpeedKmh: 72,
        insights: const [
          CoachInsight(
            title: 'Hard braking',
            message:
                'You hit the brakes hard 2 times (3m in, near Tech Park). Late braking leaves less reaction space.',
            priority: InsightPriority.important,
            actionableAdvice:
                'Lift off the gas 2–3 seconds earlier when traffic slows ahead.',
            emoji: '🛑',
          ),
        ],
        improvementTips: const [
          'Coast earlier toward red lights so you can brake gradually.',
        ],
        breakdown: const TripScoreBreakdown(
          smoothDriving: 86,
          safeBraking: 66,
          smoothAcceleration: 90,
          stability: 88,
          totalEvents: 2,
          negativeEvents: 2,
          positiveEvents: 0,
          smoothDrivingPercent: 89,
          harshBrakingCount: 2,
        ),
      );
    }

    testWidgets('displays clear hierarchy without opaque weight percentages', (
      tester,
    ) async {
      final report = buildSampleReport();

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            backgroundColor: const Color(0xFF0A0B0F),
            body: TripFeedbackView(report: report),
          ),
        ),
      );

      expect(find.text('Mostly smooth, with 2 late stops'), findsOneWidget);
      expect(find.text('Maple Ave → Tech Park'), findsOneWidget);
      expect(find.text('B+'), findsOneWidget);
      expect(find.text('78/100'), findsOneWidget);
      expect(find.text('14.6 km'), findsOneWidget);
      expect(find.text('22 min'), findsOneWidget);
      expect(find.text('89%'), findsOneWidget);

      // Plain driving pillar labels
      expect(find.text('Steady Flow'), findsOneWidget);
      expect(find.text('Braking Control'), findsOneWidget);
      expect(find.text('Starts & Throttle'), findsOneWidget);
      expect(find.text('Turns & Control'), findsOneWidget);
      expect(find.text('2 hard stops detected'), findsOneWidget);

      // No opaque weight percentages anywhere
      expect(find.textContaining('(40%)'), findsNothing);
      expect(find.textContaining('(25%)'), findsNothing);
      expect(find.textContaining('(20%)'), findsNothing);
      expect(find.textContaining('(15%)'), findsNothing);

      // Unified insights and next-drive focus sections
      expect(find.text('WHAT HAPPENED ON THIS DRIVE'), findsOneWidget);
      expect(find.text('NEXT DRIVE FOCUS'), findsOneWidget);
    });

    testWidgets('renders without overflow on narrow 320px screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            backgroundColor: const Color(0xFF0A0B0F),
            body: TripFeedbackView(report: buildSampleReport()),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}

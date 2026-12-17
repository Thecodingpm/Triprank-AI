import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/analytics/viewmodel/analytics_viewmodel.dart';
import 'package:trip_pulse_ai/ui/analytics_screen/analytics_screen.dart';

class _FakeAnalyticsViewModel extends AnalyticsViewModel {
  final AnalyticsState _seeded;

  _FakeAnalyticsViewModel(super.ref, this._seeded) {
    state = _seeded;
  }

  @override
  Future<void> loadAnalytics() async {
    state = _seeded;
  }
}

void main() {
  group('Stats tab (AnalyticsScreen) matte dark design', () {
    AnalyticsState samplePopulatedState() => AnalyticsState(
      period: AnalyticsPeriod.week,
      isLoading: false,
      avgScore: 91,
      totalDistanceKm: 42.5,
      totalDrivingTime: const Duration(hours: 1, minutes: 14),
      totalTrips: 4,
      avgSpeedKmh: 38,
      maxSpeedKmh: 84,
      monthlyDistanceKm: 120.4,
      dailyStats: [
        DayStats(
          date: DateTime(2026, 10, 12),
          score: 88,
          distanceKm: 12.0,
          tripCount: 1,
        ),
        DayStats(
          date: DateTime(2026, 10, 14),
          score: 94,
          distanceKm: 30.5,
          tripCount: 3,
        ),
      ],
      scoreTrend: const [86, 89, 92, 95],
      speedProfile: const [
        SpeedDataPoint(0, 12),
        SpeedDataPoint(2, 48),
        SpeedDataPoint(4, 62),
        SpeedDataPoint(6, 30),
      ],
      eventBreakdown: const EventBreakdown(
        smoothDriving: 14,
        harshBraking: 1,
        harshAcceleration: 0,
        sharpTurns: 1,
        speeding: 0,
        phoneUsage: 0,
      ),
      brakingScore: 86,
      accelerationScore: 95,
      corneringScore: 88,
      speedScore: 96,
      focusScore: 100,
      smoothnessScore: 92,
    );

    testWidgets('renders matte dark cards, metrics, and clean breakdown', (
      tester,
    ) async {
      final seeded = samplePopulatedState();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsProvider.overrideWith(
              (ref) => _FakeAnalyticsViewModel(ref, seeded),
            ),
          ],
          child: const MaterialApp(home: AnalyticsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Stats'), findsOneWidget);
      expect(find.text('Driver score'), findsOneWidget);
      expect(find.text('91 /100'), findsOneWidget);
      expect(find.text('4 trips · 1h 14m'), findsOneWidget);

      expect(find.text('DISTANCE'), findsOneWidget);
      expect(find.text('AVG SPEED'), findsOneWidget);
      expect(find.text('MAX SPEED'), findsOneWidget);
      expect(find.text('DRIVING MIX'), findsOneWidget);
      expect(find.text('30-DAY DISTANCE'), findsOneWidget);
      expect(find.text('BEST TRIP SCORE'), findsOneWidget);
      expect(find.text('95/100'), findsOneWidget);

      expect(find.text('CATEGORY SCORES'), findsOneWidget);
      expect(find.text('Braking'), findsOneWidget);
      expect(find.text('Accel'), findsOneWidget);
      expect(find.text('Turns'), findsOneWidget);
      expect(find.text('Speed'), findsOneWidget);
      expect(find.text('Focus'), findsOneWidget);
      expect(find.text('Smoothness'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('renders empty state cleanly on narrow 320px screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const emptyState = AnalyticsState(isLoading: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsProvider.overrideWith(
              (ref) => _FakeAnalyticsViewModel(ref, emptyState),
            ),
          ],
          child: const MaterialApp(home: AnalyticsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('-- /100'), findsOneWidget);
      expect(find.text('No events'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

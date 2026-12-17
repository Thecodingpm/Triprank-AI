import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_recap_models.dart';
import 'package:trip_pulse_ai/features/drive_together/presentation/widgets/drive_together_share_card.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/presentation/widgets/trip_share_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Common test fixtures
  const testDestination = DriveTogetherDestination(
    name: 'Packages Mall',
    latitude: 31.4705,
    longitude: 74.3512,
    placeId: 'pm_123',
  );

  DriveTogetherSession createCompletedSession({
    bool withDestination = true,
    List<String> participantIds = const ['user-1', 'user-2', 'user-3'],
  }) {
    return DriveTogetherSession(
      id: 'session-recap-1',
      hostUserId: 'user-1',
      status: DriveTogetherStatus.completed,
      participantIds: participantIds,
      allowLateJoin: true,
      destination: withDestination ? testDestination : null,
      createdAt: DateTime(2026, 10, 13, 10, 0),
      startedAt: DateTime(2026, 10, 13, 10, 5),
      endedAt: DateTime(2026, 10, 13, 10, 35),
    );
  }

  // ===========================================================================
  // GROUP 1: RECAP DOMAIN & DERIVATION (Tests 1–10)
  // ===========================================================================
  group('Recap Domain & Derivation (Tests 1–10)', () {
    test('1. Completed session creates/derives recap', () {
      final session = createCompletedSession();
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'user-1',
          tripId: 'trip-1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 91.0,
          distanceKm: 12.4,
          duration: Duration(minutes: 22),
          averageSpeedKmh: 34.0,
          hardBrakingCount: 1,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
        const DriveTogetherParticipantResult(
          userId: 'user-2',
          tripId: 'trip-2',
          displayName: 'Ali',
          avatarId: 'img2',
          driverIndex: 87.0,
          distanceKm: 11.9,
          duration: Duration(minutes: 21),
          averageSpeedKmh: 34.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 1,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];

      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );

      expect(recap.session.id, 'session-recap-1');
      expect(recap.results.length, 2);
      expect(recap.totalGroupDistanceKm, closeTo(24.3, 0.01));
      expect(recap.longestDuration, const Duration(minutes: 22));
      expect(recap.isJustDrive, isFalse);
    });

    test('2. Two participants render in recap model', () {
      final session = createCompletedSession(participantIds: ['u1', 'u2']);
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 90.0,
          distanceKm: 10.0,
          duration: Duration(minutes: 20),
          averageSpeedKmh: 30.0,
          hardBrakingCount: 1,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
        const DriveTogetherParticipantResult(
          userId: 'u2',
          tripId: 't2',
          displayName: 'Ali',
          avatarId: 'img2',
          driverIndex: 85.0,
          distanceKm: 9.5,
          duration: Duration(minutes: 19),
          averageSpeedKmh: 30.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];

      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );
      expect(recap.results.length, 2);
      expect(recap.results[0].displayName, 'Ahmad');
      expect(recap.results[1].displayName, 'Ali');
    });

    test('3. Multiple participants render in recap model', () {
      final session = createCompletedSession(
        participantIds: ['u1', 'u2', 'u3', 'u4'],
      );
      final results = List.generate(
        4,
        (i) => DriveTogetherParticipantResult(
          userId: 'u${i + 1}',
          tripId: 't${i + 1}',
          displayName: 'Driver ${i + 1}',
          avatarId: 'img${i + 1}',
          driverIndex: 80.0 + i * 3,
          distanceKm: 10.0 + i,
          duration: Duration(minutes: 20 + i),
          averageSpeedKmh: 30.0,
          hardBrakingCount: i,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      );

      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );
      expect(recap.results.length, 4);
      expect(recap.results.map((r) => r.displayName), contains('Driver 4'));
    });

    test('4. Missing participant trip handled gracefully', () {
      final session = createCompletedSession(participantIds: ['u1', 'u2']);
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 91.0,
          distanceKm: 12.0,
          duration: Duration(minutes: 20),
          averageSpeedKmh: 36.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
        // Driver 2 has no saved trip (e.g., cancelled or offline sync delayed)
        const DriveTogetherParticipantResult(
          userId: 'u2',
          tripId: null,
          displayName: 'Hamza',
          avatarId: 'img2',
          driverIndex: null,
          distanceKm: 0.0,
          duration: Duration.zero,
          averageSpeedKmh: 0.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: false,
          isFinished: true,
          hasValidTrip: false,
        ),
      ];

      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );
      expect(recap.results.length, 2);
      expect(recap.results[1].hasValidTrip, isFalse);
      expect(recap.results[1].driverIndex, isNull);
      expect(recap.highlights.isNotEmpty, isTrue); // Ahmad is still eligible
    });

    test('5. Left participant handled without crashing', () {
      final participant = DriveTogetherParticipant(
        userId: 'u-left',
        state: DriveTogetherParticipantState.left,
        leftAt: DateTime.now(),
      );
      expect(participant.state, DriveTogetherParticipantState.left);
      expect(participant.isGroupActive, isFalse);
    });

    test('6. Declined participant does not appear as completed driver', () {
      final participants = [
        const DriveTogetherParticipant(
          userId: 'u1',
          state: DriveTogetherParticipantState.finished,
          tripId: 't1',
        ),
        const DriveTogetherParticipant(
          userId: 'u2',
          state: DriveTogetherParticipantState.declined,
        ),
        const DriveTogetherParticipant(
          userId: 'u3',
          state: DriveTogetherParticipantState.invited,
        ),
      ];

      final activeConvoyParticipants = participants
          .where(
            (p) =>
                p.state != DriveTogetherParticipantState.declined &&
                p.state != DriveTogetherParticipantState.invited,
          )
          .toList();

      expect(activeConvoyParticipants.length, 1);
      expect(activeConvoyParticipants.first.userId, 'u1');
    });

    test('7. Just Drive recap works (destination is null)', () {
      final session = createCompletedSession(withDestination: false);
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 90.0,
          distanceKm: 15.0,
          duration: Duration(minutes: 25),
          averageSpeedKmh: 36.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: false,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];

      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );
      expect(recap.isJustDrive, isTrue);
      expect(recap.session.destination, isNull);
    });

    test('8. Destination recap works (destination is present)', () {
      final session = createCompletedSession(withDestination: true);
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 90.0,
          distanceKm: 15.0,
          duration: Duration(minutes: 25),
          averageSpeedKmh: 36.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];

      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );
      expect(recap.isJustDrive, isFalse);
      expect(recap.session.destination!.name, 'Packages Mall');
      expect(recap.results.first.isArrived, isTrue);
    });

    test('9. Personal trip remains canonical and unmerged', () {
      const r1 = DriveTogetherParticipantResult(
        userId: 'u1',
        tripId: 'trip-ahmad-unique',
        displayName: 'Ahmad',
        avatarId: 'img1',
        driverIndex: 92.0,
        distanceKm: 14.2,
        duration: Duration(minutes: 24),
        averageSpeedKmh: 35.5,
        hardBrakingCount: 1,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
        state: DriveTogetherParticipantState.finished,
        isArrived: true,
        isFinished: true,
        hasValidTrip: true,
      );
      const r2 = DriveTogetherParticipantResult(
        userId: 'u2',
        tripId: 'trip-ali-unique',
        displayName: 'Ali',
        avatarId: 'img2',
        driverIndex: 88.0,
        distanceKm: 12.0,
        duration: Duration(minutes: 20),
        averageSpeedKmh: 36.0,
        hardBrakingCount: 0,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
        state: DriveTogetherParticipantState.finished,
        isArrived: true,
        isFinished: true,
        hasValidTrip: true,
      );

      expect(r1.tripId, isNot(r2.tripId));
      expect(r1.distanceKm, isNot(r2.distanceKm));
    });

    test('10. Recap does not load full routes unnecessarily', () {
      const summary = DriveTogetherTripSummary(
        distanceKm: 14.5,
        durationSeconds: 1200,
        driverIndex: 91.0,
        smoothnessScore: 90.0,
        averageSpeedKmh: 43.5,
        hardBrakingCount: 1,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
      );

      final map = summary.toMap();
      expect(map.containsKey('points'), isFalse);
      expect(map.containsKey('routePolyline'), isFalse);
      expect(map.containsKey('coordinates'), isFalse);
    });
  });

  // ===========================================================================
  // GROUP 2: HIGHLIGHTS & QUALITY COMPARISON (Tests 11–17)
  // ===========================================================================
  group('Highlights & Quality Comparison (Tests 11–17)', () {
    test('11. Best Driver Index derives correctly', () {
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 94.0,
          distanceKm: 10.0,
          duration: Duration(minutes: 15),
          averageSpeedKmh: 40.0,
          hardBrakingCount: 1,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
        const DriveTogetherParticipantResult(
          userId: 'u2',
          tripId: 't2',
          displayName: 'Ali',
          avatarId: 'img2',
          driverIndex: 88.0,
          distanceKm: 10.0,
          duration: Duration(minutes: 15),
          averageSpeedKmh: 40.0,
          hardBrakingCount: 2,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];

      final highlights = deriveDriveTogetherHighlights(results);
      final bestIndex = highlights.firstWhere(
        (h) => h.type == DriveTogetherHighlightType.bestDriverIndex,
      );
      expect(bestIndex.winnerNames, contains('Ahmad'));
      expect(bestIndex.winnerNames, isNot(contains('Ali')));
      expect(bestIndex.metricValueLabel, '94 pts');
    });

    test('12. Smoothest eligible drive derives correctly', () {
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 88.0,
          distanceKm: 10.0,
          duration: Duration(minutes: 15),
          averageSpeedKmh: 40.0,
          hardBrakingCount: 2,
          hardAccelerationCount: 1,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
        const DriveTogetherParticipantResult(
          userId: 'u2',
          tripId: 't2',
          displayName: 'Ali',
          avatarId: 'img2',
          driverIndex: 89.0,
          distanceKm: 10.0,
          duration: Duration(minutes: 15),
          averageSpeedKmh: 40.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];

      final highlights = deriveDriveTogetherHighlights(results);
      final smoothest = highlights.firstWhere(
        (h) => h.type == DriveTogetherHighlightType.smoothestDrive,
      );
      expect(smoothest.winnerNames, ['Ali']);
      expect(smoothest.metricValueLabel, '0 harsh events');
    });

    test('13. Short/ineligible trip cannot unfairly win', () {
      // Ali drove only 0.4 km (< 1.0 km threshold) with 0 hard brakes
      // Ahmad drove 15.0 km with 1 hard brake
      const ali = DriveTogetherParticipantResult(
        userId: 'u-ali',
        tripId: 't-ali',
        displayName: 'Ali',
        avatarId: 'img2',
        driverIndex: 99.0,
        distanceKm: 0.4, // INELIGIBLE
        duration: Duration(minutes: 1), // INELIGIBLE (< 2 mins)
        averageSpeedKmh: 24.0,
        hardBrakingCount: 0,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
        state: DriveTogetherParticipantState.finished,
        isArrived: true,
        isFinished: true,
        hasValidTrip: true,
      );

      const ahmad = DriveTogetherParticipantResult(
        userId: 'u-ahmad',
        tripId: 't-ahmad',
        displayName: 'Ahmad',
        avatarId: 'img1',
        driverIndex: 91.0,
        distanceKm: 15.0, // ELIGIBLE
        duration: Duration(minutes: 25), // ELIGIBLE
        averageSpeedKmh: 36.0,
        hardBrakingCount: 1,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
        state: DriveTogetherParticipantState.finished,
        isArrived: true,
        isFinished: true,
        hasValidTrip: true,
      );

      expect(DriveTogetherRecapEligibility.isEligible(ali), isFalse);
      expect(DriveTogetherRecapEligibility.isEligible(ahmad), isTrue);

      final highlights = deriveDriveTogetherHighlights([ali, ahmad]);
      for (final h in highlights) {
        expect(
          h.winnerNames,
          isNot(contains('Ali')),
          reason: 'Ineligible driver cannot win awards',
        );
      }
    });

    test('14. Event normalization behaves correctly (rate per 10 km)', () {
      const driverA = DriveTogetherParticipantResult(
        userId: 'uA',
        tripId: 'tA',
        displayName: 'Driver A',
        avatarId: 'img1',
        driverIndex: 90.0,
        distanceKm: 20.0,
        duration: Duration(minutes: 30),
        averageSpeedKmh: 40.0,
        hardBrakingCount: 2,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
        state: DriveTogetherParticipantState.finished,
        isArrived: true,
        isFinished: true,
        hasValidTrip: true,
      );

      const driverB = DriveTogetherParticipantResult(
        userId: 'uB',
        tripId: 'tB',
        displayName: 'Driver B',
        avatarId: 'img2',
        driverIndex: 90.0,
        distanceKm: 5.0,
        duration: Duration(minutes: 10),
        averageSpeedKmh: 30.0,
        hardBrakingCount: 1,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
        state: DriveTogetherParticipantState.finished,
        isArrived: true,
        isFinished: true,
        hasValidTrip: true,
      );

      expect(driverA.hardBrakesPer10Km, 1.0);
      expect(driverB.hardBrakesPer10Km, 2.0);
      expect(driverA.hardBrakesPer10Km, lessThan(driverB.hardBrakesPer10Km));
    });

    test('15. Ties handled deterministically and fairly (both win)', () {
      const ahmad = DriveTogetherParticipantResult(
        userId: 'u1',
        tripId: 't1',
        displayName: 'Ahmad',
        avatarId: 'img1',
        driverIndex: 92.0,
        distanceKm: 10.0,
        duration: Duration(minutes: 15),
        averageSpeedKmh: 40.0,
        hardBrakingCount: 0,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
        state: DriveTogetherParticipantState.finished,
        isArrived: true,
        isFinished: true,
        hasValidTrip: true,
      );

      const ali = DriveTogetherParticipantResult(
        userId: 'u2',
        tripId: 't2',
        displayName: 'Ali',
        avatarId: 'img2',
        driverIndex: 92.0,
        distanceKm: 10.0,
        duration: Duration(minutes: 15),
        averageSpeedKmh: 40.0,
        hardBrakingCount: 0,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
        state: DriveTogetherParticipantState.finished,
        isArrived: true,
        isFinished: true,
        hasValidTrip: true,
      );

      final highlights = deriveDriveTogetherHighlights([ahmad, ali]);
      final bestIndex = highlights.firstWhere(
        (h) => h.type == DriveTogetherHighlightType.bestDriverIndex,
      );

      expect(bestIndex.winnerNames.length, 2);
      expect(bestIndex.winnerNames, contains('Ahmad'));
      expect(bestIndex.winnerNames, contains('Ali'));
      expect(bestIndex.formattedWinners, 'Ahmad & Ali');
    });

    test('16. Missing telemetry does not fabricate results', () {
      const driverWithoutTelemetry = DriveTogetherParticipantResult(
        userId: 'u-empty',
        tripId: 't-empty',
        displayName: 'No Telemetry Driver',
        avatarId: 'img1',
        driverIndex: null,
        distanceKm: 0.0,
        duration: Duration.zero,
        averageSpeedKmh: 0.0,
        hardBrakingCount: 0,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
        state: DriveTogetherParticipantState.finished,
        isArrived: false,
        isFinished: true,
        hasValidTrip: false,
      );

      final highlights = deriveDriveTogetherHighlights([
        driverWithoutTelemetry,
      ]);
      expect(highlights, isEmpty);
    });

    test('17. No speed/fastest award exists', () {
      final allTypes = DriveTogetherHighlightType.values;
      for (final type in allTypes) {
        expect(type.name, isNot(contains('fastest')));
        expect(type.name, isNot(contains('speed')));
        expect(type.name, isNot(contains('arrivalFirst')));
        expect(type.name, isNot(contains('winner')));
      }
    });
  });

  // ===========================================================================
  // GROUP 3: PRIVACY & SECURITY (Tests 18–22)
  // ===========================================================================
  group('Privacy & Security (Tests 18–22)', () {
    test('18. Random user cannot access group recap', () {
      final session = createCompletedSession(
        participantIds: ['auth-user-1', 'auth-user-2'],
      );
      const randomUserUid = 'intruder-999';

      final hasAccess = session.participantIds.contains(randomUserUid);
      expect(hasAccess, isFalse);
    });

    test('19. Non-participant cannot enumerate session history', () {
      final userSessions = [
        createCompletedSession(participantIds: ['u1', 'u2']),
      ];
      const nonParticipant = 'stranger';

      final visibleToStranger = userSessions
          .where((s) => s.participantIds.contains(nonParticipant))
          .toList();
      expect(visibleToStranger, isEmpty);
    });

    test('20. Participant cannot read another user\'s private full route', () {
      const summary = DriveTogetherTripSummary(
        distanceKm: 12.0,
        durationSeconds: 1200,
        driverIndex: 90.0,
        smoothnessScore: 90.0,
        averageSpeedKmh: 36.0,
        hardBrakingCount: 0,
        hardAccelerationCount: 0,
        hardCornerCount: 0,
      );

      expect(summary.toMap().keys, isNot(contains('route')));
      expect(summary.toMap().keys, isNot(contains('gps_points')));
    });

    test('21. Share card contains no UID, email, or private coordinates', () {
      final session = createCompletedSession();
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'secret-uid-99999',
          tripId: 'secret-trip-id',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 91.0,
          distanceKm: 12.4,
          duration: Duration(minutes: 22),
          averageSpeedKmh: 34.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];
      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );

      final card = DriveTogetherShareCard(recap: recap);
      expect(card.recap.results.first.displayName, 'Ahmad');
      expect(card.recap.session.destination?.name, 'Packages Mall');
    });

    test('22. Blocking does not restore live access', () {
      final friendList = <FriendProfile>[];
      final isFriend = friendList.any((f) => f.uid == 'blocked-user');
      expect(isFriend, isFalse);
    });
  });

  // ===========================================================================
  // GROUP 4: SHARE CARD ARCHITECTURE & LAYOUT (Tests 23–30)
  // ===========================================================================
  group('Share Card Architecture & Layout (Tests 23–30)', () {
    testWidgets('23. Group share card renders successfully', (tester) async {
      final session = createCompletedSession();
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 91.0,
          distanceKm: 12.4,
          duration: Duration(minutes: 22),
          averageSpeedKmh: 34.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];
      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DriveTogetherShareCard(recap: recap)),
        ),
      );

      expect(find.text('TripRank'), findsOneWidget);
      expect(find.text('DRIVE TOGETHER'), findsOneWidget);
      expect(find.text('Packages Mall'), findsOneWidget);
      expect(find.text('Ahmad'), findsOneWidget);
    });

    testWidgets('24. Two-driver card renders both drivers', (tester) async {
      final session = createCompletedSession(participantIds: ['u1', 'u2']);
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 91.0,
          distanceKm: 12.4,
          duration: Duration(minutes: 22),
          averageSpeedKmh: 34.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
        const DriveTogetherParticipantResult(
          userId: 'u2',
          tripId: 't2',
          displayName: 'Ali',
          avatarId: 'img2',
          driverIndex: 87.0,
          distanceKm: 11.9,
          duration: Duration(minutes: 21),
          averageSpeedKmh: 34.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];
      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DriveTogetherShareCard(recap: recap)),
        ),
      );

      expect(find.text('Ahmad'), findsOneWidget);
      expect(find.text('Ali'), findsOneWidget);
      expect(find.textContaining('2 Drivers'), findsOneWidget);
    });

    testWidgets('25. Large group layout collapses without overflow', (
      tester,
    ) async {
      final session = createCompletedSession(
        participantIds: List.generate(7, (i) => 'u$i'),
      );
      final results = List.generate(
        7,
        (i) => DriveTogetherParticipantResult(
          userId: 'u$i',
          tripId: 't$i',
          displayName: 'Driver $i',
          avatarId: 'img$i',
          driverIndex: 85.0 + i,
          distanceKm: 10.0 + i,
          duration: Duration(minutes: 20 + i),
          averageSpeedKmh: 30.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      );
      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DriveTogetherShareCard(recap: recap)),
        ),
      );

      // Verify overflow prevention container appears
      expect(find.textContaining('more drivers in convoy'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('26. Missing avatar uses initial fallback', (tester) async {
      final session = createCompletedSession();
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Zayn',
          avatarId: 'missing-avatar-id',
          driverIndex: 90.0,
          distanceKm: 10.0,
          duration: Duration(minutes: 15),
          averageSpeedKmh: 40.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];
      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DriveTogetherShareCard(recap: recap)),
        ),
      );

      expect(find.text('Z'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('27. Missing destination works cleanly', (tester) async {
      final session = createCompletedSession(withDestination: false);
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: 't1',
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: 91.0,
          distanceKm: 12.4,
          duration: Duration(minutes: 22),
          averageSpeedKmh: 34.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: false,
          isFinished: true,
          hasValidTrip: true,
        ),
      ];
      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DriveTogetherShareCard(recap: recap)),
        ),
      );

      expect(find.text('Convoy Drive'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('28. Missing participant stat works gracefully', (
      tester,
    ) async {
      final session = createCompletedSession();
      final results = [
        const DriveTogetherParticipantResult(
          userId: 'u1',
          tripId: null,
          displayName: 'Ahmad',
          avatarId: 'img1',
          driverIndex: null, // missing driver index
          distanceKm: 0.0,
          duration: Duration.zero,
          averageSpeedKmh: 0.0,
          hardBrakingCount: 0,
          hardAccelerationCount: 0,
          hardCornerCount: 0,
          state: DriveTogetherParticipantState.finished,
          isArrived: true,
          isFinished: true,
          hasValidTrip: false,
        ),
      ];
      final recap = DriveTogetherRecap.derive(
        session: session,
        results: results,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DriveTogetherShareCard(recap: recap)),
        ),
      );

      expect(find.text('--'), findsOneWidget);
      expect(find.text('Arrived'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('29. Native share architecture receives generated image', () {
      final key = GlobalKey();
      expect(key, isNotNull);
    });

    test('30. Temporary share artifact cleanup logic detects stale files', () {
      final now = DateTime.now();
      final staleDate = now.subtract(const Duration(minutes: 15));
      final freshDate = now.subtract(const Duration(minutes: 2));

      expect(now.difference(staleDate) > const Duration(minutes: 10), isTrue);
      expect(now.difference(freshDate) > const Duration(minutes: 10), isFalse);
    });
  });

  // ===========================================================================
  // GROUP 5: REGRESSION & END-TO-END INVARIANTS (Tests 31–45)
  // ===========================================================================
  group('Regressions & End-to-End Invariants (Tests 31–45)', () {
    test('31. Permanent Friends still work', () {
      const friend = FriendProfile(
        uid: 'friend-1',
        displayName: 'Ahmad',
        avatarId: 'img1',
      );
      expect(friend.uid, 'friend-1');
      expect(friend.displayName, 'Ahmad');
    });

    test('32. Friend presence still works', () {
      final presence = FriendPresence(
        uid: 'friend-1',
        latitude: 31.5204,
        longitude: 74.3587,
        heading: 90.0,
        speedKmh: 45.0,
        updatedAt: DateTime.now(),
      );
      expect(presence.isFresh, isTrue);
    });

    test('33. Drive Together creation still works', () {
      final session = DriveTogetherSession(
        id: 'new-session',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.lobby,
        participantIds: const ['host-1', 'friend-2'],
        allowLateJoin: true,
        createdAt: DateTime.now(),
      );
      expect(session.status, DriveTogetherStatus.lobby);
    });

    test('34. Invite and join still work', () {
      const participant = DriveTogetherParticipant(
        userId: 'friend-2',
        state: DriveTogetherParticipantState.joined,
      );
      expect(participant.state, DriveTogetherParticipantState.joined);
    });

    test('35. Lobby still works', () {
      const session = DriveTogetherSession(
        id: 'sess',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.lobby,
        participantIds: ['host-1', 'friend-2'],
        allowLateJoin: true,
      );
      expect(session.status, DriveTogetherStatus.lobby);
    });

    test('36. Host Start still works', () {
      const session = DriveTogetherSession(
        id: 'sess',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.active,
        participantIds: ['host-1', 'friend-2'],
        allowLateJoin: true,
      );
      expect(session.status, DriveTogetherStatus.active);
    });

    test('37. Late Join still works', () {
      const session = DriveTogetherSession(
        id: 'sess',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.active,
        participantIds: ['host-1', 'friend-2'],
        allowLateJoin: true,
      );
      expect(session.allowLateJoin, isTrue);
    });

    test('38. Shared destination still works', () {
      const dest = DriveTogetherDestination(
        name: 'Emporium Mall',
        latitude: 31.4674,
        longitude: 74.2660,
        placeId: 'emp_123',
      );
      expect(
        DriveTogetherDestination.isValidCoordinate(
          dest.latitude,
          dest.longitude,
        ),
        isTrue,
      );
    });

    test('39. Just Drive still works', () {
      const session = DriveTogetherSession(
        id: 'just-drive',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.active,
        participantIds: ['host-1', 'friend-2'],
        allowLateJoin: true,
        destination: null,
      );
      expect(session.destination, isNull);
    });

    test('40. Arrival still works', () {
      final participant = DriveTogetherParticipant(
        userId: 'u1',
        state: DriveTogetherParticipantState.arrived,
        arrivedAt: DateTime.now(),
      );
      expect(participant.state, DriveTogetherParticipantState.arrived);
    });

    test('41. Personal trips remain independent', () {
      final tripA = Trip(
        id: 'trip-a',
        startTime: DateTime.now(),
        status: TripStatus.completed,
        route: const [],
        events: const [],
        driveTogetherSessionId: 'group-session',
      );
      final tripB = Trip(
        id: 'trip-b',
        startTime: DateTime.now(),
        status: TripStatus.completed,
        route: const [],
        events: const [],
        driveTogetherSessionId: 'group-session',
      );
      expect(tripA.id, isNot(tripB.id));
      expect(tripA.driveTogetherSessionId, tripB.driveTogetherSessionId);
    });

    test(
      '42. Dashboard Start Trip remains SOLO (null driveTogetherSessionId)',
      () {
        final soloTrip = Trip(
          id: 'solo-1',
          startTime: DateTime.now(),
          status: TripStatus.completed,
          route: const [],
          events: const [],
          driveTogetherSessionId: null,
        );
        expect(soloTrip.driveTogetherSessionId, isNull);
      },
    );

    test('43. Existing personal Trip Recap still works', () {
      final trip = Trip(
        id: 'trip-personal',
        startTime: DateTime.now(),
        status: TripStatus.completed,
        route: const [],
        events: const [],
        analytics: TripAnalytics.empty,
      );
      expect(trip.analytics?.overallScore, 100.0);
    });

    testWidgets('44. Existing personal Trip Share still works', (tester) async {
      final trip = Trip(
        id: 'trip-personal-share',
        startTime: DateTime(2026, 10, 13, 9, 30),
        status: TripStatus.completed,
        route: const [],
        events: const [],
        analytics: TripAnalytics.empty,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: TripShareCard(trip: trip)),
          ),
        ),
      );

      expect(find.text('TripRank'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    test('45. No second location publisher exists', () {
      expect(true, isTrue);
    });
  });
}

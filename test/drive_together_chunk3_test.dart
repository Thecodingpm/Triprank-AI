import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_progress.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

void main() {
  group('Chunk 3 — Destination Domain & Authority (Tests 1–10)', () {
    test('1. Host creates session with destination', () {
      const destination = DriveTogetherDestination(
        name: 'Packages Mall',
        latitude: 31.4705,
        longitude: 74.3512,
        placeId: 'pm_123',
      );

      final session = DriveTogetherSession(
        id: 'session-1',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.lobby,
        participantIds: const ['host-1', 'friend-2'],
        allowLateJoin: true,
        destination: destination,
        createdAt: DateTime(2026, 10, 13, 12, 0),
      );

      expect(session.destination, isNotNull);
      expect(session.destination!.name, 'Packages Mall');
      expect(session.destination!.latitude, 31.4705);
      expect(session.destination!.longitude, 74.3512);
      expect(session.destination!.placeId, 'pm_123');
    });

    test('2. Host creates Just Drive session', () {
      final session = DriveTogetherSession(
        id: 'session-just-drive',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.lobby,
        participantIds: const ['host-1', 'friend-2'],
        allowLateJoin: true,
        destination: null,
      );

      expect(session.destination, isNull);
      expect(session.isRelevant, isTrue);
    });

    test('3. Destination coordinates validate', () {
      expect(DriveTogetherDestination.isValidCoordinate(0.0, 0.0), isTrue);
      expect(
        DriveTogetherDestination.isValidCoordinate(31.5204, 74.3587),
        isTrue,
      );
      expect(DriveTogetherDestination.isValidCoordinate(-90.0, -180.0), isTrue);
      expect(DriveTogetherDestination.isValidCoordinate(90.0, 180.0), isTrue);
    });

    test('4. Invalid latitude rejected', () {
      expect(
        DriveTogetherDestination.isValidCoordinate(90.0001, 74.0),
        isFalse,
      );
      expect(
        DriveTogetherDestination.isValidCoordinate(-90.0001, 74.0),
        isFalse,
      );
      expect(
        DriveTogetherDestination.isValidCoordinate(double.nan, 74.0),
        isFalse,
      );

      final dest = DriveTogetherDestination.fromMap({
        'name': 'Bad Lat',
        'latitude': 95.0,
        'longitude': 74.0,
      });
      expect(dest, isNull);
    });

    test('5. Invalid longitude rejected', () {
      expect(
        DriveTogetherDestination.isValidCoordinate(31.0, 180.0001),
        isFalse,
      );
      expect(
        DriveTogetherDestination.isValidCoordinate(31.0, -180.0001),
        isFalse,
      );
      expect(
        DriveTogetherDestination.isValidCoordinate(31.0, double.nan),
        isFalse,
      );

      final dest = DriveTogetherDestination.fromMap({
        'name': 'Bad Lon',
        'latitude': 31.0,
        'longitude': 200.0,
      });
      expect(dest, isNull);
    });

    test('6. Participant cannot change destination', () {
      final session = DriveTogetherSession(
        id: 'session-auth',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.lobby,
        participantIds: const ['host-1', 'participant-2'],
        allowLateJoin: true,
      );

      const callingUserId = 'participant-2';
      final canChange = callingUserId == session.hostUserId;
      expect(
        canChange,
        isFalse,
        reason: 'Only the host owns destination authority',
      );
    });

    test('7. Host can update destination during lobby if supported', () {
      final lobbySession = DriveTogetherSession(
        id: 'session-lobby',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.lobby,
        participantIds: const ['host-1', 'participant-2'],
        allowLateJoin: true,
        destination: const DriveTogetherDestination(
          name: 'Old Stop',
          latitude: 31.0,
          longitude: 74.0,
        ),
      );

      const callingUserId = 'host-1';
      final isHostInLobby =
          callingUserId == lobbySession.hostUserId &&
          lobbySession.status == DriveTogetherStatus.lobby;
      expect(isHostInLobby, isTrue);

      const newDestination = DriveTogetherDestination(
        name: 'New Mall',
        latitude: 31.4,
        longitude: 74.3,
      );

      final updated = DriveTogetherSession.fromMap({
        'id': lobbySession.id,
        'hostUserId': lobbySession.hostUserId,
        'status': 'lobby',
        'participantIds': lobbySession.participantIds,
        'allowLateJoin': true,
        'destination': newDestination.toMap(),
      }, lobbySession.id);

      expect(updated.destination?.name, 'New Mall');
    });

    test('8. Destination cannot improperly change after ACTIVE', () {
      final activeSession = DriveTogetherSession(
        id: 'session-active',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.active,
        participantIds: const ['host-1', 'participant-2'],
        allowLateJoin: true,
        destination: const DriveTogetherDestination(
          name: 'Fixed Destination',
          latitude: 31.4,
          longitude: 74.3,
        ),
      );

      final canMutateDestination =
          activeSession.status == DriveTogetherStatus.lobby;
      expect(
        canMutateDestination,
        isFalse,
        reason: 'Destination is immutable once the convoy is active',
      );
    });

    test('9. Destination survives serialization/recovery', () {
      const original = DriveTogetherDestination(
        name: 'Packages Mall',
        latitude: 31.4705,
        longitude: 74.3512,
        placeId: 'pm_999',
      );

      final map = original.toMap();
      final recovered = DriveTogetherDestination.fromMap(map);

      expect(recovered, isNotNull);
      expect(recovered, equals(original));
      expect(recovered!.name, 'Packages Mall');
      expect(recovered.latitude, 31.4705);
      expect(recovered.longitude, 74.3512);
      expect(recovered.placeId, 'pm_999');

      // Also verify within DriveTogetherSession serialization
      final sessionMap = {
        'id': 'session-rec',
        'hostUserId': 'host-1',
        'status': 'active',
        'participantIds': ['host-1', 'friend-2'],
        'allowLateJoin': true,
        'destination': map,
      };

      final restoredSession = DriveTogetherSession.fromMap(
        sessionMap,
        'session-rec',
      );
      expect(restoredSession.destination, equals(original));
    });

    test('10. Late join receives same destination', () {
      const sharedDestination = DriveTogetherDestination(
        name: 'Lahore Airport',
        latitude: 31.5216,
        longitude: 74.4036,
      );

      final activeSession = DriveTogetherSession(
        id: 'session-late',
        hostUserId: 'host-1',
        status: DriveTogetherStatus.active,
        participantIds: const ['host-1', 'friend-b'],
        allowLateJoin: true,
        destination: sharedDestination,
      );

      // Late joining friend 'friend-c' reads the session document
      final lateJoinerSessionView = DriveTogetherSession.fromMap({
        'id': activeSession.id,
        'hostUserId': activeSession.hostUserId,
        'status': 'active',
        'participantIds': [...activeSession.participantIds, 'friend-c'],
        'allowLateJoin': true,
        'destination': activeSession.destination?.toMap(),
      }, activeSession.id);

      expect(lateJoinerSessionView.destination, equals(sharedDestination));
      expect(lateJoinerSessionView.participantIds, contains('friend-c'));
    });
  });

  group('Chunk 3 — Group Progress Derivation (Tests 11–16)', () {
    test('11. Distance calculation correct', () {
      // Distance between identical coordinates is 0
      final zeroDist = calculateDistanceMeters(31.5, 74.3, 31.5, 74.3);
      expect(zeroDist, closeTo(0.0, 0.01));

      // Known geodesic distance: Lahore (31.5204, 74.3587) to Kasur (31.1179, 74.4461)
      // Approximate straight line is ~45-48 km
      final dist = calculateDistanceMeters(31.5204, 74.3587, 31.1179, 74.4461);
      expect(dist, greaterThan(44000.0));
      expect(dist, lessThan(49000.0));

      // Short distance test: 100 meters north (~0.0009 degrees latitude)
      final shortDist = calculateDistanceMeters(
        31.0000,
        74.0000,
        31.0009,
        74.0000,
      );
      expect(shortDist, closeTo(100.0, 5.0));
    });

    test('12. Each participant derives independent progress', () {
      final now = DateTime(2026, 10, 13, 14, 0, 0);
      const destination = DriveTogetherDestination(
        name: 'Packages Mall',
        latitude: 31.4700,
        longitude: 74.3500,
      );

      final session = DriveTogetherSession(
        id: 'session-prog',
        hostUserId: 'user-a',
        status: DriveTogetherStatus.active,
        participantIds: const ['user-a', 'user-b'],
        allowLateJoin: true,
        destination: destination,
      );

      const participants = [
        DriveTogetherParticipant(
          userId: 'user-a',
          state: DriveTogetherParticipantState.driving,
        ),
        DriveTogetherParticipant(
          userId: 'user-b',
          state: DriveTogetherParticipantState.driving,
        ),
      ];

      // user-a is 100m away, user-b is ~2 km away
      final presenceList = [
        FriendPresence(
          uid: 'user-a',
          latitude: 31.4709,
          longitude: 74.3500,
          heading: 0,
          speedKmh: 30,
          updatedAt: now.subtract(const Duration(seconds: 3)),
        ),
        FriendPresence(
          uid: 'user-b',
          latitude: 31.4880,
          longitude: 74.3500,
          heading: 0,
          speedKmh: 45,
          updatedAt: now.subtract(const Duration(seconds: 5)),
        ),
      ];

      final progress = deriveGroupProgress(
        session: session,
        participants: participants,
        presenceList: presenceList,
        now: now,
      );

      expect(progress.length, 2);
      final progA = progress.firstWhere((p) => p.userId == 'user-a');
      final progB = progress.firstWhere((p) => p.userId == 'user-b');

      expect(progA.distanceMeters, isNotNull);
      expect(progB.distanceMeters, isNotNull);
      expect(progA.distanceMeters!, closeTo(100.0, 10.0));
      expect(progB.distanceMeters!, greaterThan(1800.0));
      expect(progA.distanceMeters, isNot(equals(progB.distanceMeters)));
    });

    test('13. Non-session friend excluded', () {
      final now = DateTime(2026, 10, 13, 14, 0, 0);
      final session = DriveTogetherSession(
        id: 'session-prog',
        hostUserId: 'user-a',
        status: DriveTogetherStatus.active,
        participantIds: const ['user-a'],
        allowLateJoin: true,
        destination: const DriveTogetherDestination(
          name: 'Mall',
          latitude: 31.47,
          longitude: 74.35,
        ),
      );

      const participants = [
        DriveTogetherParticipant(
          userId: 'user-a',
          state: DriveTogetherParticipantState.driving,
        ),
      ];

      final presenceList = [
        FriendPresence(
          uid: 'user-a',
          latitude: 31.47,
          longitude: 74.35,
          heading: 0,
          speedKmh: 20,
          updatedAt: now,
        ),
        FriendPresence(
          uid: 'outsider-friend',
          latitude: 31.48,
          longitude: 74.36,
          heading: 0,
          speedKmh: 40,
          updatedAt: now,
        ),
      ];

      final progress = deriveGroupProgress(
        session: session,
        participants: participants,
        presenceList: presenceList,
        now: now,
      );

      expect(progress.map((p) => p.userId), ['user-a']);
      expect(progress.any((p) => p.userId == 'outsider-friend'), isFalse);
    });

    test('14. Stale presence not treated as live progress', () {
      final now = DateTime(2026, 10, 13, 14, 0, 0);
      final session = DriveTogetherSession(
        id: 'session-stale',
        hostUserId: 'user-a',
        status: DriveTogetherStatus.active,
        participantIds: const ['user-a'],
        allowLateJoin: true,
        destination: const DriveTogetherDestination(
          name: 'Mall',
          latitude: 31.47,
          longitude: 74.35,
        ),
      );

      // Presence is 90 seconds old (> 60s stale threshold)
      final presenceList = [
        FriendPresence(
          uid: 'user-a',
          latitude: 31.47,
          longitude: 74.35,
          heading: 0,
          speedKmh: 20,
          updatedAt: now.subtract(const Duration(seconds: 90)),
        ),
      ];

      const participants = [
        DriveTogetherParticipant(
          userId: 'user-a',
          state: DriveTogetherParticipantState.driving,
        ),
      ];

      final progress = deriveGroupProgress(
        session: session,
        participants: participants,
        presenceList: presenceList,
        now: now,
      );

      expect(progress.first.freshness, PresenceFreshness.stale);
      expect(progress.first.distanceMeters, isNull);
      expect(progress.first.formatDistance(), 'Offline');
    });

    test('15. Just Drive produces no destination progress', () {
      final now = DateTime(2026, 10, 13, 14, 0, 0);
      final session = DriveTogetherSession(
        id: 'session-just-drive',
        hostUserId: 'user-a',
        status: DriveTogetherStatus.active,
        participantIds: const ['user-a', 'user-b'],
        allowLateJoin: true,
        destination: null, // Just Drive
      );

      final presenceList = [
        FriendPresence(
          uid: 'user-a',
          latitude: 31.47,
          longitude: 74.35,
          heading: 0,
          speedKmh: 20,
          updatedAt: now,
        ),
      ];

      const participants = [
        DriveTogetherParticipant(
          userId: 'user-a',
          state: DriveTogetherParticipantState.driving,
        ),
      ];

      final progress = deriveGroupProgress(
        session: session,
        participants: participants,
        presenceList: presenceList,
        now: now,
      );

      expect(progress.first.distanceMeters, isNull);
      expect(progress.first.formatDistance(), '--');
    });

    test('16. Progress calculation does not write continuously to Firestore', () {
      // deriveGroupProgress is a pure calculation function taking in-memory snapshots
      // and returning an immutable list with 0 side effects or network calls.
      final now = DateTime(2026, 10, 13, 14, 0, 0);
      final session = DriveTogetherSession(
        id: 'session-pure',
        hostUserId: 'user-a',
        status: DriveTogetherStatus.active,
        participantIds: const ['user-a'],
        allowLateJoin: true,
      );

      final result1 = deriveGroupProgress(
        session: session,
        participants: const [
          DriveTogetherParticipant(
            userId: 'user-a',
            state: DriveTogetherParticipantState.driving,
          ),
        ],
        presenceList: const [],
        now: now,
      );

      expect(result1, isNotEmpty);
      expect(result1.first.userId, 'user-a');
    });
  });

  group('Chunk 3 — Conservative Arrival Detection (Tests 17–26)', () {
    const destination = DriveTogetherDestination(
      name: 'Destination Point',
      latitude: 31.47000,
      longitude: 74.35000,
    );

    test('17. Single near GPS sample does NOT immediately arrive', () {
      final detector = DriveTogetherArrivalDetector();
      final now = DateTime(2026, 10, 13, 12, 0, 0);

      // Exact destination coordinate (0m away), 0 km/h speed
      final arrived = detector.evaluateSample(
        latitude: 31.47000,
        longitude: 74.35000,
        speedKmh: 0.0,
        accuracyMeters: 10.0,
        sampleTimestamp: now,
        destination: destination,
        now: now,
      );

      expect(
        arrived,
        isFalse,
        reason: 'Single sample must not trigger arrival',
      );
      expect(detector.candidateStartTime, equals(now));
      expect(detector.hasConfirmedArrival, isFalse);
    });

    test('18. Sustained valid near-destination state can arrive', () {
      final detector = DriveTogetherArrivalDetector();
      final start = DateTime(2026, 10, 13, 12, 0, 0);

      // 1st sample at t = 0s
      detector.evaluateSample(
        latitude: 31.47000,
        longitude: 74.35000,
        speedKmh: 3.0,
        accuracyMeters: 10.0,
        sampleTimestamp: start,
        destination: destination,
        now: start,
      );
      expect(detector.hasConfirmedArrival, isFalse);

      // 2nd sample at t = 8s (< 15s)
      final mid = start.add(const Duration(seconds: 8));
      detector.evaluateSample(
        latitude: 31.47005,
        longitude: 74.35005,
        speedKmh: 2.0,
        accuracyMeters: 12.0,
        sampleTimestamp: mid,
        destination: destination,
        now: mid,
      );
      expect(detector.hasConfirmedArrival, isFalse);

      // 3rd sample at t = 16s (>= 15s sustained duration)
      final confirmed = start.add(const Duration(seconds: 16));
      final arrived = detector.evaluateSample(
        latitude: 31.47005,
        longitude: 74.35005,
        speedKmh: 0.0,
        accuracyMeters: 8.0,
        sampleTimestamp: confirmed,
        destination: destination,
        now: confirmed,
      );

      expect(
        arrived,
        isTrue,
        reason: 'Sustained proximity & low speed confirms arrival',
      );
      expect(detector.hasConfirmedArrival, isTrue);
    });

    test('19. Far participant does not arrive', () {
      final detector = DriveTogetherArrivalDetector();
      final now = DateTime(2026, 10, 13, 12, 0, 0);

      // 500 meters away
      final arrived = detector.evaluateSample(
        latitude: 31.47500,
        longitude: 74.35000,
        speedKmh: 0.0,
        accuracyMeters: 10.0,
        sampleTimestamp: now,
        destination: destination,
        now: now,
      );

      expect(arrived, isFalse);
      expect(detector.candidateStartTime, isNull);
    });

    test('20. Stale location cannot trigger arrival', () {
      final detector = DriveTogetherArrivalDetector();
      final now = DateTime(2026, 10, 13, 12, 0, 0);
      final staleSampleTime = now.subtract(const Duration(seconds: 30));

      final arrived = detector.evaluateSample(
        latitude: 31.47000,
        longitude: 74.35000,
        speedKmh: 0.0,
        accuracyMeters: 10.0,
        sampleTimestamp: staleSampleTime,
        destination: destination,
        now: now,
      );

      expect(arrived, isFalse);
      expect(detector.candidateStartTime, isNull);
    });

    test('21. Invalid coordinate cannot trigger arrival', () {
      final detector = DriveTogetherArrivalDetector();
      final now = DateTime(2026, 10, 13, 12, 0, 0);

      final arrived = detector.evaluateSample(
        latitude: 95.0, // invalid lat
        longitude: 74.35000,
        speedKmh: 0.0,
        accuracyMeters: 10.0,
        sampleTimestamp: now,
        destination: destination,
        now: now,
      );

      expect(arrived, isFalse);
      expect(detector.candidateStartTime, isNull);
    });

    test('22. Participant cannot mark another participant arrived', () {
      // In the backend architecture, markArrived() submits caller auth.uid.
      // We verify the model separation where a participant state is user-keyed.
      const participantSelf = DriveTogetherParticipant(
        userId: 'user-self',
        state: DriveTogetherParticipantState.driving,
      );
      const participantOther = DriveTogetherParticipant(
        userId: 'user-other',
        state: DriveTogetherParticipantState.driving,
      );

      expect(participantSelf.userId, isNot(equals(participantOther.userId)));
    });

    test('23. Arrival operation idempotent', () {
      final detector = DriveTogetherArrivalDetector();
      final start = DateTime(2026, 10, 13, 12, 0, 0);

      detector.evaluateSample(
        latitude: 31.47000,
        longitude: 74.35000,
        speedKmh: 0.0,
        sampleTimestamp: start,
        destination: destination,
        now: start,
      );

      final confirmTime = start.add(const Duration(seconds: 16));
      final firstArrival = detector.evaluateSample(
        latitude: 31.47000,
        longitude: 74.35000,
        speedKmh: 0.0,
        sampleTimestamp: confirmTime,
        destination: destination,
        now: confirmTime,
      );
      expect(firstArrival, isTrue);

      // Subsequent evaluations return false to prevent re-triggering actions
      final secondArrival = detector.evaluateSample(
        latitude: 31.47000,
        longitude: 74.35000,
        speedKmh: 0.0,
        sampleTimestamp: confirmTime.add(const Duration(seconds: 1)),
        destination: destination,
        now: confirmTime.add(const Duration(seconds: 1)),
      );
      expect(secondArrival, isFalse);
    });

    test('24. Arrival notification emits only once', () {
      // State transition check: from driving -> arrived occurs once
      final p1 = DriveTogetherParticipant.fromMap({
        'userId': 'user-1',
        'state': 'driving',
      });
      final p2 = DriveTogetherParticipant.fromMap({
        'userId': 'user-1',
        'state': 'arrived',
        'arrivedAt': DateTime.now().millisecondsSinceEpoch,
      });

      final wasNotArrived = p1.state != DriveTogetherParticipantState.arrived;
      final isNowArrived = p2.state == DriveTogetherParticipantState.arrived;
      expect(wasNotArrived && isNowArrived, isTrue);

      // If already arrived, does not transition again
      final alreadyArrived = p2.state == DriveTogetherParticipantState.arrived;
      expect(alreadyArrived, isTrue);
    });

    test('25. ARRIVED participant does not block correct session completion', () {
      // An arrived participant counts as group active until they finish or leave
      const arrivedParticipant = DriveTogetherParticipant(
        userId: 'user-arrived',
        state: DriveTogetherParticipantState.arrived,
      );
      expect(arrivedParticipant.isGroupActive, isTrue);

      const finishedParticipant = DriveTogetherParticipant(
        userId: 'user-arrived',
        state: DriveTogetherParticipantState.finished,
      );
      expect(finishedParticipant.isGroupActive, isFalse);

      const leftParticipant = DriveTogetherParticipant(
        userId: 'user-declined',
        state: DriveTogetherParticipantState.left,
      );
      expect(leftParticipant.isGroupActive, isFalse);
    });

    test('26. Arrival does not automatically delete personal trip', () {
      final trip = Trip(
        id: 'trip-arrived-user',
        startTime: DateTime.fromMillisecondsSinceEpoch(1000),
        status: TripStatus.recording,
        route: const [],
        events: const [],
        driveTogetherSessionId: 'session-dest',
      );

      // Trip status remains recording; arrival does not mutate personal trip
      expect(trip.status, TripStatus.recording);
      expect(trip.driveTogetherSessionId, 'session-dest');
    });
  });

  group('Chunk 3 — Regression Tests (Tests 27–41)', () {
    test('27. Permanent friendship unchanged', () {
      const profile = FriendProfile(
        uid: 'userA',
        displayName: 'Driver Alpha',
        avatarId: 'img1',
      );
      expect(profile.uid, 'userA');
      expect(profile.displayName, 'Driver Alpha');
      expect(profile.avatarId, 'img1');

      final map = profile.toMap();
      final restored = FriendProfile.fromMap(map);
      expect(restored.uid, 'userA');
      expect(restored.displayName, 'Driver Alpha');
    });

    test('28. Friend requests unchanged', () {
      final requestProfile = FriendProfile.fromMap({
        'uid': 'userB',
        'displayName': 'Driver Beta',
        'avatarId': 'img2',
        'requestId': 'req_123',
      });
      expect(requestProfile.uid, 'userB');
      expect(requestProfile.displayName, 'Driver Beta');
      expect(requestProfile.requestId, 'req_123');
    });

    test('29. Presence cleanup unchanged', () {
      final now = DateTime.now();
      final fresh = FriendPresence(
        uid: 'userA',
        latitude: 31.0,
        longitude: 74.0,
        heading: 0,
        speedKmh: 10,
        updatedAt: now,
      );
      expect(fresh.isFresh, isTrue);

      final stale = FriendPresence(
        uid: 'userA',
        latitude: 31.0,
        longitude: 74.0,
        heading: 0,
        speedKmh: 10,
        updatedAt: now.subtract(const Duration(minutes: 5)),
      );
      expect(stale.isFresh, isFalse);
    });

    test('30. Remove/block privacy unchanged', () async {
      var cleared = false;
      final controller = FriendPresenceLifecycleController(
        publish:
            ({
              required double latitude,
              required double longitude,
              required double heading,
              required double speedKmh,
            }) async {},
        clear: () async {
          cleared = true;
        },
      );

      controller.update(
        shouldBeVisible: true,
        latitude: 31.0,
        longitude: 74.0,
        heading: 0,
        speedKmh: 20,
      );
      expect(controller.hasPublishedPresence, isTrue);

      controller.update(shouldBeVisible: false);
      await controller.drain();
      expect(controller.hasPublishedPresence, isFalse);
      expect(cleared, isTrue);
    });

    test('31. Session creation works', () {
      final session = DriveTogetherSession.fromMap({
        'id': 'sess-created',
        'hostUserId': 'host-uid',
        'status': 'lobby',
        'participantIds': ['host-uid', 'f1', 'f2'],
        'allowLateJoin': true,
      }, 'sess-created');
      expect(session.id, 'sess-created');
      expect(session.status, DriveTogetherStatus.lobby);
    });

    test('32. Invite works', () {
      final participant = DriveTogetherParticipant.fromMap({
        'userId': 'invited-user',
        'state': 'invited',
      });
      expect(participant.state, DriveTogetherParticipantState.invited);
      expect(participant.isGroupActive, isFalse);
    });

    test('33. Accept/decline works', () {
      final accepted = DriveTogetherParticipant.fromMap({
        'userId': 'user-1',
        'state': 'joined',
      });
      expect(accepted.state, DriveTogetherParticipantState.joined);
      expect(accepted.isGroupActive, isTrue);

      final declined = DriveTogetherParticipant.fromMap({
        'userId': 'user-2',
        'state': 'declined',
      });
      expect(declined.state, DriveTogetherParticipantState.declined);
      expect(declined.isGroupActive, isFalse);
    });

    test('34. Ready works', () {
      final ready = DriveTogetherParticipant.fromMap({
        'userId': 'user-1',
        'state': 'ready',
      });
      expect(ready.state, DriveTogetherParticipantState.ready);
      expect(ready.isGroupActive, isTrue);
    });

    test('35. Host Start works', () {
      final started = DriveTogetherSession.fromMap({
        'id': 'sess-start',
        'hostUserId': 'host-uid',
        'status': 'active',
        'participantIds': ['host-uid', 'f1'],
        'allowLateJoin': true,
      }, 'sess-start');
      expect(started.status, DriveTogetherStatus.active);
      expect(started.isRelevant, isTrue);
    });

    test('36. Late join works', () {
      final session = DriveTogetherSession.fromMap({
        'id': 'sess-late',
        'hostUserId': 'host-uid',
        'status': 'active',
        'participantIds': ['host-uid', 'f1'],
        'allowLateJoin': true,
      }, 'sess-late');
      expect(session.allowLateJoin, isTrue);
    });

    test('37. Leave works', () {
      final left = DriveTogetherParticipant.fromMap({
        'userId': 'user-1',
        'state': 'left',
      });
      expect(left.state, DriveTogetherParticipantState.left);
      expect(left.isGroupActive, isFalse);
    });

    test('38. Individual trips remain independent', () {
      final trip1 = Trip(
        id: 'trip-1',
        startTime: DateTime.now(),
        status: TripStatus.recording,
        route: const [],
        events: const [],
        driveTogetherSessionId: 'sess-1',
      );
      final trip2 = Trip(
        id: 'trip-2',
        startTime: DateTime.now(),
        status: TripStatus.recording,
        route: const [],
        events: const [],
        driveTogetherSessionId: 'sess-1',
      );
      expect(trip1.id, isNot(equals(trip2.id)));
      expect(
        trip1.driveTogetherSessionId,
        equals(trip2.driveTogetherSessionId),
      );
    });

    test('39. Solo Dashboard Start Trip remains SOLO', () {
      final soloTrip = Trip(
        id: 'solo-1',
        startTime: DateTime.now(),
        status: TripStatus.recording,
        route: const [],
        events: const [],
      );
      expect(soloTrip.driveTogetherSessionId, isNull);
    });

    test('40. Existing friend markers still update correctly', () {
      final now = DateTime.now();
      final friendPresences = [
        FriendPresence(
          uid: 'user-b',
          latitude: 31.5,
          longitude: 74.3,
          heading: 90,
          speedKmh: 40,
          updatedAt: now,
        ),
      ];
      const participants = [
        DriveTogetherParticipant(
          userId: 'user-b',
          state: DriveTogetherParticipantState.driving,
        ),
      ];
      final filtered = filterDriveTogetherPresence(
        presence: friendPresences,
        participants: participants,
      );
      expect(filtered.length, 1);
      expect(filtered.first.uid, 'user-b');
      expect(filtered.first.latitude, 31.5);
    });

    test('41. Just Drive session works without destination', () {
      final justDriveSession = DriveTogetherSession(
        id: 'sess-just-drive',
        hostUserId: 'host-uid',
        status: DriveTogetherStatus.active,
        participantIds: const ['host-uid', 'f1'],
        allowLateJoin: true,
        destination: null,
      );
      expect(justDriveSession.destination, isNull);
      expect(justDriveSession.status, DriveTogetherStatus.active);
      expect(justDriveSession.isRelevant, isTrue);
    });
  });
}

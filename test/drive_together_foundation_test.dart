import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

void main() {
  group('Drive Together domain foundation', () {
    test('session model supports multiple participants and typed status', () {
      final session = DriveTogetherSession.fromMap({
        'hostUserId': 'a',
        'status': 'active',
        'participantIds': ['a', 'b', 'c'],
        'allowLateJoin': true,
      }, 'session');
      expect(session.id, 'session');
      expect(session.status, DriveTogetherStatus.active);
      expect(session.participantIds, ['a', 'b', 'c']);
      expect(session.isRelevant, isTrue);
      expect(maxDriveTogetherParticipants, 10);
    });

    test('participant state is independent and tracks its personal trip', () {
      final participant = DriveTogetherParticipant.fromMap({
        'userId': 'b',
        'state': 'driving',
        'tripId': 'trip-b',
      });
      expect(participant.state, DriveTogetherParticipantState.driving);
      expect(participant.tripId, 'trip-b');
      expect(participant.isGroupActive, isTrue);
    });

    test(
      'group map filters the existing presence stream by session members',
      () {
        final now = DateTime.now();
        final presence = [
          FriendPresence(
            uid: 'b',
            latitude: 1,
            longitude: 1,
            heading: 0,
            speedKmh: 20,
            updatedAt: now,
          ),
          FriendPresence(
            uid: 'c',
            latitude: 2,
            longitude: 2,
            heading: 0,
            speedKmh: 30,
            updatedAt: now,
          ),
          FriendPresence(
            uid: 'not-in-session',
            latitude: 3,
            longitude: 3,
            heading: 0,
            speedKmh: 40,
            updatedAt: now,
          ),
        ];
        const participants = [
          DriveTogetherParticipant(
            userId: 'b',
            state: DriveTogetherParticipantState.driving,
          ),
          DriveTogetherParticipant(
            userId: 'c',
            state: DriveTogetherParticipantState.left,
          ),
        ];
        expect(
          filterDriveTogetherPresence(
            presence: presence,
            participants: participants,
          ).map((item) => item.uid),
          ['b'],
        );
      },
    );

    test(
      'personal trip stores nullable session context without breaking solo trips',
      () {
        final trip = Trip(
          id: 'trip-a',
          startTime: DateTime.fromMillisecondsSinceEpoch(1),
          status: TripStatus.completed,
          route: const [],
          events: const [],
          driveTogetherSessionId: 'session-a',
        );
        final restored = Trip.fromMap(trip.toLocalMap());
        expect(restored.driveTogetherSessionId, 'session-a');

        final legacy = Map<String, dynamic>.from(trip.toLocalMap())
          ..remove('driveTogetherSessionId');
        expect(Trip.fromMap(legacy).driveTogetherSessionId, isNull);
        expect(
          Trip(
            id: 'solo',
            startTime: DateTime.fromMillisecondsSinceEpoch(1),
            status: TripStatus.recording,
            route: const [],
            events: const [],
          ).driveTogetherSessionId,
          isNull,
        );
      },
    );
  });
}

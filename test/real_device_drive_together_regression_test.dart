import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/friends/domain/friend_profile_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';
import 'package:trip_pulse_ai/ui/friends/friend_profile_screen.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/drive_together_panel.dart';

class FakeBackendDriveRepository extends Fake implements DriveTogetherRepository {
  bool acceptCalled = false;
  bool declineCalled = false;
  bool leaveCalled = false;
  Completer<void>? acceptCompleter;
  Object? acceptError;

  @override
  Future<void> acceptInvite(String sessionId) async {
    acceptCalled = true;
    if (acceptCompleter != null) {
      await acceptCompleter!.future;
    }
    if (acceptError != null) {
      throw acceptError!;
    }
  }

  @override
  Future<void> declineInvite(String sessionId) async {
    declineCalled = true;
  }

  @override
  Future<void> leaveSession(String sessionId) async {
    leaveCalled = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const friendAli = FriendProfile(
    uid: 'ali-1',
    displayName: 'Ali',
    avatarId: 'img1',
  );

  DriveTogetherSession makeSession({
    required String id,
    DriveTogetherStatus status = DriveTogetherStatus.lobby,
    List<String> participantIds = const ['host-1', 'me-uid'],
    DateTime? createdAt,
  }) {
    return DriveTogetherSession(
      id: id,
      hostUserId: 'host-1',
      status: status,
      participantIds: participantIds,
      allowLateJoin: true,
      createdAt: createdAt ?? DateTime.now(),
    );
  }

  DriveTogetherParticipant makeParticipant({
    required DriveTogetherParticipantState state,
    String userId = 'me-uid',
  }) {
    return DriveTogetherParticipant(
      userId: userId,
      state: state,
    );
  }

  group('Real Device Drive Together Regression Suite', () {
    test('1 & 6. Active session provider identifies continuing states and ignores invited state', () async {
      final container = ProviderContainer(
        overrides: [
          driveTogetherMembershipsProvider.overrideWith((ref) {
            return Stream.value([
              // New incoming invite (most recent)
              DriveTogetherMembership(
                session: makeSession(
                  id: 'session-new-invite',
                  createdAt: DateTime(2026, 10, 13, 12, 0),
                ),
                participant: makeParticipant(state: DriveTogetherParticipantState.invited),
              ),
              // Older joined session
              DriveTogetherMembership(
                session: makeSession(
                  id: 'session-old-joined',
                  createdAt: DateTime(2026, 10, 13, 10, 0),
                ),
                participant: makeParticipant(state: DriveTogetherParticipantState.joined),
              ),
            ]);
          }),
        ],
      );

      await container.read(driveTogetherMembershipsProvider.future);
      final active = container.read(activeDriveTogetherSessionProvider);
      // Active MUST NOT be the incoming invite! It MUST be the joined session!
      expect(active, isNotNull);
      expect(active!.session.id, equals('session-old-joined'));
      expect(active.participant.state, equals(DriveTogetherParticipantState.joined));
    });

    test('4 & 5. Stale left, finished, declined, or completed sessions do not count as active', () async {
      final container = ProviderContainer(
        overrides: [
          driveTogetherMembershipsProvider.overrideWith((ref) {
            return Stream.value([
              DriveTogetherMembership(
                session: makeSession(id: 's-left'),
                participant: makeParticipant(state: DriveTogetherParticipantState.left),
              ),
              DriveTogetherMembership(
                session: makeSession(id: 's-finished'),
                participant: makeParticipant(state: DriveTogetherParticipantState.finished),
              ),
              DriveTogetherMembership(
                session: makeSession(id: 's-declined'),
                participant: makeParticipant(state: DriveTogetherParticipantState.declined),
              ),
              DriveTogetherMembership(
                session: makeSession(id: 's-completed', status: DriveTogetherStatus.completed),
                participant: makeParticipant(state: DriveTogetherParticipantState.joined),
              ),
            ]);
          }),
        ],
      );

      await container.read(driveTogetherMembershipsProvider.future);
      final active = container.read(activeDriveTogetherSessionProvider);
      expect(active, isNull);
    });

    testWidgets('3 & 6. Client renders both incoming invite and existing open session so user can see and leave', (tester) async {
      final fakeRepo = FakeBackendDriveRepository();
      final memberships = [
        DriveTogetherMembership(
          session: makeSession(
            id: 'session-invite',
            createdAt: DateTime(2026, 10, 13, 12, 0),
          ),
          participant: makeParticipant(state: DriveTogetherParticipantState.invited),
        ),
        DriveTogetherMembership(
          session: makeSession(
            id: 'session-open',
            createdAt: DateTime(2026, 10, 13, 10, 0),
          ),
          participant: makeParticipant(state: DriveTogetherParticipantState.joined),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            driveTogetherRepositoryProvider.overrideWithValue(fakeRepo),
            driveTogetherMembershipsProvider.overrideWith((ref) => Stream.value(memberships)),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DriveTogetherPanel(friends: [friendAli]),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Invite card is rendered
      expect(find.text('DRIVE TOGETHER INVITE'), findsOneWidget);
      // AND open session card is rendered right below it!
      expect(find.textContaining('Lobby · joined'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);
    });

    testWidgets('7. Accept failure resets loading state and re-enables buttons', (tester) async {
      final fakeRepo = FakeBackendDriveRepository();
      fakeRepo.acceptError = const BackendException(
        message: 'Leave your other Drive Together session first.',
        statusCode: 409,
      );

      final membership = DriveTogetherMembership(
        session: makeSession(id: 'session-invite'),
        participant: makeParticipant(state: DriveTogetherParticipantState.invited),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            driveTogetherRepositoryProvider.overrideWithValue(fakeRepo),
            driveTogetherMembershipsProvider.overrideWith((ref) => Stream.value([membership])),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DriveTogetherPanel(friends: [friendAli]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final acceptBtn = find.widgetWithText(FilledButton, 'Accept');
      expect(acceptBtn, findsOneWidget);

      await tester.tap(acceptBtn);
      await tester.pumpAndSettle();

      expect(fakeRepo.acceptCalled, isTrue);
      // SnackBar shows message
      expect(find.text('Leave your other Drive Together session first.'), findsOneWidget);
      // Button is re-enabled and not stuck in loading
      expect(tester.widget<FilledButton>(acceptBtn).enabled, isTrue);
    });

    testWidgets('8. Decline success calls repository decline', (tester) async {
      final fakeRepo = FakeBackendDriveRepository();
      final membership = DriveTogetherMembership(
        session: makeSession(id: 'session-invite'),
        participant: makeParticipant(state: DriveTogetherParticipantState.invited),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            driveTogetherRepositoryProvider.overrideWithValue(fakeRepo),
            driveTogetherMembershipsProvider.overrideWith((ref) => Stream.value([membership])),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DriveTogetherPanel(friends: [friendAli]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final declineBtn = find.widgetWithText(TextButton, 'Decline');
      await tester.tap(declineBtn);
      await tester.pumpAndSettle();

      expect(fakeRepo.declineCalled, isTrue);
    });

    testWidgets('9 & 10. Friend Profile data refresh preserves shell and does NOT flash full-screen loading', (tester) async {
      final presenceStream = StreamController<List<FriendPresence>>.broadcast();

      final baseDetails = FriendProfileDetails(
        profile: friendAli,
        driverIndex: 88.0,
        totalTrips: 15,
        totalDistanceKm: 120.5,
        vehicle: 'BMW M3',
        vehicleEmoji: '🏎️',
        grade: 'A',
        isFriend: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendProfileDetailsProvider('ali-1').overrideWith((ref) async {
              ref.watch(friendPresenceProvider);
              return baseDetails;
            }),
            friendsProvider.overrideWith((ref) => Stream.value([friendAli])),
            friendPresenceProvider.overrideWith((ref) => presenceStream.stream),
          ],
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: Size(800, 1400)),
              child: FriendProfileScreen(
                friendUid: 'ali-1',
                initialFriend: friendAli,
              ),
            ),
          ),
        ),
      );

      // Initial pump: data is loading initially
      await tester.pump();
      await tester.pumpAndSettle();

      // Profile is visible
      expect(find.text('Ali'), findsOneWidget);
      expect(find.textContaining('BMW M3'), findsOneWidget);

      // Simulate a background presence update pulse
      presenceStream.add([
        FriendPresence(
          uid: 'ali-1',
          latitude: 31.5,
          longitude: 74.3,
          heading: 0,
          speedKmh: 45,
          updatedAt: DateTime.now(),
        ),
      ]);

      // Pump single frame while async future re-evaluates
      await tester.pump();

      // Profile must REMAIN rendered and NOT replaced with a circular loading indicator!
      expect(find.text('Ali'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.pumpAndSettle();
      expect(find.text('Ali'), findsOneWidget);
    });
  });
}

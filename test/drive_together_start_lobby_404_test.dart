import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/drive_together_panel.dart';

class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockUser extends Mock implements User {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockFirebaseAuth mockAuth;
  late MockUser mockUser;
  const currentUid = 'user-host-123';
  const testProjectId = 'triprank-46696';

  setUp(() {
    mockAuth = MockFirebaseAuth();
    mockUser = MockUser();
    when(() => mockAuth.currentUser).thenReturn(mockUser);
    when(() => mockUser.uid).thenReturn(currentUid);
    when(() => mockUser.getIdToken()).thenAnswer((_) async => 'fake-jwt-token');
  });

  group('Drive Together Start Lobby 404 & Lifecycle Suite (Tests 1–12)', () {
    // Test 1: Start Lobby calls correct backend operation ('driveTogether' with 'action': 'create')
    test('1. Start Lobby calls correct backend operation', () async {
      RequestOptions? capturedOptions;
      dynamic capturedData;

      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedOptions = options;
            capturedData = options.data;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'result': {
                    'id': 'sess-1',
                    'hostUserId': currentUid,
                    'status': 'lobby',
                    'participantIds': [currentUid, 'friend-abc'],
                    'allowLateJoin': true,
                  },
                },
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );
      final repo = DriveTogetherRepository(
        auth: mockAuth,
        backend: backend,
      );

      final session = await repo.createSession(['friend-abc']);

      expect(capturedOptions, isNotNull);
      expect(capturedOptions!.path, contains('drive-together'));
      expect(capturedData, isA<Map<String, dynamic>>());
      final innerData = (capturedData as Map<String, dynamic>)['data'];
      expect(innerData['action'], 'create');
      expect(innerData['friendIds'], ['friend-abc']);
      expect(session.id, 'sess-1');
      expect(session.status, DriveTogetherStatus.lobby);
    });

    // Test 2: Correct function/endpoint name
    test('2. Correct function/endpoint name', () async {
      String? requestUrl;

      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requestUrl = options.uri.toString();
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'result': {
                    'id': 'sess-2',
                    'hostUserId': currentUid,
                    'status': 'lobby',
                    'participantIds': [currentUid],
                  },
                },
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );

      await backend.call('driveTogether', {'action': 'ping'});

      expect(
        requestUrl,
        'https://triprank-backend.ahmadmuaaz292.workers.dev/drive-together',
      );

      // Also verify switchable Firebase Functions URL
      final fbBackend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
        target: BackendServiceTarget.firebaseFunctions,
      );
      expect(
        fbBackend.resolveUrl('driveTogether', testProjectId),
        'https://us-central1-triprank-46696.cloudfunctions.net/driveTogether',
      );
    });

    // Test 3: Correct Cloudflare Worker and Firebase project/region configuration
    test('3. Correct Cloudflare Worker and Firebase project/region configuration', () async {
      String? targetHost;
      String? targetPath;

      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            targetHost = options.uri.host;
            targetPath = options.uri.path;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'result': {'ok': true}},
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );

      await backend.call('driveTogether', {'action': 'test'});

      expect(targetHost, 'triprank-backend.ahmadmuaaz292.workers.dev');
      expect(targetPath, '/drive-together');

      // Check Firebase Functions fallback host & path
      final fbBackend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
        target: BackendServiceTarget.firebaseFunctions,
      );
      final fbUri = Uri.parse(fbBackend.resolveUrl('driveTogether', testProjectId));
      expect(fbUri.host, 'us-central1-triprank-46696.cloudfunctions.net');
      expect(fbUri.path, '/driveTogether');
    });

    // Test 4: Just Drive lobby creation succeeds
    test('4. Just Drive lobby creation succeeds', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final payload = (options.data as Map<String, dynamic>)['data'];
            expect(payload.containsKey('destination'), isFalse);
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'result': {
                    'id': 'sess-just-drive',
                    'hostUserId': currentUid,
                    'status': 'lobby',
                    'participantIds': [currentUid, 'friend-1'],
                    'allowLateJoin': true,
                    'destination': null,
                  },
                },
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );
      final repo = DriveTogetherRepository(auth: mockAuth, backend: backend);

      final session = await repo.createSession(['friend-1'], destination: null);

      expect(session.id, 'sess-just-drive');
      expect(session.destination, isNull);
      expect(session.status, DriveTogetherStatus.lobby);
    });

    // Test 5: Destination lobby creation succeeds
    test('5. Destination lobby creation succeeds', () async {
      const destination = DriveTogetherDestination(
        name: 'Gaddafi Stadium, Lahore',
        latitude: 31.5135,
        longitude: 74.3338,
        placeId: 'gs_lahore',
      );

      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final payload = (options.data as Map<String, dynamic>)['data'];
            expect(payload['destination'], isNotNull);
            expect(payload['destination']['name'], 'Gaddafi Stadium, Lahore');
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'result': {
                    'id': 'sess-dest',
                    'hostUserId': currentUid,
                    'status': 'lobby',
                    'participantIds': [currentUid, 'friend-1'],
                    'allowLateJoin': true,
                    'destination': destination.toMap(),
                  },
                },
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );
      final repo = DriveTogetherRepository(auth: mockAuth, backend: backend);

      final session = await repo.createSession(
        ['friend-1'],
        destination: destination,
      );

      expect(session.id, 'sess-dest');
      expect(session.destination, isNotNull);
      expect(session.destination!.name, 'Gaddafi Stadium, Lahore');
      expect(session.destination!.latitude, 31.5135);
      expect(session.destination!.longitude, 74.3338);
    });

    // Test 6: Host participant created
    test('6. Host participant created', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'result': {
                    'id': 'sess-host-check',
                    'hostUserId': currentUid,
                    'status': 'lobby',
                    'participantIds': [currentUid, 'friend-2'],
                    'allowLateJoin': true,
                  },
                },
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );
      final repo = DriveTogetherRepository(auth: mockAuth, backend: backend);

      final session = await repo.createSession(['friend-2']);

      expect(session.hostUserId, currentUid);
      expect(session.participantIds.contains(currentUid), isTrue);
      final hostParticipant = DriveTogetherParticipant(
        userId: currentUid,
        state: DriveTogetherParticipantState.joined,
      );
      expect(hostParticipant.isGroupActive, isTrue);
      expect(hostParticipant.userId, currentUid);
    });

    // Test 7: Invited friend participant created
    test('7. Invited friend participant created', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'result': {
                    'id': 'sess-friends-check',
                    'hostUserId': currentUid,
                    'status': 'lobby',
                    'participantIds': [currentUid, 'friend-alpha', 'friend-beta'],
                    'allowLateJoin': true,
                  },
                },
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );
      final repo = DriveTogetherRepository(auth: mockAuth, backend: backend);

      final session = await repo.createSession(['friend-alpha', 'friend-beta']);

      expect(session.participantIds, containsAll(['friend-alpha', 'friend-beta']));
      final invitedParticipant = DriveTogetherParticipant(
        userId: 'friend-alpha',
        state: DriveTogetherParticipantState.invited,
      );
      expect(invitedParticipant.state, DriveTogetherParticipantState.invited);
      final membership = DriveTogetherMembership(
        session: session,
        participant: invitedParticipant,
      );
      expect(membership.isIncomingInvite, isTrue);
    });

    // Test 8: Repeated Start Lobby tap does not duplicate session
    test('8. Repeated Start Lobby tap does not duplicate session', () async {
      var callCount = 0;
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            callCount++;
            await Future.delayed(const Duration(milliseconds: 50));
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'result': {
                    'id': 'sess-concurrency',
                    'hostUserId': currentUid,
                    'status': 'lobby',
                    'participantIds': [currentUid, 'friend-1'],
                  },
                },
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );
      final repo = DriveTogetherRepository(auth: mockAuth, backend: backend);

      final future1 = repo.createSession(['friend-1']);
      expect(
        () => repo.createSession(['friend-1']),
        throwsA(
          isA<BackendException>().having(
            (e) => e.code,
            'code',
            'already_creating',
          ),
        ),
      );

      final session = await future1;
      expect(session.id, 'sess-concurrency');
      expect(callCount, 1);
    });

    // Test 9: HTTP/backend 404 becomes clean user-facing error
    test('9. HTTP/backend 404 becomes clean user-facing error', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(
                  requestOptions: options,
                  statusCode: 404,
                  statusMessage: 'Not Found',
                ),
                type: DioExceptionType.badResponse,
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );
      final repo = DriveTogetherRepository(auth: mockAuth, backend: backend);

      try {
        await repo.createSession(['friend-1']);
        fail('Should throw');
      } on BackendException catch (e) {
        expect(e.statusCode, 404);
        expect(
          e.message,
          'Drive Together service is temporarily unavailable. Please try again shortly.',
        );
      }

      // Also verify userFriendlyErrorMessage translates raw 404 DioException cleanly
      final rawDio404 = DioException(
        requestOptions: RequestOptions(
          path: 'https://us-central1-triprank-46696.cloudfunctions.net/driveTogether',
        ),
        response: Response(
          requestOptions: RequestOptions(
            path: 'https://us-central1-triprank-46696.cloudfunctions.net/driveTogether',
          ),
          statusCode: 404,
        ),
        type: DioExceptionType.badResponse,
      );
      final message = userFriendlyErrorMessage(rawDio404);
      expect(
        message,
        'Drive Together service is temporarily unavailable. Please try again shortly.',
      );
    });

    // Test 10: Raw DioException is NEVER displayed
    test('10. Raw DioException is NEVER displayed', () {
      final samples = [
        DioException(
          requestOptions: RequestOptions(path: 'https://example.com/test'),
          message: 'DioException [bad response]: HTTP status code: 404',
          type: DioExceptionType.badResponse,
        ),
        'DioException [bad response]: HTTP status code: 404 https://developer.mozilla.org/en-US/docs/Web/HTTP/Status/404',
        'RequestOptions.validateStatus status code of 404',
        'SocketException: OS Error: Connection refused, errno = 61',
        'TimeoutException after 0:00:20.000000: timed out',
      ];

      for (final sample in samples) {
        final sanitized = userFriendlyErrorMessage(sample);
        expect(sanitized, isNot(contains('DioException')));
        expect(sanitized, isNot(contains('developer.mozilla.org')));
        expect(sanitized, isNot(contains('RequestOptions')));
        expect(sanitized, isNot(contains('validateStatus')));
        expect(sanitized, isNot(contains('SocketException')));
        expect(sanitized, isNot(contains('TimeoutException')));
        expect(sanitized, isNot(contains('errno =')));
        expect(sanitized.isNotEmpty, isTrue);
      }
    });

    // Test 11: Retry can succeed after temporary failure
    test('11. Retry can succeed after temporary failure', () async {
      var attempt = 0;
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            attempt++;
            if (attempt == 1) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(
                    requestOptions: options,
                    statusCode: 404,
                  ),
                  type: DioExceptionType.badResponse,
                ),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'result': {
                      'id': 'sess-retry-success',
                      'hostUserId': currentUid,
                      'status': 'lobby',
                      'participantIds': [currentUid, 'friend-retry'],
                    },
                  },
                ),
              );
            }
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );
      final repo = DriveTogetherRepository(auth: mockAuth, backend: backend);

      // Attempt 1 fails with 404
      await expectLater(
        repo.createSession(['friend-retry']),
        throwsA(
          isA<BackendException>().having((e) => e.statusCode, 'statusCode', 404),
        ),
      );

      // Concurrency lock was cleanly released in finally block
      // Attempt 2 succeeds
      final session = await repo.createSession(['friend-retry']);
      expect(session.id, 'sess-retry-success');
      expect(attempt, 2);
    });

    // Test 12: Existing Drive Together lifecycle still passes
    test('12. Existing Drive Together lifecycle still passes', () async {
      final performedActions = <String>[];
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final payload = (options.data as Map<String, dynamic>)['data'];
            performedActions.add(payload['action'] as String);
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'result': {
                    'ok': true,
                    'action': payload['action'],
                  },
                },
              ),
            );
          },
        ),
      );

      final backend = TrustedBackend(
        dio: dio,
        auth: mockAuth,
        projectId: testProjectId,
      );
      final repo = DriveTogetherRepository(auth: mockAuth, backend: backend);

      await repo.acceptInvite('sess-life');
      await repo.setReady('sess-life', true);
      await repo.startSession('sess-life');
      await repo.markDriving('sess-life', tripId: 'trip-123');
      await repo.markArrived('sess-life');
      await repo.leaveSession('sess-life');

      expect(performedActions, [
        'accept',
        'ready',
        'start',
        'driving',
        'arrived',
        'leave',
      ]);
    });
  });

  group('Drive Together UI Start Lobby button & Error Snackbars', () {
    testWidgets('Drive Together sheet renders clean button labels and handles double-tap', (tester) async {
      final friends = [
        const FriendProfile(
          uid: 'friend-1',
          displayName: 'Hamza',
          avatarId: 'img1',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => ElevatedButton(
                  onPressed: () => showDriveTogetherSheet(context, ref, friends),
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      // Check title and destination selector
      expect(find.text('Drive Together'), findsOneWidget);
      expect(find.text('Choose destination (Optional)'), findsOneWidget);
      expect(find.text('Just Drive'), findsOneWidget);

      // Start Lobby button disabled when no friend is selected
      final disabledButtonFinder = find.widgetWithText(FilledButton, 'Start Lobby');
      expect(disabledButtonFinder, findsOneWidget);
      final disabledButton = tester.widget<FilledButton>(disabledButtonFinder);
      expect(disabledButton.onPressed, isNull);

      // Select friend
      await tester.tap(find.text('Hamza'));
      await tester.pumpAndSettle();

      // Now button is enabled and shows 'Start Lobby (Just Drive)'
      final enabledButtonFinder = find.widgetWithText(FilledButton, 'Start Lobby (Just Drive)');
      expect(enabledButtonFinder, findsOneWidget);
      final enabledButton = tester.widget<FilledButton>(enabledButtonFinder);
      expect(enabledButton.onPressed, isNotNull);
    });
  });
}

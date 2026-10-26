import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';

class _FakeTrustedBackend extends Fake implements TrustedBackend {
  int callCount = 0;
  final Completer<Map<String, dynamic>> completer = Completer();

  @override
  Future<Map<String, dynamic>> call(
    String function,
    Map<String, dynamic> data,
  ) {
    callCount += 1;
    return completer.future;
  }
}

void main() {
  group('friendship commit stabilization', () {
    test(
      'invite acceptance remains successful when post-success refresh fails',
      () async {
        var mutationCount = 0;
        var refreshCount = 0;

        final connected = await runFriendshipMutation<bool>(
          mutation: () async {
            mutationCount += 1;
            return true;
          },
          refreshPresence: () async {
            refreshCount += 1;
            throw StateError('presence refresh failed');
          },
        );

        expect(connected, isTrue);
        expect(mutationCount, 1);
        expect(refreshCount, 1);
      },
    );

    test(
      'friend removal remains successful when post-success refresh fails',
      () async {
        var removed = false;

        await runFriendshipMutation<void>(
          mutation: () async {
            removed = true;
          },
          refreshPresence: () async {
            throw StateError('presence refresh failed');
          },
        );

        expect(removed, isTrue);
      },
    );

    test('a failed canonical friendship write still reports failure', () async {
      var refreshCalled = false;

      await expectLater(
        runFriendshipMutation<void>(
          mutation: () async => throw StateError('write denied'),
          refreshPresence: () async {
            refreshCalled = true;
          },
        ),
        throwsA(isA<StateError>()),
      );
      expect(refreshCalled, isFalse);
    });
  });

  test(
    'rapid duplicate Drive Together mutation produces one backend request',
    () async {
      final backend = _FakeTrustedBackend();
      final repository = DriveTogetherRepository(backend: backend);

      final first = repository.startSession('session-1');
      final second = repository.startSession('session-1');

      expect(backend.callCount, 1);
      backend.completer.complete({'ok': true});
      await Future.wait([first, second]);
      expect(backend.callCount, 1);
    },
  );

  test('raw Firestore contention is never shown to the user', () {
    final message = userFriendlyErrorMessage(
      Exception(
        'Firestore transaction commit failed (409): '
        '{"error":{"status":"ABORTED","message":"Too much contention"}}',
      ),
    );

    expect(message, 'Drive Together is busy updating. Please try again.');
    expect(message, isNot(contains('{"error"')));
  });

  test('raw FirebaseException SDK text is never shown to the user', () {
    // The exact shape reported from the live app: pasting an invite link
    // into the friend-search field tripped a raw cloud_firestore SDK
    // parsing error, which leaked straight to the UI before this fix.
    final message = userFriendlyErrorMessage(
      FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unknown',
        message:
            'An error occurred while parsing query arguments, this is '
            'most likely an error with this SDK.',
      ),
    );

    expect(message, 'Something went wrong. Please try again.');
    expect(message, isNot(contains('cloud_firestore')));
    expect(message, isNot(contains('SDK')));
    expect(message, isNot(contains('parsing query arguments')));
  });
}

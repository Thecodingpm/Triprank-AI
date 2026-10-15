import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';

void main() {
  test('recording with a location publishes presence', () async {
    final calls = <String>[];
    final lifecycle = FriendPresenceLifecycleController(
      publish:
          ({
            required latitude,
            required longitude,
            required heading,
            required speedKmh,
          }) async {
            calls.add('publish:$latitude,$longitude,$heading,$speedKmh');
          },
      clear: () async => calls.add('clear'),
    );

    lifecycle.update(
      isActivelyRecording: true,
      latitude: 31.5,
      longitude: 74.3,
      heading: 90,
      speedKmh: 42,
    );
    await lifecycle.drain();

    expect(calls, ['publish:31.5,74.3,90.0,42.0']);
    expect(lifecycle.hasPublishedPresence, isTrue);
  });

  test('normal recording to saving transition clears after publish', () async {
    final calls = <String>[];
    final lifecycle = FriendPresenceLifecycleController(
      publish:
          ({
            required latitude,
            required longitude,
            required heading,
            required speedKmh,
          }) async {
            calls.add('publish');
          },
      clear: () async => calls.add('clear'),
    );

    lifecycle.update(
      isActivelyRecording: true,
      latitude: 31.5,
      longitude: 74.3,
      heading: 90,
      speedKmh: 42,
    );
    lifecycle.update(isActivelyRecording: false);
    await lifecycle.drain();

    expect(calls, ['publish', 'clear']);
    expect(lifecycle.hasPublishedPresence, isFalse);
  });

  test('saving to idle does not repeat cleanup or publish', () async {
    var publishCount = 0;
    var clearCount = 0;
    final lifecycle = FriendPresenceLifecycleController(
      publish:
          ({
            required latitude,
            required longitude,
            required heading,
            required speedKmh,
          }) async {
            publishCount++;
          },
      clear: () async => clearCount++,
    );

    lifecycle.update(
      isActivelyRecording: true,
      latitude: 31.5,
      longitude: 74.3,
      heading: 90,
      speedKmh: 42,
    );
    lifecycle.update(isActivelyRecording: false); // saving
    lifecycle.update(isActivelyRecording: false); // idle
    await lifecycle.drain();

    expect(publishCount, 1);
    expect(clearCount, 1);
  });

  test('idle without a published presence does nothing', () async {
    var publishCount = 0;
    var clearCount = 0;
    final lifecycle = FriendPresenceLifecycleController(
      publish:
          ({
            required latitude,
            required longitude,
            required heading,
            required speedKmh,
          }) async {
            publishCount++;
          },
      clear: () async => clearCount++,
    );

    lifecycle.update(isActivelyRecording: false);
    await lifecycle.drain();

    expect(publishCount, 0);
    expect(clearCount, 0);
  });
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:trip_pulse_ai/ui/premium_screen/enroad_paywall_view.dart';

class _Videos extends VideoPlayerPlatform {
  final streams = <int, StreamController<VideoEvent>>{};
  final playing = <int>{};
  int next = 0;
  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = next++;
    streams[id] = StreamController<VideoEvent>();
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int id) => streams[id]!.stream;
  void ready(int id) => streams[id]!.add(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(seconds: 20),
      size: const Size(1080, 1920),
    ),
  );
  @override
  Future<void> play(int id) async {
    playing.add(id);
  }

  @override
  Future<void> pause(int id) async {
    playing.remove(id);
  }

  @override
  Future<void> setLooping(int id, bool value) async {}
  @override
  Future<void> setVolume(int id, double value) async {}
  @override
  Future<void> setPlaybackSpeed(int id, double value) async {}
  @override
  Future<Duration> getPosition(int id) async => Duration.zero;
  @override
  Future<void> dispose(int id) async {
    playing.remove(id);
    await streams[id]?.close();
  }

  @override
  Widget buildView(int id) => SizedBox(key: ValueKey('native-video-$id'));
}

void main() {
  testWidgets(
    'slow native initialization plays only the visible video and resumes after backgrounding',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final previous = VideoPlayerPlatform.instance;
      final videos = _Videos();
      VideoPlayerPlatform.instance = videos;
      addTearDown(() => VideoPlayerPlatform.instance = previous);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: EnroadPaywallView(
              allowDismiss: false,
              onClose: () => fail('Hard paywall must not dismiss'),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump(const Duration(seconds: 2));
      expect(find.byIcon(Icons.close_rounded), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(EnroadPaywallView), findsOneWidget);
      videos.ready(0);
      videos.ready(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(videos.playing, {0});
      final carousel = find.byType(PageView);
      await tester.drag(carousel, const Offset(-700, 0));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      // The second feature uses the dashboard video.
      expect(videos.playing, {1});
      await tester.drag(carousel, const Offset(-700, 0));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(videos.playing, {0});
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(videos.playing, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(videos.playing, {0});
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      expect(videos.playing, isEmpty);
    },
  );
}

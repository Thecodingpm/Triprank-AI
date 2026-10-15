import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/ui/onboarding/sample_drive_preview.dart';
import 'package:trip_pulse_ai/ui/onboarding/sample_route.dart';

// An offline fixture tests rendering and timing without live network dependency.
class _FixtureTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      const AssetImage('assets/images/onboarding_car.jpg');
}

void main() {
  testWidgets(
    'map route finishes and replay restarts; reduced motion stays still',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: SampleDrivePreview(tileProvider: _FixtureTiles()),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/images/onboarding_car.jpg'),
          tester.element(find.byType(Scaffold)),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      expect(find.text('SAMPLE TRIP'), findsOneWidget);
      expect(find.text('Loading map…'), findsNothing);
      final layer = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(layer.polylines.last.points.last, sampleRoute.last);
      await tester.tap(find.byTooltip('Replay route'));
      await tester.pump(const Duration(milliseconds: 500));
      final replay = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(replay.polylines.last.points.last, isNot(sampleRoute.last));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: SampleDrivePreview(tileProvider: _FixtureTiles()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'preloaded map survives visibility changes and equivalent route rebuilds',
    (tester) async {
      final tiles = _FixtureTiles();
      Widget screen(bool active) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: Visibility(
              visible: active,
              maintainState: true,
              child: SampleDrivePreview(
                active: active,
                tileProvider: tiles,
                route: List.of(sampleRoute),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(screen(false));
      final preview = find.byType(SampleDrivePreview, skipOffstage: false);
      final originalState = tester.state(preview);
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/images/onboarding_car.jpg'),
          tester.element(find.byType(Scaffold)),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      await tester.pumpWidget(screen(true));
      expect(identical(tester.state(preview), originalState), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Loading map…'), findsNothing);
      expect(
        tester
            .widget<PolylineLayer>(find.byType(PolylineLayer))
            .polylines
            .last
            .points
            .last,
        sampleRoute.last,
      );
      // An equal list must not restart the route animation or reload the map.
      await tester.pumpWidget(screen(true));
      await tester.pump();
      expect(
        tester
            .widget<PolylineLayer>(find.byType(PolylineLayer))
            .polylines
            .last
            .points
            .last,
        sampleRoute.last,
      );
      await tester.pumpWidget(screen(false));
      await tester.pumpWidget(screen(true));
      expect(identical(tester.state(preview), originalState), isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

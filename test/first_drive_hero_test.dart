import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';
import 'package:trip_pulse_ai/ui/dashboard/first_drive_hero.dart';

// Set FIRST_DRIVE_SCREENSHOT_DIR to also write a PNG of each layout.
final _screenshotDir = Platform.environment['FIRST_DRIVE_SCREENSHOT_DIR'];

Future<void> _loadRealFont() async {
  const path = '/System/Library/Fonts/SFNS.ttf';
  if (_screenshotDir == null || !File(path).existsSync()) return;
  final loader = FontLoader('Hero')
    ..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
  await loader.load();
}

Widget _app({
  required SocialLocationState location,
  required Future<void> Function() onStart,
  required GlobalKey boundary,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      socialLocationProvider.overrideWith((ref) => Stream.value(location)),
    ],
    child: MaterialApp(
      theme: ThemeData.dark().copyWith(
        textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Hero'),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Hero'),
          child: child!,
        ),
      ),
      home: RepaintBoundary(
        key: boundary,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: FirstDriveHero(
            header: const SizedBox(height: 60, child: Text('HEADER')),
            startKey: const ValueKey('start'),
            onStartTrip: onStart,
          ),
        ),
      ),
    ),
  );
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  if (_screenshotDir == null) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(
      '$_screenshotDir/$name.png',
    ).writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_loadRealFont);

  testWidgets(
    'first-drive hero shows the call to action and wires its button',
    (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      var started = 0;
      final boundary = GlobalKey();

      await tester.pumpWidget(
        _app(
          location: const SocialLocationState(SocialLocationStatus.locating),
          onStart: () async => started++,
          boundary: boundary,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('every drive'), findsOneWidget);
      expect(find.text('Slide to start your first drive'), findsOneWidget);
      expect(find.text('Locating you…'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capture(tester, boundary, 'first_drive_locating');

      expect(find.textContaining('demo drive'), findsNothing);
      final handle = find.byIcon(Icons.keyboard_double_arrow_right_rounded);

      // A tap or a short slide must not start a drive, and springs back.
      await tester.tap(handle);
      await tester.drag(handle, const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(started, 0);
      expect(find.text('Slide to start your first drive'), findsOneWidget);

      // Sliding all the way starts it.
      await tester.drag(handle, const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(started, 1);
      expect(handle, findsOneWidget, reason: 'resets once the action returns');

      // Screen readers activate it as a plain button.
      final semantics = tester.ensureSemantics();
      tester
          .getSemantics(find.byKey(const ValueKey('start')))
          .owner!
          .performAction(
            tester.getSemantics(find.byKey(const ValueKey('start'))).id,
            SemanticsAction.tap,
          );
      await tester.pumpAndSettle();
      expect(started, 2);
      semantics.dispose();
    },
  );

  testWidgets('no overflow on a small phone with large accessibility text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375 * 2, 600 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final boundary = GlobalKey();

    await tester.pumpWidget(
      _app(
        location: const SocialLocationState(
          SocialLocationStatus.permissionDenied,
        ),
        onStart: () async {},
        boundary: boundary,
        textScale: 1.6,
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.text('Slide to start your first drive'), findsOneWidget);
    await _capture(tester, boundary, 'first_drive_small_large_text');
  });
}

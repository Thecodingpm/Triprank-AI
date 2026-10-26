import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/ui/widgets/slide_to_confirm.dart';

Future<void> _pump(WidgetTester tester, Future<void> Function() onConfirm) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 340,
            child: SlideToConfirm(label: 'Slide', onConfirm: onConfirm),
          ),
        ),
      ),
    ),
  );
}

final _handle = find.byIcon(Icons.keyboard_double_arrow_right_rounded);

void main() {
  testWidgets('handle stays under the finger while dragging', (tester) async {
    await _pump(tester, () async {});
    final start = tester.getCenter(_handle);

    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(10, 0));
    await gesture.moveBy(const Offset(90, 0));
    await tester.pump();
    expect(tester.getCenter(_handle).dx, closeTo(start.dx + 100, 1));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a short slide springs back without confirming', (tester) async {
    var confirmed = 0;
    await _pump(tester, () async => confirmed++);
    final start = tester.getCenter(_handle);

    await tester.drag(_handle, const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(confirmed, 0);
    expect(tester.getCenter(_handle).dx, closeTo(start.dx, 0.5));
  });

  testWidgets('a full slide confirms, then resets if still on screen', (
    tester,
  ) async {
    var confirmed = 0;
    await _pump(tester, () async => confirmed++);
    final start = tester.getCenter(_handle);

    await tester.drag(_handle, const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(confirmed, 1);
    expect(tester.getCenter(_handle).dx, closeTo(start.dx, 0.5));
  });
}

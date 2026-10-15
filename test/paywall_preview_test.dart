import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/ui/paywall_preview/paywall_preview_screen.dart';

void main() {
  testWidgets('preview switches layouts and lifetime without buying', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PaywallPreviewScreen()));
    expect(find.text('1 / 3 · Compact tabs'), findsOneWidget);
    await tester.tap(find.text('Lifetime'));
    await tester.pumpAndSettle();
    expect(find.text('One-time payment. No subscription.'), findsOneWidget);
    await tester.tap(find.text('Unlock lifetime access'));
    await tester.pump();
    expect(find.text('Preview only — no purchase was made.'), findsOneWidget);
    await tester.tap(find.byTooltip('Next design'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3 · Plan cards'), findsOneWidget);
    await tester.tap(find.byTooltip('Next design'));
    await tester.pumpAndSettle();
    expect(find.text('3 / 3 · Feature comparison'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

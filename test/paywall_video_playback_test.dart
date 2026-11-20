import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/ui/premium_screen/enroad_paywall_view.dart';

void main() {
  testWidgets('paywall is honest, dismiss-safe, and exposes both plans', (
    tester,
  ) async {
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
    await tester.pump();

    expect(find.byIcon(Icons.close_rounded), findsNothing);
    // No offerings loaded: the second plan falls back to monthly.
    expect(find.text('Yearly Plan'), findsOneWidget);
    expect(find.text('Monthly Plan'), findsOneWidget);
    expect(find.textContaining('Cancel anytime'), findsWidgets);
    expect(find.textContaining('spots left'), findsNothing);
    expect(find.text('10K+'), findsNothing);
    expect(find.text('4.8'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(EnroadPaywallView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

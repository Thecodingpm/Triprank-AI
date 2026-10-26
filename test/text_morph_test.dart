import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/ui/widgets/text_morph.dart';

const _words = ['count.', 'safer.', 'smoother.'];

Widget _morph({bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: const Scaffold(
      body: TextMorph(words: _words, style: TextStyle(fontSize: 40)),
    ),
  ),
);

String _shownWord(WidgetTester tester) {
  // The settled word is the last Row of single characters.
  final row = tester.widgetList<Row>(find.byType(Row)).last;
  return row.children
      .map(
        (c) => (tester
            .widget<Text>(
              find.descendant(
                of: find.byWidget(c),
                matching: find.byType(Text),
              ),
            )
            .data!),
      )
      .join();
}

void main() {
  testWidgets('shows the first word, then cycles and wraps around', (
    tester,
  ) async {
    await tester.pumpWidget(_morph());
    expect(_shownWord(tester), 'count.');

    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    expect(_shownWord(tester), 'safer.');
    expect(find.text('count.'), findsNothing, reason: 'old word is removed');

    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    expect(_shownWord(tester), 'count.');
  });

  testWidgets('reduced motion keeps the first word still', (tester) async {
    await tester.pumpWidget(_morph(reduceMotion: true));
    await tester.pump(const Duration(seconds: 10));
    expect(_shownWord(tester), 'count.');
    expect(tester.hasRunningAnimations, isFalse);
  });
}

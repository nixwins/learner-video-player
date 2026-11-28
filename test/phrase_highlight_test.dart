import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/features/subtitles/presentation/clickable_words.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('no phrase highlight when phrases set is empty', (tester) async {
    await tester.pumpWidget(_wrap(
      ClickableWords(
        text: 'I know the government',
        style: const TextStyle(color: Colors.white),
        onWordTap: (_) {},
        highlightedPhrases: const {},
        onPhraseTap: (_) {},
      ),
    ));
    expect(find.byType(ClickableWords), findsOneWidget);
  });

  testWidgets('frequent phrase is rendered as one tappable group', (
    tester,
  ) async {
    String? tapped;
    await tester.pumpWidget(_wrap(
      ClickableWords(
        text: 'I know the government',
        style: const TextStyle(color: Colors.white),
        onWordTap: (_) {},
        highlightedPhrases: const {'know the'},
        onPhraseTap: (p) => tapped = p,
      ),
    ));
    // Find the phrase container and tap it
    final phraseFinder = find.text('know the');
    expect(phraseFinder, findsOneWidget);
    await tester.tap(phraseFinder);
    expect(tapped, 'know the');
  });
}

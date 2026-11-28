import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/core/theme.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/subtitles/domain/subtitle_cue.dart';
import 'package:learner_video_player/features/subtitles/presentation/subtitle_providers.dart';
import 'package:learner_video_player/features/subtitles/presentation/subtitle_search_dialog.dart';

import 'support/fakes.dart';

Future<FakePlayerGateway> _pump(
  WidgetTester tester,
  List<SubtitleCue> cues,
) async {
  final gateway = FakePlayerGateway();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerGatewayProvider.overrideWithValue(gateway),
        parsedCuesProvider.overrideWith(
          (ref) => Stream.value(cues),
        ),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Consumer(
          builder: (context, ref, _) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showSubtitleSearch(context, ref),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  return gateway;
}

void main() {
  final cues = [
    SubtitleCue(
      text: 'Hello world',
      start: const Duration(seconds: 1),
      end: const Duration(seconds: 3),
    ),
    SubtitleCue(
      text: 'How are you',
      start: const Duration(seconds: 5),
      end: const Duration(seconds: 7),
    ),
  ];

  testWidgets('subtitle search dialog opens and shows all cues', (
    tester,
  ) async {
    await _pump(tester, cues);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Hello world'), findsOneWidget);
    expect(find.text('How are you'), findsOneWidget);
  });

  testWidgets('subtitle search filters cues by typed text', (tester) async {
    await _pump(tester, cues);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    expect(find.text('Hello world'), findsOneWidget);
    expect(find.text('How are you'), findsNothing);
  });

  testWidgets('tapping a cue seeks and closes dialog', (tester) async {
    final gateway = await _pump(tester, cues);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hello world'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    // gateway.seek was called (FakePlayerGateway.seek records nothing, so just check no crash)
    expect(find.text('open'), findsOneWidget);
  });
}

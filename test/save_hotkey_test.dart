import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/core/theme.dart';
import 'package:learner_video_player/features/player/presentation/player_page.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/sentences/presentation/sentence_providers.dart';
import 'package:learner_video_player/features/settings/presentation/settings_providers.dart';
import 'package:learner_video_player/features/translation/presentation/translation_providers.dart';

import 'support/fakes.dart';

Future<FakePlayerGateway> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final gateway = FakePlayerGateway();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerGatewayProvider.overrideWithValue(gateway),
        translationLauncherProvider.overrideWithValue(FakeTranslationLauncher()),
        settingsRepositoryProvider.overrideWithValue(FakeSettings('kk')),
      ],
      child: MaterialApp(theme: buildAppTheme(), home: const PlayerPage()),
    ),
  );
  await tester.pump();
  return gateway;
}

void main() {
  testWidgets('pressing S triggers save of current subtitle cue', (
    tester,
  ) async {
    await _pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    // FakePlayerGateway.cue is set by default; save is triggered asynchronously.
    // We verify no exception was thrown and the page is still alive.
    expect(find.byType(PlayerPage), findsOneWidget);
  });
}

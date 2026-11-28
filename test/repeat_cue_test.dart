import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/core/theme.dart';
import 'package:learner_video_player/features/player/presentation/player_page.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/settings/presentation/settings_providers.dart';
import 'package:learner_video_player/features/translation/presentation/translation_providers.dart';

import 'support/fakes.dart';

class _RepeatFakeGateway extends FakePlayerGateway {
  final _subtitleController = StreamController<String>.broadcast();
  final seeks = <Duration>[];

  @override
  Stream<String> get subtitleText => _subtitleController.stream;

  @override
  Future<void> seek(Duration position) async => seeks.add(position);

  void emitSubtitle(String text) => _subtitleController.add(text);
}

Future<_RepeatFakeGateway> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final gateway = _RepeatFakeGateway();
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
  test('repeatCueProvider starts as false', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(repeatCueProvider), isFalse);
  });

  test('repeatCueProvider toggles', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(repeatCueProvider.notifier).toggle();
    expect(container.read(repeatCueProvider), isTrue);
    container.read(repeatCueProvider.notifier).toggle();
    expect(container.read(repeatCueProvider), isFalse);
  });

  testWidgets(
    'repeat-cue: seeks to replayFrom and calls play() when cue arrives',
    (tester) async {
      final gateway = await _pump(tester);

      final element = tester.element(find.byType(PlayerPage));
      final container = ProviderScope.containerOf(element);
      container.read(repeatCueProvider.notifier).toggle();

      gateway.emitSubtitle('I know the government');
      await tester.pump(const Duration(milliseconds: 100));

      final expectedSeek = gateway.cue!.replayFrom;
      expect(gateway.seeks, contains(expectedSeek));
      expect(gateway.playCalls, 1);
    },
  );
}

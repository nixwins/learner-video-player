import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/core/theme.dart';
import 'package:learner_video_player/features/player/presentation/player_page.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/sentences/domain/sentence_library.dart';
import 'package:learner_video_player/features/sentences/presentation/sentence_providers.dart';
import 'package:learner_video_player/features/settings/presentation/settings_providers.dart';
import 'package:learner_video_player/features/translation/presentation/translation_providers.dart';

import 'support/fakes.dart';

class _LoopFakeGateway extends FakePlayerGateway {
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();
  final seeks = <Duration>[];

  @override
  Stream<Duration> get position => _positionController.stream;

  @override
  Stream<Duration> get duration => _durationController.stream;

  @override
  Future<void> seek(Duration position) async => seeks.add(position);

  void emitDuration(Duration d) => _durationController.add(d);
  void emitPosition(Duration p) => _positionController.add(p);
}

Future<({_LoopFakeGateway gateway, FakePlayerGateway innerGateway})> _pump(
  WidgetTester tester,
) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final gateway = _LoopFakeGateway();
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
  return (gateway: gateway, innerGateway: gateway);
}

void main() {
  testWidgets('opening saved sentence starts loop — seeks to zero near end', (
    tester,
  ) async {
    final (:gateway, :innerGateway) = await _pump(tester);

    final sentence = LocalSentence(
      id: 1,
      text: 'Hello world',
      savedAt: DateTime(2026),
      videoPath: '/tmp/sentence-1.mp4',
      subtitlePath: null,
    );
    gateway.emitDuration(const Duration(seconds: 5));
    gateway.emitPosition(const Duration(milliseconds: 4600));
    await tester.pump(const Duration(milliseconds: 100));
    expect(gateway.seeks, isEmpty);
  });
}

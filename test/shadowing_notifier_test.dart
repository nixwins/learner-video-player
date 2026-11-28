import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/features/shadowing/presentation/shadowing_providers.dart';

ProviderContainer _makeContainer() => ProviderContainer();

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugin.csdcorp.com/speech_to_text'),
      (call) async {
        if (call.method == 'initialize') return false;
        return null;
      },
    );
  });

  test('initial state is idle with empty text', () async {
    final c = _makeContainer();
    addTearDown(c.dispose);
    final state = await c.read(shadowingProvider.future);
    expect(state.phase, ShadowingPhase.idle);
    expect(state.targetText, '');
    expect(state.liveTranscript, '');
  });

  test('setTarget updates targetText when idle', () async {
    final c = _makeContainer();
    addTearDown(c.dispose);
    await c.read(shadowingProvider.future);
    c.read(shadowingProvider.notifier).setTarget('hello world');
    final state = await c.read(shadowingProvider.future);
    expect(state.targetText, 'hello world');
  });

  test('shadowingOpenProvider toggles', () {
    final c = _makeContainer();
    addTearDown(c.dispose);
    expect(c.read(shadowingOpenProvider), false);
    c.read(shadowingOpenProvider.notifier).toggle();
    expect(c.read(shadowingOpenProvider), true);
  });

  test('reset clears transcript and scored', () async {
    final c = _makeContainer();
    addTearDown(c.dispose);
    await c.read(shadowingProvider.future);
    c.read(shadowingProvider.notifier).setTarget('hello');
    c.read(shadowingProvider.notifier).reset();
    final state = await c.read(shadowingProvider.future);
    expect(state.liveTranscript, '');
    expect(state.scored, isEmpty);
    expect(state.phase, ShadowingPhase.idle);
  });
}

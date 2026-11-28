import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';

void main() {
  test('autoPauseProvider starts as false', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(autoPauseProvider), isFalse);
  });

  test('autoPauseProvider toggles', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(autoPauseProvider.notifier).toggle();
    expect(container.read(autoPauseProvider), isTrue);
    container.read(autoPauseProvider.notifier).toggle();
    expect(container.read(autoPauseProvider), isFalse);
  });
}

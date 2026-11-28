import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';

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
}

import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/features/shadowing/domain/accuracy_scorer.dart';

void main() {
  group('scoreAccuracy', () {
    test('perfect match returns all matched', () {
      final scored = scoreAccuracy('hello world', 'hello world');
      expect(scored.map((w) => w.matched), [true, true]);
      expect(accuracyScore(scored), 1.0);
    });

    test('missing word returns unmatched', () {
      final scored = scoreAccuracy('hello', 'hello world');
      final matched = scored.where((w) => w.matched).length;
      expect(matched, 1);
      expect(accuracyScore(scored), 0.5);
    });

    test('extra words in transcript do not inflate score', () {
      final scored = scoreAccuracy('hello world extra stuff', 'hello world');
      expect(accuracyScore(scored), 1.0);
    });

    test('case and punctuation are ignored', () {
      final scored = scoreAccuracy("Hello, World!", 'hello world');
      expect(scored.map((w) => w.matched), [true, true]);
    });

    test('empty transcript gives zero accuracy', () {
      final scored = scoreAccuracy('', 'hello world');
      expect(accuracyScore(scored), 0.0);
    });

    test('empty target gives 1.0', () {
      final scored = scoreAccuracy('hello', '');
      expect(accuracyScore(scored), 1.0);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/features/subtitles/data/srt_parser.dart';
import 'package:learner_video_player/features/subtitles/domain/subtitle_cue.dart';

void main() {
  test('parseSrt parses basic SRT into cues', () {
    const srt = '''
1
00:00:01,500 --> 00:00:03,000
Hello world

2
00:00:04,000 --> 00:00:06,500
This is a subtitle
''';
    final cues = parseSrt(srt);
    expect(cues.length, 2);
    expect(cues[0].text, 'Hello world');
    expect(cues[0].start, const Duration(seconds: 1, milliseconds: 500));
    expect(cues[0].end, const Duration(seconds: 3));
    expect(cues[1].text, 'This is a subtitle');
    expect(cues[1].start, const Duration(seconds: 4));
    expect(cues[1].end, const Duration(seconds: 6, milliseconds: 500));
  });

  test('parseSrt strips HTML markup from cue text', () {
    const srt = '''
1
00:00:01,000 --> 00:00:02,000
<i>Italicized text</i>
''';
    final cues = parseSrt(srt);
    expect(cues[0].text, 'Italicized text');
  });

  test('parseSrt handles multi-line cues', () {
    const srt = '''
1
00:00:01,000 --> 00:00:03,000
Line one
Line two
''';
    final cues = parseSrt(srt);
    expect(cues[0].text, 'Line one Line two');
  });

  test('parseSrt returns empty list for empty input', () {
    expect(parseSrt(''), isEmpty);
  });
}

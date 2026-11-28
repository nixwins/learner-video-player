import 'package:learner_video_player/features/subtitles/domain/subtitle_cue.dart';

List<SubtitleCue> parseSrt(String content) {
  final blocks = content.trim().split(RegExp(r'\r?\n\s*\r?\n'));
  final cues = <SubtitleCue>[];
  for (final block in blocks) {
    final lines = block.trim().split(RegExp(r'\r?\n'));
    if (lines.length < 2) continue;
    final timeIndex = lines.indexWhere((l) => l.contains('-->'));
    if (timeIndex < 0) continue;
    final parts = lines[timeIndex].split('-->');
    if (parts.length != 2) continue;
    final start = _parseTime(parts[0].trim());
    final end = _parseTime(parts[1].trim());
    if (start == null || end == null) continue;
    final text = lines.sublist(timeIndex + 1).join('\n').trim();
    if (text.isEmpty) continue;
    cues.add(SubtitleCue.fromRaw(text, start: start, end: end));
  }
  return cues;
}

Duration? _parseTime(String s) {
  final m = RegExp(r'(\d+):(\d+):(\d+)[,.](\d+)').firstMatch(s);
  if (m == null) return null;
  final ms = m.group(4)!.padRight(3, '0').substring(0, 3);
  return Duration(
    hours: int.parse(m.group(1)!),
    minutes: int.parse(m.group(2)!),
    seconds: int.parse(m.group(3)!),
    milliseconds: int.parse(ms),
  );
}

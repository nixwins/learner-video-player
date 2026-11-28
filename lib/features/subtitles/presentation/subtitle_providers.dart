import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/subtitles/data/srt_parser.dart';
import 'package:learner_video_player/features/subtitles/domain/subtitle_cue.dart';

/// All cues from the currently loaded subtitle file.
/// Empty when no external subtitle is loaded or the file cannot be read.
final parsedCuesProvider = StreamProvider<List<SubtitleCue>>((ref) async* {
  yield const [];
  await for (final path in ref.watch(playerGatewayProvider).subtitleFilePath) {
    if (path == null) {
      yield const [];
      continue;
    }
    try {
      final content = await File(path).readAsString();
      yield parseSrt(content);
    } catch (_) {
      yield const [];
    }
  }
});

/// Bigrams and trigrams (2–3 consecutive words) that appear 3 or more times
/// across all cues of the currently loaded subtitle file.
/// Keys are lowercase, words joined by a single space.
final frequentPhrasesProvider = Provider<Set<String>>((ref) {
  final cues = ref.watch(parsedCuesProvider).value ?? const [];
  if (cues.isEmpty) return const {};

  final counts = <String, int>{};
  for (final cue in cues) {
    final words = RegExp(r"[\p{L}\p{M}]+(?:[''][\p{L}\p{M}]+)*", unicode: true)
        .allMatches(cue.text)
        .map((m) => m.group(0)!.toLowerCase())
        .toList();
    for (var i = 0; i < words.length; i++) {
      if (i + 1 < words.length) {
        final bi = '${words[i]} ${words[i + 1]}';
        counts[bi] = (counts[bi] ?? 0) + 1;
      }
      if (i + 2 < words.length) {
        final tri = '${words[i]} ${words[i + 1]} ${words[i + 2]}';
        counts[tri] = (counts[tri] ?? 0) + 1;
      }
    }
  }
  return counts.entries
      .where((e) => e.value >= 3)
      .map((e) => e.key)
      .toSet();
});

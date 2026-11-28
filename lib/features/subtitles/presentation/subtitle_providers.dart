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

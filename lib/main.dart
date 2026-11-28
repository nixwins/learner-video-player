import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learner_video_player/app.dart';
import 'package:learner_video_player/features/player/data/media_kit_player_gateway.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/sentences/data/ffmpeg_clip_cutter.dart';
import 'package:learner_video_player/features/sentences/data/freqapp_api.dart';
import 'package:learner_video_player/features/sentences/data/sqlite_sentence_library.dart';
import 'package:learner_video_player/features/sentences/presentation/sentence_providers.dart';
import 'package:learner_video_player/features/settings/data/prefs_settings_repository.dart';
import 'package:learner_video_player/features/settings/presentation/settings_providers.dart';
import 'package:learner_video_player/features/translation/data/webview_translation_launcher.dart';
import 'package:learner_video_player/features/translation/presentation/translation_providers.dart';
import 'package:learner_video_player/features/youtube/data/ytdlp_video_resolver.dart';
import 'package:learner_video_player/features/youtube/presentation/youtube_providers.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  sqfliteFfiInit();
  final library = await SqliteSentenceLibrary.open(
    await _libraryDirectory(),
    databaseFactoryFfi,
  );

  runApp(
    ProviderScope(
      overrides: [
        playerGatewayProvider.overrideWith((ref) {
          final gateway = MediaKitPlayerGateway();
          ref.onDispose(gateway.dispose);
          return gateway;
        }),
        translationLauncherProvider.overrideWithValue(
          WebviewTranslationLauncher(),
        ),
        videoResolverProvider.overrideWithValue(YtDlpVideoResolver()),
        sentenceRepositoryProvider.overrideWithValue(FreqAppApi()),
        sentenceLibraryProvider.overrideWithValue(library),
        clipCutterProvider.overrideWithValue(FfmpegClipCutter()),
        settingsRepositoryProvider.overrideWithValue(
          PrefsSettingsRepository(prefs),
        ),
      ],
      child: const LearnerVideoPlayerApp(),
    ),
  );
}

Future<Directory> _libraryDirectory() async {
  final home = Platform.environment['HOME'] ?? '';
  final newDir = Directory('$home/Movies/LearnerVideoPlayer');
  final oldDir = await getApplicationSupportDirectory().then(
    (d) => Directory('${d.path}/sentences'),
  );
  if (oldDir.existsSync() &&
      (!newDir.existsSync() || newDir.listSync().isEmpty)) {
    await newDir.create(recursive: true);
    await for (final entity in oldDir.list()) {
      if (entity is File) {
        await entity.copy(
          '${newDir.path}${Platform.pathSeparator}${entity.path.split(Platform.pathSeparator).last}',
        );
      }
    }
    await oldDir.delete(recursive: true);
  }
  return newDir;
}

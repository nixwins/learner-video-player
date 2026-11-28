import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/settings/presentation/settings_providers.dart';
import 'package:learner_video_player/features/subtitles/presentation/clickable_subtitle.dart';
import 'package:learner_video_player/features/subtitles/presentation/subtitle_providers.dart';
import 'package:learner_video_player/features/translation/presentation/translation_providers.dart';

class SubtitleOverlay extends ConsumerWidget {
  const SubtitleOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(translationLauncherProvider).current;
    final phrases = ref.watch(frequentPhrasesProvider);
    return ValueListenableBuilder<Uri?>(
      valueListenable: current,
      builder: (context, uri, _) => ClickableSubtitle(
        text: ref.watch(subtitleTextProvider).value ?? '',
        highlightedWord: uri?.queryParameters['text'],
        highlightedPhrases: phrases,
        onPhraseTap: (phrase) => _lookUp(ref, phrase),
        onWordTap: (word) => _lookUp(ref, word),
      ),
    );
  }

  Future<void> _lookUp(WidgetRef ref, String text) async {
    final gateway = ref.read(playerGatewayProvider);
    final cue = await gateway.currentSubtitleCue();
    ref.read(selectedCueProvider.notifier).select(cue);
    await gateway.pause();
    await ref.read(translateTextProvider)(
      text,
      targetLanguageCode: ref.read(nativeLanguageProvider).code,
    );
  }
}

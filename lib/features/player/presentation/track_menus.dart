import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learner_video_player/core/choice.dart';
import 'package:learner_video_player/core/widgets/option_menu_button.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';

/// Audio track picker; hidden when the video has fewer than two tracks.
class AudioTrackMenu extends ConsumerWidget {
  const AudioTrackMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracks = ref.watch(audioTracksProvider).value ?? const [];
    if (tracks.length < 2) return const SizedBox.shrink();
    return OptionMenuButton(
      icon: Icons.music_note_rounded,
      tooltip: 'Audio track',
      options: tracks,
      selectedId: ref.watch(selectedAudioIdProvider).value,
      onSelected: ref.read(playerGatewayProvider).selectAudio,
    );
  }
}

const _offId = '__off__';
const _loadFileId = '__load_file__';

/// Subtitle picker: off, embedded/external tracks, and "load file…".
class SubtitleMenu extends ConsumerWidget {
  const SubtitleMenu({super.key, required this.onLoadFile});

  final VoidCallback onLoadFile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracks = ref.watch(subtitleTracksProvider).value ?? const [];
    return OptionMenuButton(
      icon: Icons.closed_caption_rounded,
      tooltip: 'Subtitles',
      options: [
        const Choice(id: _offId, label: 'Off'),
        ...tracks,
        const Choice(id: _loadFileId, label: 'Load file…'),
      ],
      selectedId: ref.watch(selectedSubtitleIdProvider).value ?? _offId,
      onSelected: (id) {
        if (id == _loadFileId) {
          onLoadFile();
        } else {
          ref
              .read(playerGatewayProvider)
              .selectSubtitle(id == _offId ? null : id);
        }
      },
    );
  }
}

const _speedPresets = [0.50, 0.60, 0.75, 0.85, 1.00, 1.25, 1.50];

String _speedLabel(double speed) {
  if ((speed - 1.0).abs() < 0.005) return '1×';
  return '${speed.toStringAsFixed(2)}×';
}

class SpeedMenu extends ConsumerWidget {
  const SpeedMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(speedProvider).value ?? 1.0;
    return PopupMenuButton<double>(
      tooltip: 'Playback speed',
      onSelected: ref.read(playerGatewayProvider).setSpeed,
      itemBuilder: (_) => [
        for (final preset in _speedPresets)
          CheckedPopupMenuItem<double>(
            value: preset,
            checked: (preset - current).abs() < 0.01,
            child: Text('${preset.toStringAsFixed(2)}×'),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Text(
          _speedLabel(current),
          style: const TextStyle(fontSize: 13, color: Colors.white70),
        ),
      ),
    );
  }
}

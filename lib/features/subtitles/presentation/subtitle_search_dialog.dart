import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learner_video_player/core/duration_format.dart';
import 'package:learner_video_player/core/theme.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/subtitles/domain/subtitle_cue.dart';
import 'package:learner_video_player/features/subtitles/presentation/subtitle_providers.dart';

Future<void> showSubtitleSearch(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _SubtitleSearchDialog(),
  );
}

class _SubtitleSearchDialog extends ConsumerStatefulWidget {
  const _SubtitleSearchDialog();

  @override
  ConsumerState<_SubtitleSearchDialog> createState() =>
      _SubtitleSearchDialogState();
}

class _SubtitleSearchDialogState extends ConsumerState<_SubtitleSearchDialog> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allCues = ref.watch(parsedCuesProvider).value ?? const [];
    final filtered = _query.isEmpty
        ? allCues
        : allCues
              .where(
                (c) => c.text.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList();

    return Dialog(
      backgroundColor: AppColors.surfaceHigh,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 500),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: _controller,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search subtitles…',
                  prefixIcon: Icon(Icons.search_rounded),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('No matches'))
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, i) =>
                          _CueTile(cue: filtered[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CueTile extends ConsumerWidget {
  const _CueTile({required this.cue});

  final SubtitleCue cue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timestamp = cue.start != null ? formatDuration(cue.start!) : '';
    return ListTile(
      dense: true,
      leading: Text(
        timestamp,
        style: const TextStyle(fontSize: 11, color: Colors.white54),
      ),
      title: Text(cue.text, style: const TextStyle(fontSize: 14)),
      onTap: () async {
        Navigator.of(context).pop();
        if (cue.start != null) {
          await ref.read(playerGatewayProvider).seek(cue.start!);
        }
      },
    );
  }
}

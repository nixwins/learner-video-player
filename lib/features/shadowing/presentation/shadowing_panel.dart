import 'dart:io';

import 'package:camera_macos/camera_macos.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';
import 'package:learner_video_player/core/theme.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/shadowing/domain/accuracy_scorer.dart';
import 'package:learner_video_player/features/shadowing/presentation/shadowing_providers.dart';

enum _RecordState { idle, recording, hasRecording }

class ShadowingPanel extends ConsumerStatefulWidget {
  const ShadowingPanel({super.key, required this.onClose});
  final VoidCallback onClose;

  @override
  ConsumerState<ShadowingPanel> createState() => _ShadowingPanelState();
}

class _ShadowingPanelState extends ConsumerState<ShadowingPanel> {
  List<CameraMacOSDevice> _cameras = [];
  String? _selectedDeviceId;
  CameraMacOSController? _cameraController;

  _RecordState _recordState = _RecordState.idle;
  String? _recordingPath;
  Player? _replayPlayer;
  VideoController? _replayVideoController;
  bool _replayPlaying = false;

  static const _permChannel = MethodChannel('dev.learner.permissions');

  @override
  void initState() {
    super.initState();
    _requestPermissionsThenInit();
  }

  Future<void> _requestPermissionsThenInit() async {
    try {
      await _permChannel.invokeMethod<void>('requestAll');
    } catch (_) {}
    await ref.read(shadowingProvider.notifier).initStt();
    await _loadCameras();
  }

  Future<void> _loadCameras() async {
    try {
      final devices = await CameraMacOS.instance.listDevices(
        deviceType: CameraMacOSDeviceType.video,
      );
      if (!mounted) return;
      setState(() {
        _cameras = devices;
        _selectedDeviceId = devices.isNotEmpty ? devices.first.deviceId : null;
      });
    } catch (_) {}
  }

  void _onCameraInitialized(CameraMacOSController controller) {
    if (!mounted) return;
    setState(() => _cameraController = controller);
  }

  Widget _onCameraDestroyed() {
    if (mounted) setState(() => _cameraController = null);
    return const ColoredBox(color: Colors.black, child: SizedBox.expand());
  }

  Future<void> _startRecording() async {
    if (_cameraController == null) return;
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/shadowing_${DateTime.now().millisecondsSinceEpoch}.mp4';
    await _cameraController!.recordVideo(enableAudio: true, url: path);
    if (!mounted) return;
    setState(() {
      _recordState = _RecordState.recording;
      _recordingPath = path;
    });

    // Also start STT while recording
    final notifier = ref.read(shadowingProvider.notifier);
    ref.read(playerGatewayProvider).pause();
    notifier.reset();
    await notifier.startListening();
  }

  Future<void> _stopRecording() async {
    if (_cameraController == null) return;
    await _cameraController!.stopRecording();

    // Stop STT
    await ref.read(shadowingProvider.notifier).stopListening();
    ref.read(playerGatewayProvider).play();

    if (!mounted) return;
    setState(() => _recordState = _RecordState.hasRecording);

    // Prepare replay player
    if (_recordingPath != null && File(_recordingPath!).existsSync()) {
      _disposeReplayPlayer();
      final player = Player();
      final controller = VideoController(player);
      await player.open(Media(_recordingPath!), play: false);
      player.stream.playing.listen((playing) {
        if (mounted) setState(() => _replayPlaying = playing);
      });
      if (mounted) {
        setState(() {
          _replayPlayer = player;
          _replayVideoController = controller;
        });
      }
    }
  }

  Future<void> _toggleReplay() async {
    if (_replayPlayer == null) return;
    if (_replayPlaying) {
      await _replayPlayer!.pause();
    } else {
      // Seek to start if at end
      final pos = _replayPlayer!.state.position;
      final dur = _replayPlayer!.state.duration;
      if (dur > Duration.zero && pos >= dur - const Duration(milliseconds: 200)) {
        await _replayPlayer!.seek(Duration.zero);
      }
      await _replayPlayer!.play();
    }
  }

  void _disposeReplayPlayer() {
    _replayPlayer?.dispose();
    _replayPlayer = null;
    _replayVideoController = null;
  }

  void _resetRecording() {
    _disposeReplayPlayer();
    if (_recordingPath != null) {
      File(_recordingPath!).deleteSync();
      _recordingPath = null;
    }
    setState(() {
      _recordState = _RecordState.idle;
      _replayPlaying = false;
    });
  }

  @override
  void dispose() {
    ref.read(shadowingProvider.notifier).cancelListening();
    _cameraController?.destroy();
    _disposeReplayPlayer();
    super.dispose();
  }

  void _openSystemSettings(String pref) {
    Process.run('open', ['x-apple.systempreferences:com.apple.preference.security?$pref']);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(shadowingProvider).value ?? const ShadowingState();
    final notifier = ref.read(shadowingProvider.notifier);
    final isListening = state.phase == ShadowingPhase.listening;
    final isRecording = _recordState == _RecordState.recording;
    final hasRecording = _recordState == _RecordState.hasRecording;

    return ColoredBox(
      color: AppColors.surface,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(children: [
                const Icon(Icons.record_voice_over_rounded, size: 18, color: AppColors.accentSoft),
                const SizedBox(width: 8),
                const Text('Shadowing', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const Spacer(),
                IconButton(icon: const Icon(Icons.close_rounded), onPressed: widget.onClose),
              ]),
            ),

            // Camera picker (shown when ≥2 cameras)
            if (_cameras.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<String>(
                  value: _selectedDeviceId,
                  isExpanded: true,
                  dropdownColor: AppColors.surface,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                  underline: const SizedBox(),
                  items: _cameras.map((d) => DropdownMenuItem(
                    value: d.deviceId,
                    child: Text(d.localizedName ?? d.deviceId, overflow: TextOverflow.ellipsis),
                  )).toList(),
                  onChanged: (id) {
                    if (id != null && id != _selectedDeviceId) {
                      setState(() {
                        _selectedDeviceId = id;
                        _cameraController = null;
                      });
                    }
                  },
                ),
              ),

            // Camera preview or replay
            if (hasRecording && _replayVideoController != null)
              _buildReplayView()
            else if (_selectedDeviceId != null)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CameraMacOSView(
                      key: ValueKey(_selectedDeviceId),
                      deviceId: _selectedDeviceId,
                      fit: BoxFit.cover,
                      cameraMode: CameraMacOSMode.video,
                      onCameraInizialized: _onCameraInitialized,
                      onCameraDestroyed: _onCameraDestroyed,
                      onCameraLoading: (_) => const ColoredBox(
                        color: Colors.black,
                        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                      ),
                    ),
                    if (isRecording)
                      Positioned(
                        top: 10, right: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.fiber_manual_record, color: Colors.white, size: 10),
                              SizedBox(width: 4),
                              Text('REC', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              )
            else
              Container(
                height: 110,
                color: Colors.black,
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Camera unavailable', style: TextStyle(color: Colors.white38, fontSize: 12)),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => _openSystemSettings('Privacy_Camera'),
                      icon: const Icon(Icons.settings_outlined, size: 14),
                      label: const Text('Allow in System Settings', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 12),

            // Target text
            if (state.targetText.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Say:', style: TextStyle(color: Colors.white38, fontSize: 11)),
                    const SizedBox(height: 4),
                    Text(
                      state.targetText,
                      style: const TextStyle(color: AppColors.accentSoft, fontSize: 15, height: 1.4),
                    ),
                  ],
                ),
              ),

            // Live transcript
            if (state.liveTranscript.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  state.liveTranscript,
                  style: const TextStyle(color: Colors.white54, fontSize: 14, fontStyle: FontStyle.italic),
                ),
              ),

            const SizedBox(height: 16),

            // Controls row: Record + Mic
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: hasRecording
                  ? _buildReplayControls()
                  : _buildRecordMicRow(isListening, isRecording, notifier),
            ),

            const SizedBox(height: 16),

            // Result / error
            if (state.phase == ShadowingPhase.result) ...[
              if (state.errorMessage != null) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(state.errorMessage!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: OutlinedButton.icon(
                    onPressed: () => _openSystemSettings('Privacy_SpeechRecognition'),
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: const Text('Open System Settings'),
                  ),
                ),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _ColoredWords(words: state.scored),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    Text(
                      '${(state.accuracy * 100).round()}%',
                      style: TextStyle(
                        color: state.accuracy >= 0.8
                            ? Colors.greenAccent
                            : state.accuracy >= 0.5
                                ? Colors.orange
                                : Colors.redAccent,
                        fontWeight: FontWeight.w700,
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      state.accuracy >= 0.8 ? 'Great!' : state.accuracy >= 0.5 ? 'Keep going' : 'Try again',
                      style: const TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OutlinedButton.icon(
                  onPressed: () async {
                    _resetRecording();
                    try { await _permChannel.invokeMethod<void>('requestAll'); } catch (_) {}
                    await notifier.reinitialize();
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Try again'),
                ),
              ),
            ],

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordMicRow(bool isListening, bool isRecording, ShadowingNotifier notifier) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Record button
        _CircleBtn(
          size: 56,
          color: isRecording ? Colors.red : Colors.red.withValues(alpha: 0.15),
          border: BorderSide(color: Colors.red.withValues(alpha: 0.6), width: 1.5),
          glow: isRecording ? Colors.red : null,
          onTap: isRecording ? _stopRecording : (_cameraController != null ? _startRecording : null),
          child: Icon(
            isRecording ? Icons.stop_rounded : Icons.videocam_rounded,
            color: isRecording ? Colors.white : Colors.red,
            size: 26,
          ),
        ),

        const SizedBox(width: 24),

        // Mic button (independent of recording)
        _CircleBtn(
          size: 68,
          color: isListening ? Colors.red : AppColors.accent,
          glow: isListening ? Colors.red : null,
          onTap: isListening
              ? () async {
                  await notifier.stopListening();
                  ref.read(playerGatewayProvider).play();
                }
              : () async {
                  ref.read(playerGatewayProvider).pause();
                  notifier.reset();
                  await notifier.startListening();
                },
          child: Icon(
            isListening ? Icons.stop_rounded : Icons.mic_rounded,
            color: Colors.white,
            size: 34,
          ),
        ),
      ],
    );
  }

  Widget _buildReplayControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Replay button
        _CircleBtn(
          size: 56,
          color: AppColors.accent.withValues(alpha: 0.15),
          border: BorderSide(color: AppColors.accent.withValues(alpha: 0.6), width: 1.5),
          glow: _replayPlaying ? AppColors.accent : null,
          onTap: _toggleReplay,
          child: Icon(
            _replayPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            color: AppColors.accentSoft,
            size: 30,
          ),
        ),

        const SizedBox(width: 24),

        // New recording button
        _CircleBtn(
          size: 56,
          color: Colors.white.withValues(alpha: 0.08),
          border: BorderSide(color: Colors.white.withValues(alpha: 0.2), width: 1.5),
          onTap: () {
            _resetRecording();
            ref.read(shadowingProvider.notifier).reset();
          },
          child: const Icon(Icons.refresh_rounded, color: Colors.white54, size: 26),
        ),
      ],
    );
  }

  Widget _buildReplayView() {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Video(controller: _replayVideoController!),
          if (!_replayPlaying)
            Center(
              child: Container(
                width: 56, height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.5),
                ),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 32),
              ),
            ),
        ],
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({
    required this.size,
    required this.color,
    required this.child,
    required this.onTap,
    this.border,
    this.glow,
  });

  final double size;
  final Color color;
  final Color? glow;
  final BorderSide? border;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size, height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: border != null ? Border.fromBorderSide(border!) : null,
          boxShadow: glow != null
              ? [BoxShadow(color: glow!.withValues(alpha: 0.4), blurRadius: 16, spreadRadius: 2)]
              : null,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _ColoredWords extends StatelessWidget {
  const _ColoredWords({required this.words});
  final List<ScoredWord> words;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: words.map((w) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: (w.matched ? Colors.green : Colors.red).withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          w.word,
          style: TextStyle(
            color: w.matched ? Colors.greenAccent : Colors.redAccent,
            fontSize: 15,
          ),
        ),
      )).toList(),
    );
  }
}

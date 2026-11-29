import 'dart:io';

import 'package:camera_macos/camera_macos.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learner_video_player/core/theme.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/shadowing/domain/accuracy_scorer.dart';
import 'package:learner_video_player/features/shadowing/presentation/shadowing_providers.dart';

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

  @override
  void dispose() {
    ref.read(shadowingProvider.notifier).cancelListening();
    _cameraController?.destroy();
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

            // Camera preview
            if (_selectedDeviceId != null)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: CameraMacOSView(
                  key: ValueKey(_selectedDeviceId),
                  deviceId: _selectedDeviceId,
                  fit: BoxFit.cover,
                  cameraMode: CameraMacOSMode.photo,
                  onCameraInizialized: _onCameraInitialized,
                  onCameraDestroyed: _onCameraDestroyed,
                  onCameraLoading: (_) => const ColoredBox(
                    color: Colors.black,
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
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

            const SizedBox(height: 16),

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

            const SizedBox(height: 20),

            // Mic button
            Center(
              child: GestureDetector(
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
                child: Container(
                  width: 68, height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isListening ? Colors.red : AppColors.accent,
                    boxShadow: isListening
                        ? [BoxShadow(color: Colors.red.withValues(alpha: 0.4), blurRadius: 16, spreadRadius: 2)]
                        : null,
                  ),
                  child: Icon(
                    isListening ? Icons.stop_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                isListening ? 'Listening… tap to stop' : 'Tap to speak',
                style: const TextStyle(color: Colors.white38, fontSize: 11),
              ),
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

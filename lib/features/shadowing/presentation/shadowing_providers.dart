import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:learner_video_player/features/shadowing/domain/accuracy_scorer.dart';

enum ShadowingPhase { idle, listening, result }

class ShadowingState {
  final ShadowingPhase phase;
  final String targetText;
  final String liveTranscript;
  final List<ScoredWord> scored;
  final double accuracy;
  final String? errorMessage;

  const ShadowingState({
    this.phase = ShadowingPhase.idle,
    this.targetText = '',
    this.liveTranscript = '',
    this.scored = const [],
    this.accuracy = 0.0,
    this.errorMessage,
  });

  ShadowingState copyWith({
    ShadowingPhase? phase,
    String? targetText,
    String? liveTranscript,
    List<ScoredWord>? scored,
    double? accuracy,
    String? errorMessage,
  }) => ShadowingState(
    phase: phase ?? this.phase,
    targetText: targetText ?? this.targetText,
    liveTranscript: liveTranscript ?? this.liveTranscript,
    scored: scored ?? this.scored,
    accuracy: accuracy ?? this.accuracy,
    errorMessage: errorMessage,
  );
}

class _ShadowingOpenNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void toggle() => state = !state;
  void close() => state = false;
  void set(bool value) => state = value;
}

final shadowingOpenProvider = NotifierProvider<_ShadowingOpenNotifier, bool>(
  _ShadowingOpenNotifier.new,
);

class ShadowingNotifier extends AsyncNotifier<ShadowingState> {
  SpeechToText _stt = SpeechToText();
  bool _sttReady = false;

  @override
  Future<ShadowingState> build() async {
    // STT is NOT initialized here — permissions may not be granted yet.
    // Call initStt() after permissions are confirmed.
    ref.onDispose(() => _stt.cancel());
    return const ShadowingState();
  }

  /// Called from the panel after OS permissions have been granted.
  Future<bool> initStt() async {
    // Always create a fresh instance to avoid stale state from prior calls.
    await _stt.cancel();
    _stt = SpeechToText();
    _sttReady = await _stt.initialize(
      onError: (_) {},
      debugLogging: false,
    );
    return _sttReady;
  }

  void setTarget(String text) {
    final current = state.value ?? const ShadowingState();
    if (current.phase == ShadowingPhase.idle ||
        current.phase == ShadowingPhase.result) {
      state = AsyncData(current.copyWith(
        targetText: text,
        phase: ShadowingPhase.idle,
        liveTranscript: '',
        scored: const [],
      ));
    }
  }

  Future<void> startListening() async {
    final current = state.value ?? const ShadowingState();
    if (!_sttReady) {
      state = AsyncData(current.copyWith(
        phase: ShadowingPhase.result,
        errorMessage: 'Microphone not available. Grant access in System Settings → Privacy → Microphone.',
      ));
      return;
    }
    state = AsyncData(current.copyWith(
      phase: ShadowingPhase.listening,
      liveTranscript: '',
      scored: const [],
      errorMessage: null,
    ));
    await _stt.listen(
      onResult: (result) {
        final transcript = result.recognizedWords;
        final scored = scoreAccuracy(transcript, current.targetText);
        final acc = accuracyScore(scored);
        state = AsyncData(
          (state.value ?? const ShadowingState()).copyWith(
            liveTranscript: transcript,
            scored: scored,
            accuracy: acc,
          ),
        );
      },
      localeId: 'en_US',
      listenMode: ListenMode.dictation,
    );
  }

  Future<void> stopListening() async {
    await _stt.stop();
    final current = state.value ?? const ShadowingState();
    state = AsyncData(current.copyWith(phase: ShadowingPhase.result));
  }

  void reset() {
    final current = state.value ?? const ShadowingState();
    state = AsyncData(current.copyWith(
      phase: ShadowingPhase.idle,
      liveTranscript: '',
      scored: const [],
      accuracy: 0.0,
      errorMessage: null,
    ));
  }

  Future<void> cancelListening() async {
    if (state.value?.phase == ShadowingPhase.listening) {
      await _stt.cancel();
      final current = state.value ?? const ShadowingState();
      state = AsyncData(current.copyWith(phase: ShadowingPhase.idle));
    }
  }

  Future<void> reinitialize() async {
    final ready = await initStt();
    final current = state.value ?? const ShadowingState();
    if (!ready) {
      state = AsyncData(current.copyWith(
        phase: ShadowingPhase.result,
        errorMessage: 'Microphone not available. Grant access in System Settings → Privacy → Microphone.',
      ));
    } else {
      state = AsyncData(current.copyWith(
        phase: ShadowingPhase.idle,
        liveTranscript: '',
        scored: const [],
        accuracy: 0.0,
        errorMessage: null,
      ));
    }
  }
}

final shadowingProvider = AsyncNotifierProvider<ShadowingNotifier, ShadowingState>(
  ShadowingNotifier.new,
);

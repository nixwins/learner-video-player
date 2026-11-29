import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  static const _stt = MethodChannel('dev.learner.stt');
  static const _sttEvents = EventChannel('dev.learner.stt/events');

  bool _sttReady = false;
  StreamSubscription<dynamic>? _eventSub;

  @override
  Future<ShadowingState> build() async {
    ref.onDispose(() {
      _eventSub?.cancel();
      _stt.invokeMethod('cancelListening').catchError((_) {});
    });
    return const ShadowingState();
  }

  Future<bool> initStt() async {
    try {
      _sttReady = await _stt.invokeMethod<bool>('initialize') ?? false;
    } catch (_) {
      _sttReady = false;
    }
    return _sttReady;
  }

  void setTarget(String text) {
    final current = state.value ?? const ShadowingState();
    if (current.phase == ShadowingPhase.idle || current.phase == ShadowingPhase.result) {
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
        errorMessage: 'Speech recognition unavailable. Grant access in System Settings → Privacy → Microphone & Speech Recognition, then tap Try again.',
      ));
      return;
    }

    state = AsyncData(current.copyWith(
      phase: ShadowingPhase.listening,
      liveTranscript: '',
      scored: const [],
      errorMessage: null,
    ));

    await _eventSub?.cancel();
    _eventSub = _sttEvents.receiveBroadcastStream().listen(
      (event) {
        final map = Map<String, dynamic>.from(event as Map);
        if (map.containsKey('error')) {
          final cur = state.value ?? const ShadowingState();
          state = AsyncData(cur.copyWith(
            phase: ShadowingPhase.result,
            errorMessage: map['error'] as String?,
          ));
          return;
        }
        final transcript = (map['transcript'] as String?) ?? '';
        final isFinal = (map['isFinal'] as bool?) ?? false;
        final cur = state.value ?? const ShadowingState();
        final scored = scoreAccuracy(transcript, cur.targetText);
        final acc = accuracyScore(scored);
        state = AsyncData(cur.copyWith(
          liveTranscript: transcript,
          scored: scored,
          accuracy: acc,
          phase: isFinal ? ShadowingPhase.result : ShadowingPhase.listening,
        ));
      },
      onError: (e) {
        final cur = state.value ?? const ShadowingState();
        state = AsyncData(cur.copyWith(
          phase: ShadowingPhase.result,
          errorMessage: e.toString(),
        ));
      },
    );

    try {
      await _stt.invokeMethod('startListening', {'locale': 'en-US'});
    } on PlatformException catch (e) {
      await _eventSub?.cancel();
      state = AsyncData((state.value ?? const ShadowingState()).copyWith(
        phase: ShadowingPhase.result,
        errorMessage: e.message,
      ));
    }
  }

  Future<void> stopListening() async {
    await _stt.invokeMethod('stopListening').catchError((_) {});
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
    await _stt.invokeMethod('cancelListening').catchError((_) {});
    await _eventSub?.cancel();
    final current = state.value ?? const ShadowingState();
    if (current.phase == ShadowingPhase.listening) {
      state = AsyncData(current.copyWith(phase: ShadowingPhase.idle));
    }
  }

  Future<void> reinitialize() async {
    final ready = await initStt();
    final current = state.value ?? const ShadowingState();
    if (!ready) {
      state = AsyncData(current.copyWith(
        phase: ShadowingPhase.result,
        errorMessage: 'Speech recognition unavailable. Grant access in System Settings → Privacy → Microphone & Speech Recognition.',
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

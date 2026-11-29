# Shadowing Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a shadowing panel (split screen) where the user records themselves repeating a subtitle line; Apple's on-device Speech Recognition transcribes in real time and the app shows word-level accuracy with color highlighting — zero extra installation required.

**Architecture:** A `ShadowingPanel` occupies the existing right-panel slot (same mechanism as `TranslationPanel` and `SavedSentencesPanel`). Transcription uses the `speech_to_text` Flutter package which wraps macOS `SFSpeechRecognizer` — no model download, no Homebrew dependency, works offline on macOS 13+ (this device is macOS 25.5). A `ShadowingNotifier` state machine (idle → listening → result) drives the UI. `AccuracyScorer` does word-level LCS diff between live transcript and the subtitle target.

**Tech Stack:** Flutter macOS, Riverpod 3.x, `speech_to_text ^6.6.2` (real-time Apple Speech Recognition), `camera ^0.12.2` (camera preview), `dart:io`

## Global Constraints

- Flutter macOS only — no mobile paths
- No sandbox (`com.apple.security.app-sandbox = false`) — entitlement keys NOT needed; only Info.plist privacy strings
- **No Homebrew dependencies added** — app is fully standalone, no extra install steps
- `speech_to_text ^6.6.2` for transcription (wraps `SFSpeechRecognizer`, on-device on macOS 13+)
- `camera ^0.12.2` for camera preview
- Accuracy scoring: word-level LCS, normalized (lowercase, strip `[^a-z0-9 ]`), `double accuracy = matched / max(target.length, 1)`
- ShadowingPanel width: same `translationPanelWidthProvider` as TranslationPanel (shared resize handle)
- Right-panel priority: TranslationPanel > ShadowingPanel > SavedSentencesPanel
- `AppColors.accentSoft`, `AppColors.surface`, `AppColors.accent` — no new colors
- All new tests in `test/` with `flutter_test` and `flutter_riverpod`
- Info.plist must have `NSMicrophoneUsageDescription`, `NSCameraUsageDescription`, `NSSpeechRecognitionUsageDescription`
- No changes to `packaging/homebrew/learner-video-player.rb` (no new formula deps)

---

## File Map

**Create:**
- `lib/features/shadowing/domain/accuracy_scorer.dart` — pure word-diff logic
- `lib/features/shadowing/presentation/shadowing_providers.dart` — `shadowingOpenProvider`, `ShadowingNotifier`, `shadowingProvider`
- `lib/features/shadowing/presentation/shadowing_panel.dart` — right-panel UI
- `test/accuracy_scorer_test.dart`
- `test/shadowing_notifier_test.dart`

**Modify:**
- `pubspec.yaml` — add `speech_to_text`, `camera`
- `macos/Runner/Info.plist` — add mic, camera, speech descriptions
- `lib/features/player/presentation/player_page.dart` — shadowing panel slot, R hotkey, subtitle→target listener
- `lib/features/player/presentation/player_controls.dart` — shadowing toggle button

---

### Task 1: Packages, permissions, accuracy scorer

**Files:**
- Modify: `pubspec.yaml`
- Modify: `macos/Runner/Info.plist`
- Create: `lib/features/shadowing/domain/accuracy_scorer.dart`
- Create: `test/accuracy_scorer_test.dart`

**Interfaces:**
- Produces:
  ```dart
  // lib/features/shadowing/domain/accuracy_scorer.dart
  class ScoredWord {
    final String word;
    final bool matched;
    const ScoredWord(this.word, {required this.matched});
  }
  /// Returns scored words from [target] given what was said in [transcript].
  List<ScoredWord> scoreAccuracy(String transcript, String target);
  /// 0.0–1.0 fraction of target words matched.
  double accuracyScore(List<ScoredWord> scored);
  ```

- [ ] **Step 1: Add packages to pubspec.yaml**

  Under `dependencies:` after `path_provider`:
  ```yaml
      speech_to_text: ^6.6.2
      camera: ^0.12.2
  ```
  Run:
  ```bash
  flutter pub get
  ```
  Expected: resolves `speech_to_text 6.6.2`, `camera 0.12.2`, no errors.

- [ ] **Step 2: Add privacy strings to Info.plist**

  Edit `macos/Runner/Info.plist`. Before the closing `</dict>` add:
  ```xml
  	<key>NSMicrophoneUsageDescription</key>
  	<string>Shadowing mode records your voice to compare with subtitle text.</string>
  	<key>NSCameraUsageDescription</key>
  	<string>Shadowing mode shows your camera so you can monitor your speaking.</string>
  	<key>NSSpeechRecognitionUsageDescription</key>
  	<string>Shadowing mode uses Apple Speech Recognition to transcribe what you say.</string>
  ```

- [ ] **Step 3: Write failing accuracy scorer test**

  Create `test/accuracy_scorer_test.dart`:
  ```dart
  import 'package:flutter_test/flutter_test.dart';
  import 'package:learner_video_player/features/shadowing/domain/accuracy_scorer.dart';

  void main() {
    group('scoreAccuracy', () {
      test('perfect match returns all matched', () {
        final scored = scoreAccuracy('hello world', 'hello world');
        expect(scored.map((w) => w.matched), [true, true]);
        expect(accuracyScore(scored), 1.0);
      });

      test('missing word returns unmatched', () {
        final scored = scoreAccuracy('hello', 'hello world');
        final matched = scored.where((w) => w.matched).length;
        expect(matched, 1);
        expect(accuracyScore(scored), 0.5);
      });

      test('extra words in transcript do not inflate score', () {
        final scored = scoreAccuracy('hello world extra stuff', 'hello world');
        expect(accuracyScore(scored), 1.0);
      });

      test('case and punctuation are ignored', () {
        final scored = scoreAccuracy("Hello, World!", 'hello world');
        expect(scored.map((w) => w.matched), [true, true]);
      });

      test('empty transcript gives zero accuracy', () {
        final scored = scoreAccuracy('', 'hello world');
        expect(accuracyScore(scored), 0.0);
      });

      test('empty target gives 1.0', () {
        final scored = scoreAccuracy('hello', '');
        expect(accuracyScore(scored), 1.0);
      });
    });
  }
  ```

  Run: `flutter test test/accuracy_scorer_test.dart`
  Expected: FAIL — file not found.

- [ ] **Step 4: Implement accuracy scorer**

  Create `lib/features/shadowing/domain/accuracy_scorer.dart`:
  ```dart
  class ScoredWord {
    final String word;
    final bool matched;
    const ScoredWord(this.word, {required this.matched});
  }

  List<ScoredWord> scoreAccuracy(String transcript, String target) {
    final targetWords = _normalize(target);
    final transcriptWords = _normalize(transcript);
    if (targetWords.isEmpty) return const [];
    final matched = _lcsMatched(transcriptWords, targetWords);
    return List.generate(
      targetWords.length,
      (i) => ScoredWord(targetWords[i], matched: matched[i]),
    );
  }

  double accuracyScore(List<ScoredWord> scored) {
    if (scored.isEmpty) return 1.0;
    return scored.where((w) => w.matched).length / scored.length;
  }

  List<String> _normalize(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();

  List<bool> _lcsMatched(List<String> a, List<String> b) {
    final m = a.length, n = b.length;
    final dp = List.generate(m + 1, (_) => List.filled(n + 1, 0));
    for (var i = 1; i <= m; i++) {
      for (var j = 1; j <= n; j++) {
        dp[i][j] = a[i - 1] == b[j - 1]
            ? dp[i - 1][j - 1] + 1
            : (dp[i - 1][j] > dp[i][j - 1] ? dp[i - 1][j] : dp[i][j - 1]);
      }
    }
    final result = List.filled(n, false);
    var i = m, j = n;
    while (i > 0 && j > 0) {
      if (a[i - 1] == b[j - 1]) { result[j - 1] = true; i--; j--; }
      else if (dp[i - 1][j] > dp[i][j - 1]) { i--; }
      else { j--; }
    }
    return result;
  }
  ```

- [ ] **Step 5: Run tests**

  Run: `flutter test test/accuracy_scorer_test.dart`
  Expected: `+6: All tests passed!`

- [ ] **Step 6: Commit**

  ```bash
  git add pubspec.yaml pubspec.lock macos/Runner/Info.plist \
    lib/features/shadowing/domain/accuracy_scorer.dart \
    test/accuracy_scorer_test.dart
  git commit -m "feat: accuracy scorer + mic/camera/speech permissions"
  ```

---

### Task 2: ShadowingNotifier — state machine with real-time speech recognition

**Files:**
- Create: `lib/features/shadowing/presentation/shadowing_providers.dart`
- Create: `test/shadowing_notifier_test.dart`

**Interfaces:**
- Consumes (Task 1):
  ```dart
  List<ScoredWord> scoreAccuracy(String transcript, String target);
  double accuracyScore(List<ScoredWord> scored);
  class ScoredWord { final String word; final bool matched; }
  ```
- Produces:
  ```dart
  enum ShadowingPhase { idle, listening, result }

  class ShadowingState {
    final ShadowingPhase phase;
    final String targetText;      // current subtitle to shadow
    final String liveTranscript;  // updated in real time while listening
    final List<ScoredWord> scored;
    final double accuracy;
    final String? errorMessage;
    const ShadowingState({...defaults to idle/empty...});
    ShadowingState copyWith({...});
  }

  class ShadowingNotifier extends AsyncNotifier<ShadowingState> {
    void setTarget(String text);
    Future<void> startListening();
    Future<void> stopListening();
    void reset();
  }

  final shadowingOpenProvider = NotifierProvider<_ShadowingOpenNotifier, bool>(...);
  final shadowingProvider = AsyncNotifierProvider<ShadowingNotifier, ShadowingState>(...);
  ```

- [ ] **Step 1: Write failing tests**

  Create `test/shadowing_notifier_test.dart`:
  ```dart
  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:learner_video_player/features/shadowing/presentation/shadowing_providers.dart';

  ProviderContainer _makeContainer() => ProviderContainer();

  void main() {
    test('initial state is idle with empty text', () async {
      final c = _makeContainer();
      addTearDown(c.dispose);
      final state = await c.read(shadowingProvider.future);
      expect(state.phase, ShadowingPhase.idle);
      expect(state.targetText, '');
      expect(state.liveTranscript, '');
    });

    test('setTarget updates targetText when idle', () async {
      final c = _makeContainer();
      addTearDown(c.dispose);
      await c.read(shadowingProvider.future);
      c.read(shadowingProvider.notifier).setTarget('hello world');
      final state = await c.read(shadowingProvider.future);
      expect(state.targetText, 'hello world');
    });

    test('shadowingOpenProvider toggles', () {
      final c = _makeContainer();
      addTearDown(c.dispose);
      expect(c.read(shadowingOpenProvider), false);
      c.read(shadowingOpenProvider.notifier).toggle();
      expect(c.read(shadowingOpenProvider), true);
    });

    test('reset clears transcript and scored', () async {
      final c = _makeContainer();
      addTearDown(c.dispose);
      await c.read(shadowingProvider.future);
      c.read(shadowingProvider.notifier).setTarget('hello');
      c.read(shadowingProvider.notifier).reset();
      final state = await c.read(shadowingProvider.future);
      expect(state.liveTranscript, '');
      expect(state.scored, isEmpty);
      expect(state.phase, ShadowingPhase.idle);
    });
  }
  ```

  Run: `flutter test test/shadowing_notifier_test.dart`
  Expected: FAIL — class not found.

- [ ] **Step 2: Implement shadowing_providers.dart**

  Create `lib/features/shadowing/presentation/shadowing_providers.dart`:
  ```dart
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
  }

  final shadowingOpenProvider = NotifierProvider<_ShadowingOpenNotifier, bool>(
    _ShadowingOpenNotifier.new,
  );

  class ShadowingNotifier extends AsyncNotifier<ShadowingState> {
    final _stt = SpeechToText();
    bool _sttReady = false;

    @override
    Future<ShadowingState> build() async {
      _sttReady = await _stt.initialize(onError: (_) {});
      return const ShadowingState();
    }

    void setTarget(String text) {
      final current = state.valueOrNull ?? const ShadowingState();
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
      final current = state.valueOrNull ?? const ShadowingState();
      if (!_sttReady) {
        state = AsyncData(current.copyWith(
          phase: ShadowingPhase.result,
          errorMessage:
              'Speech recognition unavailable. Check System Preferences → Privacy → Speech Recognition.',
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
            (state.valueOrNull ?? const ShadowingState()).copyWith(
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
      final current = state.valueOrNull ?? const ShadowingState();
      state = AsyncData(current.copyWith(phase: ShadowingPhase.result));
    }

    void reset() {
      final current = state.valueOrNull ?? const ShadowingState();
      state = AsyncData(current.copyWith(
        phase: ShadowingPhase.idle,
        liveTranscript: '',
        scored: const [],
        accuracy: 0.0,
        errorMessage: null,
      ));
    }
  }

  final shadowingProvider = AsyncNotifierProvider<ShadowingNotifier, ShadowingState>(
    ShadowingNotifier.new,
  );
  ```

- [ ] **Step 3: Run tests**

  Run: `flutter test test/shadowing_notifier_test.dart`
  Expected: `+4: All tests passed!`

- [ ] **Step 4: Commit**

  ```bash
  git add lib/features/shadowing/presentation/shadowing_providers.dart \
    test/shadowing_notifier_test.dart
  git commit -m "feat: ShadowingNotifier with real-time Apple Speech Recognition"
  ```

---

### Task 3: ShadowingPanel UI

**Files:**
- Create: `lib/features/shadowing/presentation/shadowing_panel.dart`

**Interfaces:**
- Consumes (Task 2):
  ```dart
  shadowingProvider       // AsyncNotifierProvider<ShadowingNotifier, ShadowingState>
  shadowingOpenProvider   // NotifierProvider<_, bool> — .notifier.close()
  ShadowingPhase, ShadowingState, ScoredWord
  // notifier methods: setTarget, startListening, stopListening, reset
  ```
- Produces:
  ```dart
  // Used in Task 4 (player_page.dart):
  class ShadowingPanel extends ConsumerStatefulWidget {
    const ShadowingPanel({super.key, required this.onClose});
    final VoidCallback onClose;
  }
  ```

**Panel layout (top→bottom):**
1. Header: "Shadowing" label + ✕ button
2. Camera preview (`CameraPreview`) or "No camera" placeholder, 16:9
3. "Say:" label + target subtitle text in `AppColors.accentSoft`
4. Live transcript (gray, appears as user speaks)
5. Big circular mic button — green when idle/result, red while listening; tap starts/stops
6. Result section (phase == result): colored words (green=matched, red=missed) + accuracy % + "Try again" button
7. Error message if `errorMessage != null`

- [ ] **Step 1: Create ShadowingPanel**

  Create `lib/features/shadowing/presentation/shadowing_panel.dart`:
  ```dart
  import 'package:camera/camera.dart';
  import 'package:flutter/material.dart';
  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:learner_video_player/core/theme.dart';
  import 'package:learner_video_player/features/shadowing/domain/accuracy_scorer.dart';
  import 'package:learner_video_player/features/shadowing/presentation/shadowing_providers.dart';

  class ShadowingPanel extends ConsumerStatefulWidget {
    const ShadowingPanel({super.key, required this.onClose});
    final VoidCallback onClose;

    @override
    ConsumerState<ShadowingPanel> createState() => _ShadowingPanelState();
  }

  class _ShadowingPanelState extends ConsumerState<ShadowingPanel> {
    CameraController? _camera;
    bool _cameraReady = false;

    @override
    void initState() {
      super.initState();
      _initCamera();
    }

    Future<void> _initCamera() async {
      final cameras = await availableCameras();
      if (cameras.isEmpty || !mounted) return;
      final controller = CameraController(
        cameras.first,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) { await controller.dispose(); return; }
      setState(() { _camera = controller; _cameraReady = true; });
    }

    @override
    void dispose() {
      _camera?.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final state = ref.watch(shadowingProvider).valueOrNull ?? const ShadowingState();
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
              // Camera preview
              if (_cameraReady && _camera != null)
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CameraPreview(_camera!),
                )
              else
                Container(
                  height: 110,
                  color: Colors.black,
                  alignment: Alignment.center,
                  child: const Text('Camera unavailable', style: TextStyle(color: Colors.white38, fontSize: 12)),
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
              // Record button
              Center(
                child: GestureDetector(
                  onTap: isListening
                      ? () => notifier.stopListening()
                      : () {
                          notifier.reset();
                          notifier.startListening();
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
              // Result
              if (state.phase == ShadowingPhase.result) ...[
                if (state.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(state.errorMessage!,
                        style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                  )
                else ...[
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
                    onPressed: notifier.reset,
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
  ```

- [ ] **Step 2: Run all tests**

  Run: `flutter test`
  Expected: all prior tests pass.

- [ ] **Step 3: Commit**

  ```bash
  git add lib/features/shadowing/presentation/shadowing_panel.dart
  git commit -m "feat: ShadowingPanel with camera, live transcript, accuracy display"
  ```

---

### Task 4: Integration — PlayerPage + PlayerControls

**Files:**
- Modify: `lib/features/player/presentation/player_page.dart`
- Modify: `lib/features/player/presentation/player_controls.dart`

**Interfaces:**
- Consumes (Tasks 2–3):
  ```dart
  shadowingOpenProvider   // watch/toggle/close
  shadowingProvider       // notifier.setTarget(text)
  ShadowingPanel          // widget with onClose
  ```

**Changes to player_page.dart:**

1. Add imports:
   ```dart
   import 'package:learner_video_player/features/shadowing/presentation/shadowing_panel.dart';
   import 'package:learner_video_player/features/shadowing/presentation/shadowing_providers.dart';
   ```

2. In `build()`, add alongside `savedOpen`:
   ```dart
   final shadowingOpen = ref.watch(shadowingOpenProvider);
   ```

3. Add subtitle→target listener inside `build()` (after the repeat listener):
   ```dart
   ref.listen(subtitleTextProvider, (_, next) {
     if (!ref.read(shadowingOpenProvider)) return;
     final text = next.value ?? '';
     if (text.isEmpty) return;
     ref.read(shadowingProvider.notifier).setTarget(text);
   });
   ```

4. Update `_closePanels()`:
   ```dart
   void _closePanels() {
     ref.read(translationLauncherProvider).close();
     ref.read(savedPanelOpenProvider.notifier).set(false);
     ref.read(shadowingOpenProvider.notifier).close();
   }
   ```

5. Add R hotkey in `CallbackShortcuts`:
   ```dart
   const SingleActivator(LogicalKeyboardKey.keyR): () =>
       ref.read(shadowingOpenProvider.notifier).toggle(),
   ```

6. Update right-panel Row children in `build()`:
   ```dart
   if (uri != null || savedOpen || shadowingOpen) ...[
     _ResizeHandle(available: constraints.maxWidth),
     SizedBox(
       width: width,
       child: uri != null
           ? TranslationPanel(uri: uri)
           : shadowingOpen
               ? ShadowingPanel(
                   onClose: () =>
                       ref.read(shadowingOpenProvider.notifier).close(),
                 )
               : SavedSentencesPanel(
                   onPlay: _playSaved,
                   onClose: _closePanels,
                 ),
     ),
   ],
   ```

**Changes to player_controls.dart:**

1. Add import:
   ```dart
   import 'package:learner_video_player/features/shadowing/presentation/shadowing_providers.dart';
   ```

2. Add shadowing button after the existing repeat button `Consumer` block:
   ```dart
   Consumer(
     builder: (context, ref, _) {
       final on = ref.watch(shadowingOpenProvider);
       return IconButton(
         tooltip: on ? 'Shadowing: on (R)' : 'Shadow speaking (R)',
         icon: Icon(
           on
               ? Icons.record_voice_over_rounded
               : Icons.mic_none_rounded,
           color: on ? AppColors.accentSoft : null,
         ),
         onPressed: () =>
             ref.read(shadowingOpenProvider.notifier).toggle(),
       );
     },
   ),
   ```

- [ ] **Step 1: Apply all player_page.dart changes**

  Read the full file first, then apply the 6 changes described above.

- [ ] **Step 2: Apply player_controls.dart changes**

  Read the full file first. Find the repeat button Consumer block (look for `repeatCueProvider` and `Icons.repeat_one_rounded`). Insert the shadowing button Consumer immediately after it.

- [ ] **Step 3: Run all tests**

  Run: `flutter test`
  Expected: all tests pass (236+ tests).

- [ ] **Step 4: Commit**

  ```bash
  git add lib/features/player/presentation/player_page.dart \
    lib/features/player/presentation/player_controls.dart
  git commit -m "feat: integrate shadowing panel (R hotkey, mic button, right-panel slot)"
  ```

---

## Post-Implementation

After all tasks pass review:

1. Bump `pubspec.yaml` version to `1.6.0+7`
2. `flutter build macos --release`
3. Zip + compute SHA256
4. `gh release create v1.6.0 ...`
5. Update cask version + SHA256, push
6. `brew uninstall --cask learner-video-player && brew install --cask nixwins/tap/learner-video-player`
7. Update GitHub README (screenshots, feature list, shadowing section)

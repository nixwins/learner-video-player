# Playback Speed Control Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a speed menu button to the player controls bar that lets the user pick from preset playback rates (0.5× – 1.5×).

**Architecture:** Add `setSpeed`/`speed` to the `PlayerGateway` interface, implement it in `MediaKitPlayerGateway` via `player.rate`, expose a `speedProvider` StreamProvider in `player_providers.dart`, and render a `SpeedMenu` widget in `PlayerControls` following the same pattern as `AudioTrackMenu`.

**Tech Stack:** Flutter/Dart, media_kit (`Player.rate`), Riverpod StreamProvider.

## Global Constraints

- Dart SDK `^3.12.2`
- Flutter Riverpod `^3.5.0`, media_kit `^1.2.6`
- No new package dependencies — uses `Player.rate` already bundled with media_kit
- Widget follows the existing `OptionMenuButton` + `CheckedPopupMenuItem` pattern
- Speed resets to `1.0` when a new video is opened (`open()` is called)
- Button label shows the current speed as `1×`, `0.75×`, etc. (not an icon)

---

### Task 1: Extend PlayerGateway with speed API

**Files:**
- Modify: `lib/features/player/domain/player_gateway.dart`
- Modify: `lib/features/player/data/media_kit_player_gateway.dart`
- Modify: `test/support/fakes.dart`

**Interfaces:**
- Produces:
  - `Future<void> setSpeed(double speed)` on `PlayerGateway`
  - `Stream<double> get speed` on `PlayerGateway`
  - `FakePlayerGateway.speedCalls` list and `.speed` stream emitting `1.0`

- [ ] **Step 1: Add `setSpeed` and `speed` to the interface**

In `lib/features/player/domain/player_gateway.dart`, add after `Future<void> addExternalSubtitle(String path);`:

```dart
  /// Sets the playback rate. 1.0 is normal speed.
  Future<void> setSpeed(double speed);

  /// Current playback rate; starts at 1.0.
  Stream<double> get speed;
```

- [ ] **Step 2: Implement in MediaKitPlayerGateway**

In `lib/features/player/data/media_kit_player_gateway.dart`, add after `addExternalSubtitle`:

```dart
  @override
  Future<void> setSpeed(double speed) => _player.setRate(speed);

  @override
  Stream<double> get speed =>
      _withInitial(_player.state.rate, _player.stream.rate);
```

Also reset speed on `open()`. In the `open` method, after `_cancelRange();` add:
```dart
    await _player.setRate(1.0);
```

- [ ] **Step 3: Update FakePlayerGateway in fakes.dart**

Add after `final sentenceSeeks = <bool>[];`:

```dart
  final speedCalls = <double>[];

  @override
  Future<void> setSpeed(double speed) async => speedCalls.add(speed);

  @override
  Stream<double> get speed => Stream.value(1.0);
```

- [ ] **Step 4: Run tests to confirm nothing broke**

```bash
flutter test
```

Expected: all tests pass (no new tests yet — the interface change is covered by the fake compiling).

- [ ] **Step 5: Commit**

```bash
git add lib/features/player/domain/player_gateway.dart \
        lib/features/player/data/media_kit_player_gateway.dart \
        test/support/fakes.dart
git commit -m "feat: add setSpeed/speed to PlayerGateway"
```

---

### Task 2: Expose speedProvider and add SpeedMenu widget

**Files:**
- Modify: `lib/features/player/presentation/player_providers.dart`
- Modify: `lib/features/player/presentation/track_menus.dart`
- Modify: `lib/features/player/presentation/player_controls.dart`

**Interfaces:**
- Consumes: `PlayerGateway.setSpeed(double)`, `PlayerGateway.speed` (from Task 1)
- Produces: `speedProvider` — `StreamProvider<double>` readable via `ref.watch`

- [ ] **Step 1: Write a failing widget test**

Create content for `test/speed_menu_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner_video_player/core/theme.dart';
import 'package:learner_video_player/features/player/presentation/player_providers.dart';
import 'package:learner_video_player/features/player/presentation/track_menus.dart';

import 'support/fakes.dart';

Future<FakePlayerGateway> _pump(WidgetTester tester) async {
  final gateway = FakePlayerGateway();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [playerGatewayProvider.overrideWithValue(gateway)],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(body: Center(child: SpeedMenu())),
      ),
    ),
  );
  await tester.pump();
  return gateway;
}

void main() {
  testWidgets('SpeedMenu shows current speed label', (tester) async {
    await _pump(tester);
    expect(find.text('1×'), findsOneWidget);
  });

  testWidgets('SpeedMenu opens preset list on tap', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('1×'));
    await tester.pumpAndSettle();
    expect(find.text('0.50×'), findsOneWidget);
    expect(find.text('0.75×'), findsOneWidget);
    expect(find.text('1.00×'), findsOneWidget);
    expect(find.text('1.50×'), findsOneWidget);
  });

  testWidgets('tapping a preset calls setSpeed', (tester) async {
    final gateway = await _pump(tester);
    await tester.tap(find.text('1×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0.75×'));
    await tester.pumpAndSettle();
    expect(gateway.speedCalls, [0.75]);
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

```bash
flutter test test/speed_menu_test.dart
```

Expected: FAIL — `SpeedMenu` not defined.

- [ ] **Step 3: Add `speedProvider` to player_providers.dart**

In `lib/features/player/presentation/player_providers.dart`, add after `subtitleTextProvider`:

```dart
final speedProvider = StreamProvider<double>((ref) => _gateway(ref).speed);
```

- [ ] **Step 4: Add `SpeedMenu` widget to track_menus.dart**

In `lib/features/player/presentation/track_menus.dart`, add at the bottom of the file:

```dart
const _speedPresets = [0.50, 0.60, 0.75, 0.85, 1.00, 1.25, 1.50];

String _speedLabel(double speed) {
  if (speed == 1.0) return '1×';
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
            child: Text(_speedLabel(preset)),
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
```

- [ ] **Step 5: Run the test to verify it passes**

```bash
flutter test test/speed_menu_test.dart
```

Expected: all 3 tests PASS.

- [ ] **Step 6: Add SpeedMenu to PlayerControls**

In `lib/features/player/presentation/player_controls.dart`, locate the `Row` with the right-side buttons. Add `const SpeedMenu()` after `const NativeLanguageMenu()` and before the saved-sentences `IconButton`:

```dart
                  const NativeLanguageMenu(),
                  const SpeedMenu(),
                  IconButton(
                    tooltip: 'Saved sentences',
```

- [ ] **Step 7: Run all tests**

```bash
flutter test
```

Expected: all tests pass.

- [ ] **Step 8: Commit**

```bash
git add lib/features/player/presentation/player_providers.dart \
        lib/features/player/presentation/track_menus.dart \
        lib/features/player/presentation/player_controls.dart \
        test/speed_menu_test.dart
git commit -m "feat: playback speed menu (0.5×–1.5× presets)"
```

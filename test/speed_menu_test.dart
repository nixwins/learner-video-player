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

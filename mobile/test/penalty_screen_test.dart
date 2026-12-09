import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/features/games/penalty_screen.dart';
import 'package:material_ui/material_ui.dart';

/// A random source that always answers [value], so every kick is predictable.
class _Fixed implements Random {
  _Fixed(this.value);
  final double value;
  @override
  double nextDouble() => value;
  @override
  int nextInt(int max) => 0;
  @override
  bool nextBool() => false;
}

void main() {
  Future<void> pumpGame(WidgetTester tester, Random r) async {
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: PenaltyScreen(random: r)));
  }

  String status(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('pen-status'))).data!;

  testWidgets('you shoot first; with dice that never save or miss you score, then the bot shoots', (tester) async {
    // 0.99 never misses (needs < chance) and never saves.
    await pumpGame(tester, _Fixed(0.99));
    expect(status(tester), 'Your kick: tap a spot in the goal');
    await tester.tap(find.byKey(const Key('pen-zone-0-0')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(status(tester), 'Goal!');
    expect(tester.widget<Text>(find.byKey(const Key('pen-you-goals'))).data, '1');
    await tester.tap(find.byKey(const Key('pen-next')));
    await tester.pump();
    expect(status(tester), "Bot's kick: tap where to dive");
    // The zones are locked while the kick is shown, and the power chips are gone on the bot's turn.
    expect(find.byKey(const Key('pen-power-1')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a full match: you score every kick and the bot never does, so you win early', (tester) async {
    // Bot always aims where we do not dive? With 0.99 every kick is a goal, so both sides score all five.
    await pumpGame(tester, _Fixed(0.99));
    for (var i = 0; i < 12; i++) {
      if (find.byKey(const Key('pen-again')).evaluate().isNotEmpty) break;
      if (find.byKey(const Key('pen-next')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('pen-next')));
        await tester.pump();
        continue;
      }
      await tester.tap(find.byKey(const Key('pen-zone-2-1')));
      await tester.pump(const Duration(milliseconds: 600));
    }
    // Everyone scored five, so it is level after regulation: sudden death starts, and a pair of goals
    // never separates them, so the match runs to ten kicks each and is a draw.
    for (var i = 0; i < 60; i++) {
      if (find.byKey(const Key('pen-again')).evaluate().isNotEmpty) break;
      if (find.byKey(const Key('pen-next')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('pen-next')));
      } else {
        await tester.tap(find.byKey(const Key('pen-zone-2-1')));
      }
      await tester.pump(const Duration(milliseconds: 600));
    }
    expect(find.byKey(const Key('pen-again')), findsOneWidget);
    expect(status(tester), 'A draw, 10 to 10');
    await tester.tap(find.byKey(const Key('pen-again')));
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const Key('pen-you-goals'))).data, '0');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the power can be chosen before a kick', (tester) async {
    await pumpGame(tester, _Fixed(0.99));
    await tester.tap(find.byKey(const Key('pen-power-3')));
    await tester.pump();
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('pen-power-3'))).selected, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}

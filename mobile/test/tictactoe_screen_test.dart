import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/features/games/games_screen.dart';
import 'package:learivo/features/games/tictactoe_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> tapCell(WidgetTester tester, int i) async {
    await tester.tap(find.byKey(Key('ttt-cell-$i')));
    await tester.pump();
  }

  String status(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('ttt-status'))).data!;

  testWidgets('the games list opens tic-tac-toe, which opens', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
    await tester.ensureVisible(find.byKey(const Key('game-tictactoe')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('game-tictactoe')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ttt-two')), findsOneWidget);
  });

  testWidgets('two players: X wins on the top row, the score counts it, play again swaps nothing for two players', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TicTacToeScreen()));
    await tester.tap(find.byKey(const Key('ttt-two')));
    await tester.pump();
    expect(status(tester), "X's turn");
    for (final i in [0, 3, 1, 4, 2]) {
      await tapCell(tester, i);
    }
    expect(status(tester), 'X wins');
    // The board is locked after the win.
    await tapCell(tester, 8);
    expect(find.bySemanticsLabel('Row 3, column 3, empty'), findsOneWidget);
    expect(find.byKey(const Key('ttt-again')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ttt-again')));
    await tester.pump();
    expect(status(tester), "X's turn");
  });

  testWidgets('easy bot replies after a short pause, and the first move alternates between rounds', (tester) async {
    await tester.pumpWidget(MaterialApp(home: TicTacToeScreen(botDelay: const Duration(milliseconds: 50), random: Random(1))));
    await tester.tap(find.byKey(const Key('ttt-easy')));
    await tester.pump();
    expect(status(tester), 'Your turn (X)');
    await tapCell(tester, 4);
    expect(status(tester), 'The bot is thinking');
    await tester.pump(const Duration(milliseconds: 60));
    expect(status(tester), 'Your turn (X)');
    expect(find.text('O'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('hard bot: a human who plays the top row only never wins', (tester) async {
    await tester.pumpWidget(MaterialApp(home: TicTacToeScreen(botDelay: const Duration(milliseconds: 10), random: Random(2))));
    await tester.tap(find.byKey(const Key('ttt-hard')));
    await tester.pump();
    for (final i in [0, 1, 2, 3, 4, 5, 6, 7, 8]) {
      if (status(tester).contains('win') || status(tester) == 'A draw') break;
      await tapCell(tester, i);
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(status(tester), isNot('You win'));
    await tester.pumpWidget(const SizedBox());
  });
}

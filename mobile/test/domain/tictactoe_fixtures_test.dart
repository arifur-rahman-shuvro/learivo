import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/games/tictactoe.dart';

Board parse(String s) => [for (final c in s.split('')) c == '-' ? null : c];

void main() {
  final data = jsonDecode(File('test/fixtures/tictactoe.json').readAsStringSync()) as Map<String, dynamic>;
  final boards = (data['boards'] as List).cast<Map<String, dynamic>>();

  test('the fixture covers the web app\'s positions (5478 reachable, every fifth checked)', () {
    expect(data['total'], 5478);
    expect(boards.length, greaterThan(1000));
  });

  test('winner, line, full board and whose turn match the web rules on every sampled position', () {
    for (final j in boards) {
      final b = parse(j['board'] as String);
      final w = winnerOf(b);
      expect(w?.mark, j['winner'], reason: j['board'] as String);
      expect(w?.line, j['line'] == null ? isNull : List<int>.from(j['line'] as List), reason: j['board'] as String);
      expect(isFull(b), j['full'], reason: j['board'] as String);
      expect(turnOf(b), j['turn'], reason: j['board'] as String);
    }
  });

  test('best moves and the three bot levels match the web rules (random pick fixed at 0)', () {
    for (final j in boards) {
      if (j['best'] == null) continue;
      final b = parse(j['board'] as String);
      final t = turnOf(b);
      expect(bestMoves(b, t), List<int>.from(j['best'] as List), reason: j['board'] as String);
      expect(botMove(b, t, Level.medium, () => 0), j['medium'], reason: 'medium ${j['board']}');
      expect(botMove(b, t, Level.easy, () => 0), j['easy'], reason: 'easy ${j['board']}');
      expect(botMove(b, t, Level.hard, () => 0), j['hard'], reason: 'hard ${j['board']}');
    }
  });

  test('a taken cell or a finished game changes nothing', () {
    final b = place(emptyBoard(), 4, 'X');
    expect(place(b, 4, 'O'), b);
    final won = parse('XXXOO----');
    expect(place(won, 8, 'O'), won);
  });

  test('the hard bot never loses against every possible reply', () {
    // Play out all human replies against the hard bot (bot is O, human is X and starts).
    var games = 0;
    void play(Board b) {
      if (isOver(b)) {
        games++;
        expect(winnerOf(b)?.mark, isNot('X'), reason: b.join(','));
        return;
      }
      if (turnOf(b) == 'X') {
        for (final i in freeCells(b)) {
          play(place(b, i, 'X'));
        }
      } else {
        play(place(b, botMove(b, 'O', Level.hard, () => 0), 'O'));
      }
    }

    play(emptyBoard());
    expect(games, greaterThan(50));
  });
}

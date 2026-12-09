import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/games/penalty.dart';

double Function() seeded(int seed) {
  var x = seed & 0xFFFFFFFF;
  return () {
    x = (x * 1664525 + 1013904223) & 0xFFFFFFFF;
    return x / 4294967296;
  };
}

void main() {
  final data = jsonDecode(File('test/fixtures/penalty.json').readAsStringSync()) as Map<String, dynamic>;

  test('every kick outcome matches the web for all aim, power, dive and dice values', () {
    final kicks = (data['kicks'] as List).cast<String>();
    expect(kicks.length, greaterThan(5000));
    for (final line in kicks) {
      final p = line.split(',');
      final seq = [double.parse(p[3]), double.parse(p[4])];
      var i = 0;
      final got = resolveKick(zones[int.parse(p[0])], int.parse(p[1]), zones[int.parse(p[2])], () => seq[i++ % 2]);
      expect(got.name, p[5], reason: line);
    }
  });

  test('the bot keeper and shooter pick the same zones and power as the web for the same dice', () {
    for (final b in (data['bots'] as List).cast<Map<String, dynamic>>()) {
      final r = seeded(b['seed'] as int);
      final dive = botDive(r);
      final shot = botShot(r);
      expect(zones.indexOf(dive), b['dive'], reason: '${b['seed']}');
      expect(zones.indexOf(shot.aim), b['aim'], reason: '${b['seed']}');
      expect(shot.power, b['power'], reason: '${b['seed']}');
    }
  });

  test('match state (score, who is next, early finish, sudden death, draw) matches the web on 300 matches', () {
    for (final m in (data['matches'] as List).cast<Map<String, dynamic>>()) {
      final outcomes = m['outcomes'] as String;
      final states = (m['states'] as List).cast<String>();
      final kicks = <Kick>[];
      for (var i = 0; i < outcomes.length; i++) {
        final o = switch (outcomes[i]) { 'g' => Outcome.goal, 's' => Outcome.saved, _ => Outcome.miss };
        kicks.add(Kick(shooter: i.isEven ? Side.you : Side.bot, aim: zones[0], power: 2, dive: zones[0], outcome: o));
        final s = matchState(kicks);
        final got = '${s.you},${s.bot},${s.youTaken},${s.botTaken},${s.next?.name},${s.over},${s.winner},${s.suddenDeath}';
        expect(got, states[i], reason: '$outcomes at kick $i');
      }
    }
  });

  test('a zone has a readable name', () {
    expect(zoneName(const Zone(0, 0)), 'Top left');
    expect(zoneName(const Zone(2, 1)), 'Low right');
  });
}

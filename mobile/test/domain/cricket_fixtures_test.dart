import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/games/cricket.dart';

double Function() seeded(int seed) {
  var x = (seed * 2654435761) & 0xFFFFFFFF;
  double next() {
    x = (x * 1664525 + 1013904223) & 0xFFFFFFFF;
    return x / 4294967296;
  }

  for (var i = 0; i < 4; i++) {
    next();
  }
  return next;
}

String f6(double n) => n.toStringAsFixed(6);
Difficulty diff(String s) => Difficulty.values.byName(s);

void main() {
  final data = jsonDecode(File('test/fixtures/cricket.json').readAsStringSync()) as Map<String, dynamic>;
  double d(Object? n) => (n as num).toDouble();

  test('delivery dice: type, run-up, speed and swing match the web for 60 balls', () {
    final list = (data['deliveries'] as List).cast<String>();
    expect(list.length, 60);
    for (final row in list) {
      final p = row.split(',');
      final dl = newDelivery(int.parse(p[0]), diff(p[1]), seeded(int.parse(p[2])));
      expect('${dl.type.name},${dl.delayMs.toInt()},${dl.speedMs.toInt()},${dl.swing}', p.sublist(3).join(','), reason: row);
    }
  });

  test('timing and shot: 400 swings give the same shot (or a miss) as the web', () {
    final list = (data['shots'] as List).cast<Map<String, dynamic>>();
    var misses = 0;
    for (final c in list) {
      final dl = Delivery(DeliveryType.normal, 0, 0, c['swing'] as int);
      final sh = makeShot(d(c['offset']), d(c['aim']), dl, diff(c['d'] as String), seeded(c['seed'] as int));
      final w = c['shot'] as Map<String, dynamic>?;
      if (w == null) {
        misses++;
        expect(sh, isNull, reason: '$c');
        continue;
      }
      expect(sh, isNotNull, reason: '$c');
      expect(sh!.timing.name, w['timing'], reason: '$c');
      expect(sh.angle, closeTo(d(w['angle']), 1e-9), reason: '$c');
      expect(sh.power, closeTo(d(w['power']), 1e-9), reason: '$c');
      expect(sh.air, w['air'], reason: '$c');
    }
    expect(misses, greaterThan(20));
  });

  test('fielding: runs, fours, sixes and catches match the web for every shot', () {
    final list = (data['outcomes'] as List).cast<Map<String, dynamic>>();
    final kinds = <String>{};
    for (final c in list) {
      final shot = Shot(Timing.values.byName(c['timing'] as String), 0, d(c['angle']), d(c['power']), c['air'] as bool);
      final o = resolveShot(shot, diff(c['d'] as String), seeded(c['seed'] as int));
      final why = '$c';
      kinds.add(o.kind.name);
      expect(o.kind.name, c['kind'], reason: why);
      expect(o.runs, c['runs'], reason: why);
      expect(o.out, c['out'], reason: why);
      expect(o.label, c['label'], reason: why);
      final w = c['flight'] as Map<String, dynamic>?;
      expect(o.flight == null, w == null, reason: why);
      if (w != null) {
        final f = o.flight!;
        expect(f.carry, closeTo(d(w['carry']), 1e-9), reason: why);
        expect(f.airTime, closeTo(d(w['airTime']), 1e-9), reason: why);
        expect(f.rollDist, closeTo(d(w['rollDist']), 1e-9), reason: why);
        expect(f.rollTime, closeTo(d(w['rollTime']), 1e-9), reason: why);
        expect(f.stop.x, closeTo(d(w['stopX']), 1e-9), reason: why);
        expect(f.stop.y, closeTo(d(w['stopY']), 1e-9), reason: why);
        expect(f.fielder, w['fielder'], reason: why);
        expect(f.fielderTime, closeTo(d(w['fielderTime']), 1e-9), reason: why);
        expect(f.caught, w['caught'], reason: why);
        expect(f.dropped, w['dropped'], reason: why);
        expect(f.duration, closeTo(d(w['duration']), 1e-9), reason: why);
      }
    }
    expect(kinds, containsAll(['dot', 'runs', 'four', 'six', 'caught']));
  });

  test('whole innings with a fake clock: events, ball positions and the final tally match the web', () {
    final list = (data['innings'] as List).cast<Map<String, dynamic>>();
    expect(list.length, 12);
    for (final c in list) {
      final mode = ModeId.values.byName(c['mode'] as String);
      final dd = diff(c['d'] as String);
      final seed = c['seed'] as int;
      final i = seed - 2100;
      var clock = 0.0;
      final kinds = <String>[];
      final eng = CricketEngine(
        mode: mode,
        difficulty: dd,
        now: () => clock,
        rnd: seeded(seed),
        onEvent: (e, o) => kinds.add('${e.name}:${o == null ? '-' : '${o.kind.name}${o.runs}'}'),
      )..start();
      final views = <String>[];
      double swingAtY(int n) => [0.26, 0.255, 0.27, 0.24, 0.262, 0.2, 9.0, 0.258][(n + i) % 8];
      for (var f = 0; f < 60 * 400 && eng.phase != Phase.over; f++) {
        clock = f * 16.0;
        eng.update();
        if (eng.phase == Phase.bowling) {
          final v = eng.view();
          if (v.ball.y >= swingAtY(eng.tally.balls)) eng.swing(((f % 7) - 3) / 3);
        }
        if (f == 700 || f == 1900) eng.pause();
        if (f == 760 || f == 1960) {
          clock = f * 16.0;
          eng.resume();
        }
        if (f % 27 == 0) {
          final v = eng.view();
          views.add('$f,${v.phase.name},${f6(v.ball.x)},${f6(v.ball.y)},${f6(v.ball.h)},${v.ball.visible},${f6(v.swing)},${f6(v.stumpsDown)},${f6(v.fielders[0].x)},${f6(v.fielders[0].y)},${f6(v.bowler.y)},${f6(v.sincePlay)}');
        }
      }
      final why = '${c['mode']} ${c['d']} seed $seed';
      expect(views, (c['views'] as List).cast<String>(), reason: '$why views');
      expect(kinds, (c['kinds'] as List).cast<String>(), reason: '$why events');
      final fin = c['final'] as Map<String, dynamic>;
      final t = eng.tally;
      expect(eng.phase.name, fin['phase'], reason: why);
      expect([t.runs, t.balls, t.wickets], [fin['runs'], fin['balls'], fin['wickets']], reason: why);
      expect([for (final r in t.results) '${r.kind.name}${r.runs}${r.timing.name}'], (fin['results'] as List).cast<String>(), reason: why);
    }
  });

  test('match rules: targets, over, verdicts, overs text', () {
    expect(targetFor(ModeId.chase, Difficulty.medium), 36);
    expect(targetFor(ModeId.quick, Difficulty.medium), isNull);
    expect(overs(14), '2.2');
    expect(chaseVerdict(const Tally(30, 10, 1, []), 36), 'Lost. 6 runs short of 36');
    expect(chaseVerdict(const Tally(36, 10, 1, []), 36), 'You won! Target 36 reached');
    expect(isOver(const Tally(0, 3, 1, []), ModeId.quick), isTrue);
    expect(isOver(const Tally(0, 5, 1, []), ModeId.six), isFalse);
    expect(verdict(30, ModeId.quick), 'Superstar innings');
  });
}

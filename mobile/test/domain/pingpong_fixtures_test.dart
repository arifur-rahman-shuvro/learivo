import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/games/pingpong_core.dart';
import 'package:learivo/domain/games/pingpong_game.dart';

double Function() seeded(int seed) {
  var x = seed & 0xFFFFFFFF;
  return () {
    x = (x * 1664525 + 1013904223) & 0xFFFFFFFF;
    return x / 4294967296;
  };
}

Map<String, dynamic> load(String name) => jsonDecode(File('test/fixtures/$name').readAsStringSync()) as Map<String, dynamic>;
PingRules rulesOf(Map<String, dynamic> r) => PingRules(r['target'] as int, r['winBy'] as int, r['bestOf'] as int);
double d(Object? n) => (n as num).toDouble();
String f6(double n) => n.toStringAsFixed(6);
Level levelOf(String s) => Level.values.byName(s);

void main() {
  test('scoring: points, sets, server, match point and deuce agree with the web for scripted matches', () {
    final list = (load('pingpong_scoring.json')['scoring'] as List).cast<Map<String, dynamic>>();
    expect(list.length, 36);
    for (final c in list) {
      final rules = rulesOf(c['rules'] as Map<String, dynamic>);
      var sc = Score(firstServer: c['first'] as int);
      for (final row in (c['rows'] as List).cast<String>()) {
        final w = int.parse(row.split(',').first);
        final mp = matchPointFor(sc, rules);
        final a = awardPoint(sc, rules, w);
        final got = '$w,${a.score.p0},${a.score.p1},${a.score.s0},${a.score.s1},${a.score.setIndex},${a.setWon},${a.matchWon},${serverFor(a.score, rules)},$mp,${isDeuce(a.score, rules)}';
        expect(got, row);
        sc = a.score;
      }
    }
  });

  test('rally rules: 300 random event streams give the same stage, hitter and verdict as the web', () {
    final list = (load('pingpong_rules.json')['rallies'] as List).cast<Map<String, dynamic>>();
    for (var seed = 1; seed <= 300; seed++) {
      final c = list[seed - 1];
      final r = seeded(seed);
      final j = RallyRules()..begin(c['server'] as int);
      final rows = (c['rows'] as List).cast<String>();
      for (var i = 0; i < 12; i++) {
        final k = (r() * 5).floor();
        Verdict? v;
        String what;
        if (k == 0) {
          final p = (r() * 2).floor();
          j.hit(p);
          what = 'h$p';
        } else if (k <= 2) {
          final s = (r() * 2).floor();
          v = j.bounce(s);
          what = 'b$s';
        } else if (k == 3) {
          v = j.floor();
          what = 'f';
        } else {
          final p = (r() * 2).floor();
          what = 'c$p=${j.canHit(p)}';
        }
        expect('$what|${j.stage.name}|${j.hitter}|${j.bounced}|${v == null ? '-' : '${v.winner}${v.reason.name}'}', rows[i], reason: 'seed $seed step $i');
      }
    }
  });

  test('physics: the shot planner, return, serve and ball reading match the web for 80 situations', () {
    final list = (load('pingpong_physics.json')['physics'] as List).cast<Map<String, dynamic>>();
    expect(list.length, 80);
    Ball ballOf(Map<String, dynamic> b) => Ball(x: d(b['x']), y: d(b['y']), z: d(b['z']), vx: d(b['vx']), vy: d(b['vy']), vz: d(b['vz']), top: d(b['top']), side: d(b['side']));
    void close(Object? want, double got, String why) => expect(got, closeTo(d(want), 1e-6), reason: why);
    for (var i = 0; i < list.length; i++) {
      final c = list[i];
      final p = c['p'] as int;
      final why = 'case $i';
      final b = ballOf(c['ball'] as Map<String, dynamic>);
      final pj = c['paddle'] as Map<String, dynamic>;
      final pad = Paddle()
        ..x = d(pj['x'])
        ..vx = d(pj['vx'])
        ..d = d(pj['d'])
        ..vd = d(pj['vd']);
      final arr = arrival(b, p, true);
      final wa = c['arrival'] as Map<String, dynamic>?;
      expect(arr == null, wa == null, reason: why);
      if (arr != null) {
        close(wa!['x'], arr.x, '$why arrival x');
        close(wa['z'], arr.z, '$why arrival z');
      }
      final hit = returnShot(b, p, pad, rally: c['rally'] as int, scale: d(c['scale']), bonus: c['bonus'] == null ? null : d(c['bonus']));
      final wh = c['hit'] as Map<String, dynamic>;
      expect(hit.legal, wh['legal'], reason: why);
      expect(hit.perfect, wh['perfect'], reason: why);
      expect(hit.smash, wh['smash'], reason: why);
      close(wh['power'], hit.power, '$why power');
      close(wh['speed'], hit.speed, '$why speed');
      close(wh['top'], hit.top, '$why top');
      close(wh['side'], hit.side, '$why side');
      final wo = c['out'] as Map<String, dynamic>;
      close(wo['x'], b.x, '$why out x');
      close(wo['y'], b.y, '$why out y');
      close(wo['z'], b.z, '$why out z');
      close(wo['vx'], b.vx, '$why out vx');
      close(wo['vy'], b.vy, '$why out vy');
      close(wo['vz'], b.vz, '$why out vz');
      final sb = ballOf(c['serveIn'] as Map<String, dynamic>);
      final plan = serveShot(sb, p, pad, d(c['scale']));
      final ws = c['serve'] as Map<String, dynamic>;
      expect(plan.legal, ws['legal'], reason: why);
      close(ws['vx'], plan.vx, '$why serve vx');
      close(ws['vy'], plan.vy, '$why serve vy');
      close(ws['vz'], plan.vz, '$why serve vz');
      close(ws['top'], sb.top, '$why serve top');
    }
  });

  group('whole matches', () {
    final list = (load('pingpong_matches.json')['matches'] as List).cast<Map<String, dynamic>>();

    List<String> events(void Function(void Function(GameEvent)) run) {
      final out = <String>[];
      run((e) {
        out.add(switch (e.type) {
          GameEventType.tick => 'tick${e.n}',
          GameEventType.toss => 'toss${e.player}',
          GameEventType.hit => 'hit${e.hit!.player},${e.rally},${e.combo},${f6(e.hit!.power)},${f6(e.hit!.speed)},${e.hit!.legal}',
          GameEventType.bounce => 'bounce${e.side},${f6(e.speed)}',
          GameEventType.milestone => 'mile${e.rally}',
          GameEventType.point => 'point${e.player},${e.rally},${e.reason!.name}',
          GameEventType.setEnd => 'set${e.player}',
          GameEventType.matchEnd => 'match${e.player}',
          GameEventType.matchPoint => 'mp${e.player}',
          GameEventType.pause => 'pause',
          GameEventType.resume => 'resume',
        });
      });
      return out;
    }

    test('every match plays out the same as the web: events, score every two seconds, final stats', () {
      expect(list.length, 11);
      for (final c in list) {
        final kind = c['kind'] as String;
        final seed = c['seed'] as int;
        final rules = rulesOf(c['rules'] as Map<String, dynamic>);
        final rows = <String>[];
        late PingGame g;
        final got = events((add) {
          g = switch (kind) {
            'bots' => PingGame(mode: PingMode.local, rules: rules, bots: [levelOf(c['a'] as String), levelOf(c['b'] as String)], rnd: seeded(seed), onEvent: add),
            'human' => PingGame(mode: PingMode.ai, rules: rules, level: levelOf(c['level'] as String), rnd: seeded(seed), onEvent: add),
            _ => PingGame(mode: PingMode.practice, rules: rules, practiceSpeed: PracticeSpeed.slow, rnd: seeded(seed), onEvent: add),
          };
          g.start();
          final seconds = kind == 'practice' ? 60 : 600;
          for (var f = 0; f < seconds * 60 && g.phase != Phase.matchComplete; f++) {
            if (kind == 'human') {
              if (g.phase == Phase.serve && g.serveWait == 0) g.serve(0);
              final b = g.world.ball;
              g.setTarget(0, b.x + math.sin(f / 40) * 0.1);
              g.setDepth(0, 0.15 + 0.35 * math.max(0, math.sin(f / 25)));
              if (f == 900 || f == 1500) g.pause();
              if (f == 960 || f == 1560) g.resume();
            } else if (kind == 'practice') {
              final b = g.world.ball;
              g.setTarget(0, b.x);
              g.setDepth(0, 0.2);
              if (g.phase == Phase.serve && g.serveWait == 0) g.serve(0);
            }
            g.advance(1 / 60);
            if (f % 120 == 0) {
              rows.add('$f,${g.phase.name},${g.score.p0},${g.score.p1},${g.score.s0},${g.score.s1},${g.rally},${f6(g.world.ball.x)},${f6(g.world.ball.y)},${f6(g.world.ball.z)}');
            }
          }
        });
        final why = '$kind seed $seed';
        final wantRows = (c['rows'] as List).cast<String>().map((r) {
          // The web joins points and sets as arrays ("a,b"); the same text comes out here.
          return r;
        }).toList();
        expect(rows, wantRows, reason: '$why rows');
        expect(got, (c['events'] as List).cast<String>(), reason: '$why events');
        final fin = c['final'] as Map<String, dynamic>;
        expect(g.phase.name, fin['phase'], reason: why);
        expect([g.score.p0, g.score.p1], fin['points'], reason: why);
        expect([g.score.s0, g.score.s1], fin['sets'], reason: why);
        expect(g.winner, fin['winner'], reason: why);
        expect([g.stats.players[0].hits, g.stats.players[1].hits], fin['hits'], reason: why);
        expect(g.stats.longestRally, fin['longest'], reason: why);
        expect(g.stats.rallies, fin['rallies'], reason: why);
      }
    });
  });
}

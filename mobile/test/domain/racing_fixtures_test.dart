import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/games/racing.dart';

double Function() seeded(int seed) {
  var x = seed & 0xFFFFFFFF;
  return () {
    x = (x * 1664525 + 1013904223) & 0xFFFFFFFF;
    return x / 4294967296;
  };
}

void main() {
  final data = jsonDecode(File('test/fixtures/racing.json').readAsStringSync()) as Map<String, dynamic>;

  test('scripted drives match the web engine frame by frame (position, speed, lives, traffic, events)', () {
    final runs = (data['runs'] as List).cast<Map<String, dynamic>>();
    expect(runs.length, 8);
    for (final run in runs) {
      final seed = run['seed'] as int;
      final r = Race(seeded(seed));
      final snaps = (run['snaps'] as List).cast<Map<String, dynamic>>();
      final want = (run['events'] as List).cast<String>();
      final got = <String>[];
      var s = 0;
      for (var f = 0; f < 60 * 40 && !r.over; f++) {
        final mode = seed % 3;
        if (mode == 0) {
          final next = (r.rows.where((w) => w.y > -0.9).toList()..sort((p, q) => p.y.compareTo(q.y))).firstOrNull;
          if (next != null) r.steer(laneX(next.to));
        } else {
          r.steer(laneX(((f / 50).floor() + seed) % 4) + (mode == 1 ? 0 : 0.5));
        }
        r.setNitro((f / 90).floor() % 3 == 0);
        final dt = f % 7 == 0 ? 1 / 30 : (f % 5 == 0 ? 0.0123 : 1 / 60);
        for (final e in r.advance(dt)) {
          got.add('$f:${e.type.name}${e.type == RaceEventType.crash ? e.livesLeft : ''}');
        }
        if (f % 30 == 0) {
          final w = snaps[s++];
          final why = 'seed $seed frame $f';
          expect(w['f'], f, reason: why);
          expect(r.x, closeTo((w['x'] as num).toDouble(), 1e-9), reason: why);
          expect(r.speed, closeTo((w['speed'] as num).toDouble(), 1e-9), reason: why);
          expect(r.distance, closeTo((w['distance'] as num).toDouble(), 1e-9), reason: why);
          expect(r.score, w['score'], reason: why);
          expect(r.lives, w['lives'], reason: why);
          expect(r.nitro, closeTo((w['nitro'] as num).toDouble(), 1e-9), reason: why);
          expect(r.cars.length, w['cars'], reason: why);
          expect(r.bolts.length, w['bolts'], reason: why);
          expect(r.safeLane, w['open'], reason: why);
        }
      }
      expect(s, snaps.length, reason: 'seed $seed snapshots');
      expect(got, want, reason: 'seed $seed events');
      expect(r.over, run['over'], reason: 'seed $seed');
    }
  });

  test('a driver who always takes the open lane survives two minutes', () {
    for (var seed = 1; seed <= 6; seed++) {
      final r = Race(seeded(seed));
      for (var t = 0; t < 60 * 120 && !r.over; t++) {
        final next = (r.rows.where((w) => w.y > -0.9).toList()..sort((p, q) => p.y.compareTo(q.y))).firstOrNull;
        if (next != null) r.steer(laneX(next.to));
        r.advance(1 / 60);
      }
      expect([seed, r.lives], [seed, 3]);
      expect(r.distance, greaterThan(500));
    }
  });

  test('a car that never moves is hit until the run ends, once', () {
    final r = Race(seeded(1));
    var overs = 0;
    for (var t = 0; t < 60 * 180 && !r.over; t++) {
      overs += r.advance(1 / 60).where((e) => e.type == RaceEventType.over).length;
    }
    expect(r.over, isTrue);
    expect(overs, 1);
    final d = r.distance;
    expect(r.advance(1), isEmpty);
    expect(r.distance, d);
  });

  test('a close pass scores a bonus, a bolt refills nitro, a hit costs a life', () {
    var r = Race(seeded(1));
    r.cars.add(Traffic(5, r.x + 0.7, 1, 0));
    var n = r.nitro;
    for (var t = 0; t < 60; t++) {
      r.advance(1 / 60);
    }
    expect(r.bonus, nearBonus);
    expect(r.nitro, greaterThan(n));

    r = Race(seeded(1))..nitro = 0.8;
    r.bolts.add(Bolt(9, r.x, 0.2));
    for (var t = 0; t < 18; t++) {
      r.advance(1 / 60);
    }
    expect(r.nitro, greaterThan(0.8));
    expect(r.nitro, lessThanOrEqualTo(1));

    r = Race(seeded(1));
    r.cars.add(Traffic(99, r.x, 1, 0));
    for (var t = 0; t < 60; t++) {
      r.advance(1 / 60);
    }
    expect(r.lives, 2);
    expect(r.invulnerable, isTrue);
    n = 0;
  });

  test('a long freeze is cut short and steering stays on the road', () {
    final r = Race(seeded(2))..advance(60);
    expect(r.distance, lessThan(topSpeed * 0.2));
    r.steer(-5);
    for (var t = 0; t < 120; t++) {
      r.advance(1 / 60);
    }
    expect(r.x, greaterThan(0));
    expect(r.x, lessThan(0.6));
  });
}

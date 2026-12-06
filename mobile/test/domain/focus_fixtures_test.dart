import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/focus.dart';

void main() {
  final d = jsonDecode(File('test/fixtures/focus_engine.json').readAsStringSync()) as Map<String, dynamic>;

  for (final sc in d['scenarios'] as List) {
    test('engine run: ${sc['name']}', () {
      ActiveTimer? t;
      var n = 0;
      for (final st in sc['steps'] as List) {
        n++;
        final s = st['step'] as Map<String, dynamic>;
        final now = s['now'] as int;
        final id = s['id'] as String?;
        FocusRecord? record;
        switch (s['op']) {
          case 'start':
            t = startTimer(cleanPlan(s['plan'])!, now, id!);
          case 'pause':
            t = pauseTimer(t!, now);
          case 'resume':
            t = resumeTimer(t!, now);
          case 'reset':
            t = resetTimer(t!, now, id!);
          case 'restart':
            t = restartTimer(t!, now, id!);
          case 'skipBreak':
            t = skipBreak(t!, now, id!);
          case 'finish':
            final r = finishPhase(t!, now, id!);
            t = r.next;
            record = r.record;
          case 'next':
            final r = nextSession(t!, now, id!);
            t = r.next;
            record = r.record;
          case 'stop':
            record = stopTimer(t!, now);
        }
        final why = '${sc['name']} step $n (${s['op']})';
        expect(t?.toJson(), st['timer'], reason: why);
        final wantRec = st['record'] as Map<String, dynamic>?;
        if (wantRec == null) {
          expect(record, isNull, reason: why);
        } else {
          expect(record, isNotNull, reason: why);
          expect(record!.id, wantRec['id'], reason: why);
          expect(record.kind.name, wantRec['kind'], reason: why);
          expect(record.status, wantRec['status'], reason: why);
          expect(record.startedAt.toIso8601String(), wantRec['startedAt'], reason: why);
          expect(record.endedAt.toIso8601String(), wantRec['endedAt'], reason: why);
          expect(record.focusSeconds, wantRec['focusSeconds'], reason: why);
          expect(record.plannedSeconds, wantRec['plannedSeconds'], reason: why);
        }
        final q = st['q'] as Map<String, dynamic>?;
        if (q != null) {
          expect(elapsedMs(t!, now), q['elapsed'], reason: why);
          expect(remainingMs(t, now), q['remaining'], reason: why);
          expect(progress(t, now), closeTo((q['progress'] as num).toDouble(), 1e-12), reason: why);
          expect(isRunning(t), q['running'], reason: why);
          expect(isFinished(t, now), q['finished'], reason: why);
          expect(endedAtMs(t), q['endedAt'], reason: why);
          expect(plannedMs(t), q['planned'], reason: why);
        }
      }
    });
  }

  test('cleanPlan matches the web', () {
    for (final c in d['plans'] as List) {
      expect(cleanPlan(c['input'])?.toJson(), c['expected'], reason: '${c['input']}');
    }
  });

  test('cleanActive matches the web', () {
    for (final c in d['actives'] as List) {
      expect(cleanActive(c['input'])?.toJson(), c['expected'], reason: '${c['input']}');
    }
  });

  test('clock and duration match the web', () {
    for (final c in d['clocks'] as List) {
      expect(clock(c['ms'] as int, up: c['round'] == 'up'), c['expected'], reason: '${c['ms']} ${c['round']}');
    }
    for (final c in d['durations'] as List) {
      expect(duration(c['sec'] as int), c['expected'], reason: '${c['sec']}');
    }
  });

  test('local day follows the phone calendar', () {
    final noon = DateTime(2026, 12, 6, 12).millisecondsSinceEpoch;
    expect(localDayOf(noon), '2026-12-06');
    final late = DateTime(2026, 1, 3, 23, 59).millisecondsSinceEpoch;
    expect(localDayOf(late), '2026-01-03');
  });
}

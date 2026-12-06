import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/practice_pick.dart';

void main() {
  final d = jsonDecode(File('test/fixtures/practice_pick.json').readAsStringSync()) as Map<String, dynamic>;
  final ids = List<String>.from(d['ids'] as List);
  final past = {
    for (final p in d['past'] as List)
      p['id'] as String: Past(lastCorrect: p['last'] == 'correct', times: p['times'] as int, reason: p['reason'] as String?, confidence: p['confidence'] as String?)
  };
  final bookmarks = Set<String>.from(d['bookmarks'] as List);
  final skipped = Set<String>.from(d['skipped'] as List);

  for (final f in d['filters'] as List) {
    test('filter ${f['filter']}', () => expect(applyFilter(ids, f['filter'] as String, past, bookmarks, skipped), f['expected']));
  }
  for (final s in d['shuffles'] as List) {
    test('shuffle seed ${s['seed']} n ${s['n']}', () {
      expect(shuffled(ids.take(s['n'] as int), mulberry32(s['seed'] as int)), s['expected']);
    });
  }
  for (final s in d['focused'] as List) {
    test('focused draw seed ${s['seed']} count ${s['count']} share ${s['share']}', () {
      final focus = Set<String>.from(s['focus'] as List);
      expect(focusedDraw(ids, s['count'] as int, focus.contains, mulberry32(s['seed'] as int), (s['share'] as num).toDouble()), s['expected']);
    });
  }
  for (final s in d['smart'] as List) {
    test('smart mix seed ${s['seed']} count ${s['count']}', () {
      List<String> l(String k) => List<String>.from(s['pools'][k] as List);
      final pools = SmartPools(due: l('due'), weak: l('weak'), fresh: l('fresh'), rest: l('rest'));
      List<String> pick(List<String> xs) => shuffled(xs, mulberry32(s['seed'] as int));
      expect(composeSmart(pools, s['count'] as int, pick), s['expected']);
      final focus = Set<String>.from(s['focus'] as List);
      expect(composeSmartFocused(pools, s['count'] as int, focus.contains, pick), s['expectedFocused']);
    });
  }
}

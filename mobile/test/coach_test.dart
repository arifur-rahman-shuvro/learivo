import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/coach.dart';

List<Map<String, dynamic>> _load(String name) =>
    (jsonDecode(File('test/fixtures/$name').readAsStringSync()) as List).cast<Map<String, dynamic>>();

void main() {
  test('words match the website exactly (compose)', () {
    final cases = _load('coach_compose.json');
    expect(cases.length, greaterThan(300));
    for (final c in cases) {
      final w = composeCoach(c['kind'] as String, c['tone'] as String, Map<String, String>.from(c['tokens'] as Map), c['seed'] as String, c['day'] as int);
      final want = c['out'] as Map<String, dynamic>;
      final label = '${c['kind']} ${c['tone']} day ${c['day']} seed ${c['seed']}';
      expect(w.title, want['title'], reason: label);
      expect(w.body, want['body'], reason: label);
      expect(w.voice, want['voice'], reason: label);
    }
  });

  test('decisions match the website exactly (decide)', () {
    final cases = _load('coach_decide.json');
    final kinds = <String>{};
    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      final got = decideCoach(CoachFacts.fromJson(c['facts'] as Map<String, dynamic>), DateTime.parse(c['nowIso'] as String));
      final want = c['out'] as Map<String, dynamic>?;
      if (want == null) {
        expect(got, isNull, reason: 'case $i should send nothing');
        continue;
      }
      expect(got, isNotNull, reason: 'case $i should send ${want['kind']}');
      kinds.add(got!.kind);
      expect(got.kind, want['kind'], reason: 'case $i');
      expect(got.go, want['go'], reason: 'case $i');
      expect(got.title, want['title'], reason: 'case $i');
      expect(got.body, want['body'], reason: 'case $i');
      expect(got.voice, want['voice'], reason: 'case $i');
      expect(got.tag, want['tag'], reason: 'case $i');
      expect(got.buttons.map((b) => '${b.action}:${b.title}').toList(), (want['buttons'] as List).map((b) => '${b['action']}:${b['title']}').toList(), reason: 'case $i');
    }
    expect(kinds, {'exam', 'streak', 'daily', 'revision', 'weak', 'comeback', 'weekly'});
  });
}

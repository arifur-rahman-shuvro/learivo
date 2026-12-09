import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/games/brain.dart';

/// The same generator as the fixture script: x = (x * 1664525 + 1013904223) mod 2^32.
double Function() seeded(int seed) {
  var x = seed & 0xFFFFFFFF;
  return () {
    x = (x * 1664525 + 1013904223) & 0xFFFFFFFF;
    return x / 4294967296;
  };
}

BrainQuestion question(Map<String, dynamic> j) {
  final answer = j['answer'] as Map<String, dynamic>;
  return BrainQuestion(
    id: j['id'] as String,
    qtype: j['qtype'] as String,
    stem: j['stem'] as String,
    explanation: j['explanation'] as String,
    path: List<String>.from(j['path'] as List),
    options: [
      for (final o in (answer['options'] as List?) ?? const [])
        (text: (o as Map)['text'] as String, correct: o['correct'] as bool),
    ],
  );
}

Item item(Map<String, dynamic> j) => Item(
      key: j['key'] as String,
      prompt: j['prompt'] as String,
      note: j['note'] as String?,
      noteAbove: j['noteAbove'] as bool,
      options: List<String>.from(j['options'] as List),
      correct: j['correct'] as int,
      explanation: j['explanation'] as String,
      area: j['area'] as String,
    );

Map<String, dynamic> slim(Item i) => {
      'key': i.key,
      'prompt': i.prompt,
      'note': i.note,
      'noteAbove': i.noteAbove,
      'options': i.options,
      'correct': i.correct,
      'explanation': i.explanation,
      'area': i.area,
    };

void main() {
  final data = jsonDecode(File('test/fixtures/brain.json').readAsStringSync()) as Map<String, dynamic>;
  final questions = [for (final q in data['questions'] as List) question(q as Map<String, dynamic>)];

  test('choice items match the web (eligibility, seeded shuffle, correct index, area)', () {
    expect([for (final i in choiceItems(questions, seeded(7))) slim(i)], jsonDecode(jsonEncode(data['choice'])));
  });

  test('true or false statements match the web (true/false questions and one true and one false claim per choice question)', () {
    expect([for (final i in statementItems(questions, seeded(11))) slim(i)], jsonDecode(jsonEncode(data['statements'])));
  });

  test('boss items repeat a small pool to be long enough', () {
    final pool = [for (final j in (data['scripts'] as List).first['items'] as List) item(j as Map<String, dynamic>)].take(3).toList();
    expect([for (final i in bossItems(pool)) i.key], List<String>.from(data['bossKeys'] as List));
  });

  for (final raw in data['scripts'] as List) {
    final sc = raw as Map<String, dynamic>;
    test('run: ${sc['name']} matches the web step by step', () {
      final r = sc['rules'] as Map<String, dynamic>;
      final rules = switch (r['kind']) {
        'streak' => const Rules.streak(),
        'boss' => Rules.boss(hp: r['hp'] as int, hearts: r['hearts'] as int),
        _ => Rules.count(r['limit'] as int),
      };
      var s = startRun([for (final i in sc['items'] as List) item(i as Map<String, dynamic>)], rules);
      final trace = sc['trace'] as List;
      final steps = sc['steps'] as List;
      for (var n = 0; n < steps.length; n++) {
        final step = steps[n];
        s = step == 'next' ? advanceRun(s) : pickAnswer(s, step as int, rules);
        final want = trace[n] as Map<String, dynamic>;
        final got = {
          'step': step,
          'index': s.index,
          'right': s.right,
          'wrong': s.wrong,
          'streak': s.streak,
          'best': s.best,
          'hp': s.hp,
          'hearts': s.hearts,
          'picked': s.picked,
          'over': s.over,
          'won': s.won,
        };
        expect(got, want, reason: 'step $n');
      }
      expect(runScore(s, rules), sc['score']);
      expect(totalItems(s, rules), sc['total']);
    });
  }
}

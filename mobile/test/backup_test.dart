import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/backup.dart';
import 'package:learivo/domain/backup_seal.dart';
import 'package:learivo/domain/js_json.dart';

String fixture(String n) => File('test/fixtures/$n').readAsStringSync();

void main() {
  test('jsJson writes the same text as the website for strings, numbers and nesting', () {
    expect(jsJson({'a': 1, 'b': 1.0, 'c': 0.25, 'd': -0.0, 'e': null, 'f': [true, false]}), '{"a":1,"b":1,"c":0.25,"d":0,"e":null,"f":[true,false]}');
    expect(jsJson('q"\\\n\t\u0001é—স'), '"q\\"\\\\\\n\\t\\u0001é—স"');
    expect(jsJson(String.fromCharCodes([0xd800])), '"\\ud800"');
    expect(jsJson('😀'), '"😀"');
  });

  test("the website's own file passes the integrity check", () {
    final r = checkIntegrity(fixture('backup_v3.json'));
    expect(r, isA<IntegrityOk>());
    expect((r as IntegrityOk).counts['attempts'], 1);
  });

  test('a changed word, a changed count and a cut-short file are all noticed', () {
    final edited = fixture('backup_v3.json').replaceFirst('Ischaemia', 'Ischemia');
    expect((checkIntegrity(edited) as IntegrityDamaged).reason, contains('changed or damaged'));
    final j = jsonDecode(fixture('backup_v3.json')) as Map<String, dynamic>;
    (j['notes'] as List).clear();
    expect((checkIntegrity(jsonEncode(j)) as IntegrityDamaged).reason, contains('cut short'));
    j.remove('manifest');
    expect(checkIntegrity(jsonEncode(j)), isA<IntegrityDamaged>());
    expect(checkIntegrity('not json'), isA<IntegrityNone>());
    expect(checkIntegrity(jsonEncode({'format': 'learivo-backup', 'version': 2})), isA<IntegrityNone>());
  });

  test('reading the website file gives every part', () {
    final p = parseBackup(fixture('backup_v3.json'), DateTime(2026, 12, 12));
    final b = p.backup!;
    expect(b.questions, hasLength(1));
    expect(b.notes.single.title, 'Ward "round"');
    expect(b.notes.single.body, 'line one\nline two\ttabbed');
    expect(b.flashcards.single.front, 'ECG lead I');
    expect(b.glossary.single.term, 'Ischaemia');
    expect(b.examTarget.date, '2027-06-01');
    expect(b.dailyGoal, 25);
    expect(b.cards.single.stability, 4.5);
    expect(b.exams.single.marksWrong, 0.25);
    expect(b.exams.single.rules.single.path, ['Anatomy']);
    final a = b.attempts.single;
    expect(a.items.single.snapshot['qtype'], 'sba');
    expect(a.items.single.response, {'choices': [0]});
    expect(a.items.single.confidence, 'sure');
    expect(b.collections.single.hashes, ['abc123']);
    expect(b.homeLayout, isNull);
  });

  test('writing it out again gives a file with the very same SHA-256 and the same data', () {
    final original = jsonDecode(fixture('backup_v3.json')) as Map<String, dynamic>;
    final b = parseBackup(fixture('backup_v3.json'), DateTime(2026, 12, 12)).backup!;
    final text = b.toFileText();
    expect(checkIntegrity(text), isA<IntegrityOk>());
    final again = jsonDecode(text) as Map<String, dynamic>;
    expect((again['manifest'] as Map)['sha256'], (original['manifest'] as Map)['sha256']);
    expect(again, original);
  });

  test('damaged entries are dropped quietly and a foreign file is refused', () {
    final dirty = jsonEncode({
      'format': 'learivo-backup',
      'version': 2,
      'dailyGoal': 9999,
      'examTarget': 'junk',
      'flashcards': [
        {'front': '', 'back': 'x'},
        {'front': 'ok', 'back': 'fine'}
      ],
      'glossary': [
        {'term': 'x' * 81, 'definition': 'd'},
        {'term': 'T', 'definition': 'D'}
      ],
      'notes': [
        {'title': ' ', 'body': ''},
        {'title': 'Keep', 'body': ''}
      ],
      'cards': [
        {'questionHash': 'h', 'card': {'state': 'weird', 'due': '2026-12-20T00:00:00Z'}},
        {'questionHash': 'h', 'card': {'state': 'new', 'due': 'not a date'}},
        {'questionHash': 'h', 'card': {'state': 'new', 'due': '2026-12-20T00:00:00Z'}},
      ],
      'exams': [
        {'title': 'No rules', 'rules': [{'path': ['A'], 'count': 0}]},
        {'title': '', 'rules': []},
      ],
      'attempts': [
        {'kind': 'practice', 'title': 'No items', 'startedAt': '2026-12-01T00:00:00Z', 'submittedAt': '2026-12-01T00:10:00Z', 'items': []},
      ],
      'collections': [
        {'name': '', 'hashes': []},
        {'name': 'Good', 'hashes': ['a', 1]},
      ],
    });
    final b = parseBackup(dirty, DateTime(2026, 12, 12)).backup!;
    expect(b.dailyGoal, 20);
    expect(b.examTarget.date, isNull);
    expect(b.flashcards.map((c) => c.front), ['ok']);
    expect(b.glossary.map((t) => t.term), ['T']);
    expect(b.notes.map((n) => n.title), ['Keep']);
    expect(b.cards, hasLength(1));
    expect(b.cards.single.stability, 0);
    expect(b.cards.single.difficulty, 5);
    expect(b.exams.single.title, 'No rules');
    expect(b.exams.single.rules, isEmpty);
    expect(b.attempts, isEmpty);
    expect(b.collections.single.hashes, ['a']);
    expect(parseBackup('{"format":"other"}').error, 'This file is not a Learivo backup.');
    expect(parseBackup('{"format":"learivo-backup","version":9}').error, 'This backup was made by a newer version.');
    expect(parseBackup('nope').error, 'This file is not a Learivo backup.');
  });

  test('the home layout is cleaned like the website does', () {
    final b = parseBackup(jsonEncode({'format': 'learivo-backup', 'version': 3, 'homeLayout': {'order': ['week', 'nope', 'week', 'goal'], 'hidden': ['exam', 'exam', 'zzz']}})).backup!;
    expect(b.homeLayout!['order'], ['week', 'goal', 'focus', 'features', 'numbers', 'weak', 'recent', 'exam']);
    expect(b.homeLayout!['hidden'], ['exam']);
  });

  test("the website's protected file opens with its passphrase, and a wrong one is refused", () async {
    final sealed = fixture('backup_v3_sealed.json');
    expect(isSealed(sealed), isTrue);
    expect(isSealed(fixture('backup_v3.json')), isFalse);
    final plain = await unseal(sealed, 'correct horse battery');
    expect(jsonDecode(plain), jsonDecode(fixture('backup_v3.json')));
    expect(checkIntegrity(plain), isA<IntegrityOk>());
    await expectLater(unseal(sealed, 'wrong passphrase'), throwsA(isA<WrongPassphrase>()));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a file protected here opens again here', () async {
    final text = fixture('backup_v3.json');
    final sealed = await seal(text, 'another long phrase');
    expect(isSealed(sealed), isTrue);
    expect(sealed.contains('Ischaemia'), isFalse);
    expect(await unseal(sealed, 'another long phrase'), text);
  }, timeout: const Timeout(Duration(minutes: 3)));
}

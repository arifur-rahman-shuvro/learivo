import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/cards.dart';

void main() {
  final d = jsonDecode(File('test/fixtures/cards.json').readAsStringSync()) as Map<String, dynamic>;
  final glossary = [for (final g in d['glossary'] as List) Term(g['id'] as String, g['term'] as String, g['definition'] as String)];

  for (final c in d['flashcards'] as List) {
    test('flashcard ${jsonEncode(c['input'])}', () {
      final want = c['expected'] as Map<String, dynamic>;
      try {
        final r = cleanFlashcard(c['input']['front'] as String, c['input']['back'] as String);
        expect(want['ok'], isTrue);
        expect(r.front, want['value']['front']);
        expect(r.back, want['value']['back']);
      } on FormatException catch (e) {
        expect(want['ok'], isFalse);
        expect(e.message, want['message']);
      }
    });
  }
  for (final c in d['terms'] as List) {
    test('term ${jsonEncode(c['input'])}', () {
      final want = c['expected'] as Map<String, dynamic>;
      try {
        final r = cleanTerm(c['input']['term'] as String, c['input']['definition'] as String);
        expect(want['ok'], isTrue);
        expect(r.term, want['value']['term']);
        expect(r.definition, want['value']['definition']);
      } on FormatException catch (e) {
        expect(want['ok'], isFalse);
        expect(e.message, want['message']);
      }
    });
  }
  test('sorted like the web', () {
    expect([for (final t in sortTerms(glossary)) t.id], d['sorted']);
  });
  for (final s in d['searches'] as List) {
    test('search "${s['query']}"', () {
      expect([for (final t in searchTerms(glossary, s['query'] as String)) t.id], s['expected']);
    });
  }
  for (final s in d['splits'] as List) {
    test('underline terms in "${s['text']}"', () {
      final got = [for (final p in splitByTerms(s['text'] as String, glossary)) {'text': p.text, 'term': p.term?.id}];
      expect(got, jsonDecode(jsonEncode(s['expected'])));
    });
  }
}

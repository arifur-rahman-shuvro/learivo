import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/import_export.dart';
import 'package:learivo/domain/md5.dart';

Object? load(String name) => jsonDecode(File('test/fixtures/$name').readAsStringSync());

ImportedQuestion fromJson(Map<String, dynamic> j) => ImportedQuestion(
      qtype: j['qtype'] as String,
      stem: j['stem'] as String,
      explanation: j['explanation'] as String,
      answer: Map<String, dynamic>.from(j['answer'] as Map),
      difficulty: j['difficulty'] as int?,
      source: j['source'] as String,
      institution: j['institution'] as String,
      examName: j['examName'] as String,
      examYear: j['examYear'] as int?,
      path: List<String>.from(j['path'] as List),
      tags: List<String>.from(j['tags'] as List),
    );

void main() {
  final hashes = load('hash.json') as Map<String, dynamic>;
  for (final c in hashes['md5'] as List) {
    test('md5 of "${(c['input'] as String).length > 20 ? (c['input'] as String).substring(0, 20) : c['input']}" (${(c['input'] as String).length} chars)', () {
      expect(md5Hex(c['input'] as String), c['expected']);
    });
  }
  test('md5 known vectors', () {
    expect(md5Hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
    expect(md5Hex('abc'), '900150983cd24fb0d6963f7d28e17f72');
  });
  for (final c in hashes['content'] as List) {
    test('content hash ${c['stem']} / ${c['qtype']}', () {
      expect(contentHash(c['stem'] as String, c['qtype'] as String), c['expected']);
    });
  }

  final cases = load('import.json') as List;
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i] as Map<String, dynamic>;
    test('import case $i matches the web app', () {
      final existing = {
        for (final e in (c['existing'] as List? ?? const [])) contentHash(e['stem'] as String, e['qtype'] as String)
      };
      final r = analyzeImport(c['content'] as String, c['format'] as String, existing);
      final want = c['expected'] as Map<String, dynamic>;
      expect(r.ok, want['ok']);
      if (!r.ok) {
        expect(r.message!.replaceAll(RegExp(r' \(line \d+, column \d+\)'), ''), want['message']);
        return;
      }
      expect(r.total, want['total']);
      expect(r.notice, want['notice']);
      expect([for (final x in r.rows) {'row': x.row, 'input': x.input.toJson(), 'duplicate': x.duplicate}],
          jsonDecode(jsonEncode(want['rows'])));
      expect([for (final e in r.errors) {'row': e.row, 'field': e.field, 'message': e.message}],
          jsonDecode(jsonEncode(want['errors'])));
    });
  }

  test('export matches the web app byte for byte, and what is exported imports back unchanged', () {
    final want = load('export.json') as Map<String, dynamic>;
    final qs = [for (final q in want['questions'] as List) fromJson(Map<String, dynamic>.from(q as Map))];
    expect(exportJson(qs), want['json']);
    expect(exportCsv(qs), want['csv']);
    expect(exportCsv(const []), want['emptyCsv']);

    for (final (format, text) in [('json', exportJson(qs)), ('csv', exportCsv(qs))]) {
      final back = analyzeImport(text, format, {});
      expect(back.errors, isEmpty, reason: format);
      // Importing trims the option text, as on the web, so compare against the trimmed question.
      String trimmed(ImportedQuestion q) => jsonEncode(q.toJson()).replaceAll('" leading space"', '"leading space"');
      expect([for (final r in back.rows) jsonEncode(r.input.toJson())], [for (final q in qs) trimmed(q)], reason: format);
    }
  });
}

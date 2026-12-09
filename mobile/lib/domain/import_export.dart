import 'dart:convert';

import 'md5.dart';
import 'similarity.dart';
import 'question_validation.dart';

// Port of src/modules/question-bank/domain/importExport.ts: the same files are accepted and
// the same problems are reported, so a file made on the web imports here and the other way round.
// Not ported: near-copy detection (only exact copies are found).

const maxImportRows = 5000;
const _kinds = ['subject', 'chapter', 'topic', 'subtopic'];
const _types = ['sba', 'single_choice', 'multi_select', 'true_false', 'fill_blank'];
const maxOptions = 5;

/// A validated question as imported and exported, with everything the web file carries.
class ImportedQuestion {
  const ImportedQuestion({
    required this.qtype,
    required this.stem,
    required this.explanation,
    required this.answer,
    required this.difficulty,
    required this.source,
    required this.institution,
    required this.examName,
    required this.examYear,
    required this.path,
    required this.tags,
  });
  final String qtype, stem, explanation, source, institution, examName;
  final Map<String, dynamic> answer;
  final int? difficulty, examYear;
  final List<String> path, tags;

  Map<String, dynamic> toJson() => {
        'qtype': qtype,
        'stem': stem,
        'explanation': explanation,
        'answer': answer,
        'difficulty': difficulty,
        'source': source,
        'institution': institution,
        'examName': examName,
        'examYear': examYear,
        'path': path,
        'tags': tags,
      };

  /// Fields this app does not keep yet.
  bool get hasUnkeptFields => institution.isNotEmpty || examName.isNotEmpty || examYear != null;
}

class ImportIssue {
  const ImportIssue(this.row, this.field, this.message);
  final int row;
  final String field, message;
}

class ImportRow {
  const ImportRow(this.row, this.input, this.duplicate, [this.similar]);
  final int row;
  final ImportedQuestion input;

  /// 'bank', 'file' or null.
  final String? duplicate;

  /// Not an exact copy, but says nearly the same as another question. Null when [duplicate] is set.
  final SimilarTo? similar;
}

class SimilarTo {
  const SimilarTo(this.from, this.stem, this.why);

  /// 'bank' or 'file'.
  final String from;
  final String stem, why;
}

class ImportReport {
  const ImportReport.fail(String this.message)
      : total = 0,
        rows = const [],
        errors = const [],
        notice = null;
  const ImportReport.ok({required this.total, required this.rows, required this.errors, this.notice}) : message = null;
  final String? message;
  final int total;
  final List<ImportRow> rows;
  final List<ImportIssue> errors;
  final String? notice;
  bool get ok => message == null;
}

// ---------- reading values leniently ----------

/// Like the web's `str`: nothing becomes '', everything else is text and trimmed.
String _str(Object? v) {
  if (v == null) return '';
  if (v is double && v.isFinite && v == v.truncateToDouble()) return v.toInt().toString();
  return '$v'.trim();
}

const _typeAliases = {
  'single_best_answer': 'sba',
  'true_or_false': 'true_false',
  'truefalse': 'true_false',
  'multiple_select': 'multi_select',
  'multiple_choice': 'multi_select',
  'fill_in_the_blank': 'fill_blank',
  'fill_in_blank': 'fill_blank',
};

String? _readType(Map<String, dynamic> raw) {
  final key = _str(raw['type'] ?? raw['qtype'] ?? raw['question_type']).toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
  if (_types.contains(key)) return key;
  return _typeAliases[key];
}

/// null = empty, nan = not a whole number (the web's NaN).
({int? value, bool bad}) _readInt(Object? v) {
  final s = _str(v);
  if (s.isEmpty) return (value: null, bad: false);
  final n = num.tryParse(s);
  if (n == null || !n.isFinite || n != n.truncate()) return (value: null, bad: true);
  return (value: n.toInt(), bad: false);
}

List<String> _splitList(Object? v, Pattern sep) {
  if (v is List) return [for (final x in v) _str(x)].where((s) => s.isNotEmpty).toList();
  return _str(v).split(sep).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
}

double _number(Object? v) {
  if (v is num) return v.toDouble();
  return double.tryParse(_str(v).isEmpty ? 'x' : _str(v)) ?? double.nan;
}

List<double> _readCorrectPositions(Object? v) {
  if (v is List) return [for (final x in v) _number(x)];
  if (v is num) return [v.toDouble()];
  return [for (final s in _splitList(v, RegExp(r'[;,]'))) _number(s)];
}

List<Map<String, dynamic>>? _readOptions(Map<String, dynamic> raw) {
  List<Object?>? items;
  if (raw['options'] is List) {
    items = raw['options'] as List<Object?>;
  } else {
    final cols = [for (var i = 1; i <= maxOptions; i++) _str(raw['option$i'] ?? raw['option_$i'])];
    var last = cols.length;
    while (last > 0 && cols[last - 1].isEmpty) {
      last--;
    }
    if (last > 0) items = cols.sublist(0, last);
  }
  if (items == null) return null;
  final positions = raw['correct'] == null ? <double>[] : _readCorrectPositions(raw['correct']);
  return [
    for (var i = 0; i < items.length; i++)
      if (items[i] is Map)
        {
          'text': _str((items[i] as Map)['text']),
          'correct': (items[i] as Map)['correct'] == true || positions.contains(i + 1.0),
        }
      else
        {'text': _str(items[i]), 'correct': positions.contains(i + 1.0)}
  ];
}

Map<String, dynamic> _readAnswer(String qtype, Map<String, dynamic> raw) {
  if (qtype == 'fill_blank') {
    if (raw['blanks'] is List) {
      return {
        'blanks': [
          for (final b in raw['blanks'] as List)
            if (b is List)
              {'accepted': [for (final x in b) _str(x)]}
            else if (b is Map)
              {'accepted': _splitList(b['accepted'], '|')}
            else
              {'accepted': _splitList(b, '|')}
        ]
      };
    }
    return {
      'blanks': [for (final b in _splitList(raw['answer'], ';')) {'accepted': _splitList(b, '|')}]
    };
  }
  return {'options': _readOptions(raw) ?? <Map<String, dynamic>>[]};
}

List<String> _readPath(Map<String, dynamic> raw, List<Issue> issues) {
  if (raw['path'] is List) {
    final p = [for (final x in raw['path'] as List) _str(x)].where((s) => s.isNotEmpty).toList();
    return p.length > 4 ? p.sublist(0, 4) : p;
  }
  final levels = [for (final k in _kinds) _str(raw[k])];
  final path = <String>[];
  for (var i = 0; i < levels.length; i++) {
    if (levels[i].isEmpty) continue;
    if (i > 0 && levels[i - 1].isEmpty) {
      issues.add(Issue(_kinds[i], '${_kinds[i - 1]} is empty but ${_kinds[i]} is given.'));
      continue;
    }
    path.add(levels[i]);
  }
  return path;
}

/// The web's schema rules for the fields the core validator does not cover (zod messages).
List<Issue> _extraIssues(Map<String, dynamic> c) {
  final out = <Issue>[];
  void maxChars(String field, String v, int max) {
    if (v.trim().length > max) out.add(Issue(field, 'Too big: expected string to have <=$max characters'));
  }

  maxChars('institution', c['institution'] as String, 200);
  maxChars('examName', c['examName'] as String, 200);
  final y = c['examYear'] as int?;
  if (y != null && y < 1900) out.add(const Issue('examYear', 'Too small: expected number to be >=1900'));
  if (y != null && y > 2100) out.add(const Issue('examYear', 'Too big: expected number to be <=2100'));
  final path = c['path'] as List<String>;
  if (path.any((p) => p.length > 120)) out.add(const Issue('path', 'Too big: expected string to have <=120 characters'));
  final tags = c['tags'] as List<String>;
  if (tags.length > 30) {
    out.add(const Issue('tags', 'Too big: expected array to have <=30 items'));
  } else if (tags.any((t) => t.length > 40)) {
    out.add(const Issue('tags', 'Too big: expected string to have <=40 characters'));
  }
  return out;
}

/// Turns one record into a validated question, or a list of problems.
({ImportedQuestion? input, List<ImportIssue> errors}) rawToQuestion(Map<String, dynamic> raw, int row) {
  final issues = <Issue>[];
  final qtype = _readType(raw);
  if (qtype == null) {
    return (input: null, errors: [ImportIssue(row, 'type', 'Type must be one of: ${_types.join(', ')}.')]);
  }
  final year = _readInt(raw['examYear'] ?? raw['exam_year']);
  final difficulty = _readInt(raw['difficulty']);
  if (year.bad) issues.add(const Issue('examYear', 'Exam year must be a whole number.'));
  if (difficulty.bad) issues.add(const Issue('difficulty', 'Difficulty must be 1 to 5.'));

  final candidate = <String, dynamic>{
    'qtype': qtype,
    'stem': _str(raw['stem'] ?? raw['question']),
    'explanation': _str(raw['explanation']),
    'answer': _readAnswer(qtype, raw),
    'difficulty': difficulty.value,
    'source': _str(raw['source']),
    'institution': _str(raw['institution']),
    'examName': _str(raw['examName'] ?? raw['exam_name']),
    'examYear': year.value,
    'path': _readPath(raw, issues),
    'tags': _splitList(raw['tags'], ';'),
  };

  final core = validateQuestion(candidate);
  final extra = _extraIssues(candidate);
  if (!core.isOk) {
    final shape = core.issues.where((i) => i.field != 'answer').toList();
    // The web checks every field first and the answer only when those pass.
    if (shape.isNotEmpty) {
      issues.addAll(shape);
      issues.addAll(extra);
    } else {
      issues.addAll(extra.isNotEmpty ? extra : core.issues);
    }
  } else {
    issues.addAll(extra);
  }
  if (issues.isNotEmpty) {
    return (input: null, errors: [for (final i in issues) ImportIssue(row, i.field, i.message)]);
  }
  final v = core.value!;
  return (
    input: ImportedQuestion(
      qtype: v.qtype,
      stem: v.stem,
      explanation: v.explanation,
      answer: v.answer,
      difficulty: v.difficulty,
      source: v.source,
      institution: (candidate['institution'] as String),
      examName: (candidate['examName'] as String),
      examYear: year.value,
      path: candidate['path'] as List<String>,
      tags: candidate['tags'] as List<String>,
    ),
    errors: const [],
  );
}

// ---------- parsing a file ----------

String _stripBom(String s) => s.isNotEmpty && s.codeUnitAt(0) == 0xfeff ? s.substring(1) : s;

String _unescapeFormula(String s) => RegExp(r'^' "'" r'[=+\-@\t\r]').hasMatch(s) ? s.substring(1) : s;

String _errorPlace(String text, Object error) {
  if (error is FormatException && error.offset != null) {
    final pos = error.offset!.clamp(0, text.length);
    final before = text.substring(0, pos);
    final line = '\n'.allMatches(before).length + 1;
    final column = before.length - before.lastIndexOf('\n');
    return ' (line $line, column $column)';
  }
  return '';
}

({bool ok, Object? data, String? notice, String? message}) _parseLooseJson(String text) {
  try {
    return (ok: true, data: jsonDecode(text), notice: null, message: null);
  } catch (first) {
    final fenced = RegExp(r'```[a-zA-Z]*[ \t]*\r?\n?([\s\S]*?)```').firstMatch(text);
    final inner = (fenced != null ? fenced.group(1)! : text).trim();
    final start = inner.indexOf(RegExp(r'[\[{]'));
    final end = [inner.lastIndexOf(']'), inner.lastIndexOf('}')].reduce((a, b) => a > b ? a : b);
    if (start != -1 && end > start) {
      try {
        final data = jsonDecode(inner.substring(start, end + 1));
        return (
          ok: true,
          data: data,
          notice: fenced != null
              ? 'Removed the code block markers around the JSON.'
              : 'Ignored the text before or after the JSON.',
          message: null
        );
      } catch (_) {}
    }
    return (
      ok: false,
      data: null,
      notice: null,
      message: 'This is not valid JSON${_errorPlace(text, first)}. Check for a missing comma, quote or bracket.'
    );
  }
}

/// Rows of cells (RFC 4180: quotes, doubled quotes, line breaks inside quotes).
List<List<String>> parseCsvRows(String text) {
  // Comma is the usual separator; a tab or semicolon file is read too.
  final firstLine = text.split(RegExp(r'\r?\n')).first;
  var sep = ',';
  if (!firstLine.contains(',')) {
    if (firstLine.contains('\t')) {
      sep = '\t';
    } else if (firstLine.contains(';')) {
      sep = ';';
    }
  }
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;
  var i = 0;
  while (i < text.length) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"' && cell.isEmpty) {
      inQuotes = true;
    } else if (ch == sep) {
      row.add(cell.toString());
      cell.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = <String>[];
    } else {
      cell.write(ch);
    }
    i++;
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    rows.add(row);
  }
  return rows;
}

({bool ok, List<({int row, Map<String, dynamic> raw})> records, String? notice, String? message}) parseImportFile(
    String content, String format) {
  const none = <({int row, Map<String, dynamic> raw})>[];
  ({bool ok, List<({int row, Map<String, dynamic> raw})> records, String? notice, String? message}) fail(String m) =>
      (ok: false, records: none, notice: null, message: m);
  final text = _stripBom(content);
  if (text.trim().isEmpty) return fail('The file is empty.');

  if (format == 'json') {
    final parsed = _parseLooseJson(text);
    if (!parsed.ok) return fail(parsed.message!);
    final data = parsed.data;
    final obj = data is Map ? Map<String, dynamic>.from(data) : null;
    final single = obj != null && (obj.containsKey('stem') || obj.containsKey('question'));
    final list = data is List ? data : (single ? [data] : obj?['questions']);
    if (list is! List) return fail('Expected a list of questions, or an object with a "questions" list.');
    if (list.isEmpty) return fail('The list has no questions in it.');
    if (list.length > maxImportRows) {
      return fail('This file has ${list.length} questions. Import up to $maxImportRows at a time.');
    }
    return (
      ok: true,
      notice: parsed.notice,
      message: null,
      records: [
        for (var i = 0; i < list.length; i++)
          (row: i + 1, raw: list[i] is Map ? Map<String, dynamic>.from(list[i] as Map) : <String, dynamic>{})
      ],
    );
  }

  final all = parseCsvRows(text);
  if (all.isEmpty) return fail('No rows were found. The first line must be the column names.');
  final header = [for (final h in all.first) h.trim().toLowerCase()];
  final records = <({int row, Map<String, dynamic> raw})>[];
  for (var i = 1; i < all.length; i++) {
    final cells = all[i];
    final raw = <String, dynamic>{};
    for (var c = 0; c < header.length && c < cells.length; c++) {
      raw[header[c]] = _unescapeFormula(cells[c]);
    }
    if (raw.values.any((v) => '$v'.trim().isNotEmpty)) records.add((row: i + 1, raw: raw));
  }
  if (records.isEmpty) return fail('No rows were found. The first line must be the column names.');
  if (records.length > maxImportRows) {
    return fail('This file has ${records.length} rows. Import up to $maxImportRows at a time.');
  }
  return (ok: true, records: records, notice: null, message: null);
}

/// Reads, validates and compares a file with the existing bank. Exact copies are found by hash; when
/// [existing] is given, near copies (same wording apart from small changes) are flagged too.
ImportReport analyzeImport(String content, String format, Set<String> existingHashes, [List<SimilarityItem>? existing]) {
  final file = parseImportFile(content, format);
  if (!file.ok) return ImportReport.fail(file.message!);
  final rows = <ImportRow>[];
  final errors = <ImportIssue>[];
  final seen = <String>{};
  for (final rec in file.records) {
    final r = rawToQuestion(rec.raw, rec.row);
    if (r.input == null) {
      errors.addAll(r.errors);
      continue;
    }
    final hash = contentHash(r.input!.stem, r.input!.qtype);
    final dup = existingHashes.contains(hash) ? 'bank' : (seen.contains(hash) ? 'file' : null);
    seen.add(hash);
    rows.add(ImportRow(rec.row, r.input!, dup));
  }
  return ImportReport.ok(total: file.records.length, rows: _markSimilar(rows, existing), errors: errors, notice: file.notice);
}

/// Flags rows that nearly match a question in the bank, or an earlier row of the same file.
List<ImportRow> _markSimilar(List<ImportRow> rows, List<SimilarityItem>? existing) {
  final mine = [
    for (var i = 0; i < rows.length; i++)
      SimilarityItem(id: 'import:$i', stem: rows[i].input.stem, qtype: rows[i].input.qtype, options: optionTexts(rows[i].input.answer)),
  ];
  final bank = existing != null && existing.isNotEmpty ? SimilarityIndex(existing) : null;
  final file = SimilarityIndex(mine);
  return [
    for (var i = 0; i < rows.length; i++)
      () {
        final r = rows[i];
        if (r.duplicate != null) return r;
        final inBank = bank?.matches(mine[i]);
        if (inBank != null && inBank.isNotEmpty) {
          return ImportRow(r.row, r.input, null, SimilarTo('bank', inBank.first.item.stem, inBank.first.match.why));
        }
        for (final h in file.matches(mine[i])) {
          if (int.parse(h.item.id.substring(7)) < i) return ImportRow(r.row, r.input, null, SimilarTo('file', h.item.stem, h.match.why));
        }
        return r;
      }(),
  ];
}

// ---------- export ----------

Map<String, dynamic> questionToRecord(ImportedQuestion q) {
  final rec = <String, dynamic>{'type': q.qtype, 'stem': q.stem, 'explanation': q.explanation};
  if (q.answer.containsKey('options')) rec['options'] = q.answer['options'];
  if (q.answer.containsKey('blanks')) {
    rec['blanks'] = [for (final b in q.answer['blanks'] as List) (b as Map)['accepted']];
  }
  for (var i = 0; i < _kinds.length; i++) {
    if (i < q.path.length && q.path[i].isNotEmpty) rec[_kinds[i]] = q.path[i];
  }
  rec['difficulty'] = q.difficulty;
  rec['tags'] = q.tags;
  rec['source'] = q.source;
  rec['institution'] = q.institution;
  rec['examName'] = q.examName;
  rec['examYear'] = q.examYear;
  return rec;
}

String exportJson(List<ImportedQuestion> questions) => const JsonEncoder.withIndent('  ').convert({
      'format': 'learivo-questions',
      'version': 1,
      'questions': [for (final q in questions) questionToRecord(q)],
    });

const _csvColumns = [
  'type',
  'stem',
  'explanation',
  'option1',
  'option2',
  'option3',
  'option4',
  'option5',
  'correct',
  'answer',
  'difficulty',
  'subject',
  'chapter',
  'topic',
  'subtopic',
  'tags',
  'source',
  'institution',
  'exam_name',
  'exam_year',
];

String _csvCell(Object? v) {
  if (v == null) return '';
  var s = '$v';
  var quote = false;
  if (v is String && RegExp(r'^[=+\-@\t\r].*$').hasMatch(s)) {
    s = "'$s";
    quote = true;
  }
  final escaped = s.replaceAll('"', '""');
  quote = quote ||
      escaped.contains('\r') ||
      escaped.contains('\n') ||
      escaped.contains('"') ||
      escaped.contains('﻿') ||
      escaped.contains(',') ||
      escaped.startsWith(' ') ||
      escaped.endsWith(' ');
  return quote ? '"$escaped"' : escaped;
}

String exportCsv(List<ImportedQuestion> questions) {
  final lines = <String>[_csvColumns.map(_csvCell).join(',')];
  for (final q in questions) {
    final cells = <String, Object?>{for (final c in _csvColumns) c: ''};
    cells['type'] = q.qtype;
    cells['stem'] = q.stem;
    cells['explanation'] = q.explanation;
    final a = q.answer;
    if (a.containsKey('options')) {
      final opts = a['options'] as List;
      for (var i = 0; i < opts.length; i++) {
        cells['option${i + 1}'] = (opts[i] as Map)['text'];
      }
      cells['correct'] = [for (var i = 0; i < opts.length; i++) if ((opts[i] as Map)['correct'] == true) i + 1].join(';');
    } else {
      cells['answer'] = [for (final b in a['blanks'] as List) ((b as Map)['accepted'] as List).join('|')].join(';');
    }
    cells['difficulty'] = q.difficulty ?? '';
    for (var i = 0; i < _kinds.length; i++) {
      cells[_kinds[i]] = i < q.path.length ? q.path[i] : '';
    }
    cells['tags'] = q.tags.join(';');
    cells['source'] = q.source;
    cells['institution'] = q.institution;
    cells['exam_name'] = q.examName;
    cells['exam_year'] = q.examYear ?? '';
    lines.add(_csvColumns.map((c) => _csvCell(cells[c])).join(','));
  }
  // The web's CSV writer ends the header line when there are no rows.
  return questions.isEmpty ? '${lines.first}\r\n' : lines.join('\r\n');
}

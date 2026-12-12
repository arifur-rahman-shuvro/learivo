import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'goals.dart';
import 'js_json.dart';
import 'question_validation.dart';

// Port of src/account/backup/backupData.ts (file format "learivo-backup", versions 1 to 3). The same
// file opens on the website and on the phone. Reading is forgiving (bad entries are dropped quietly),
// writing is exact, and a version 3 file carries counts and a SHA-256 so damage can be noticed.

const backupFormat = 'learivo-backup';
const defaultGoal = 20;
const counted = ['questions', 'notes', 'bookmarks', 'flashcards', 'glossary', 'cards', 'exams', 'attempts', 'collections'];

const mistakeReasons = ['careless', 'not_known', 'mixed_up', 'guessed'];
const confidences = ['sure', 'unsure', 'guess'];
const verdicts = ['correct', 'partial', 'wrong', 'unanswered'];
const homeSections = ['focus', 'features', 'goal', 'numbers', 'week', 'weak', 'recent', 'exam'];

class BackupNote {
  const BackupNote(this.questionHash, this.title, this.body);
  final String? questionHash;
  final String title, body;
  Map<String, dynamic> toJson() => {'questionHash': questionHash, 'title': title, 'body': body};
}

class BackupFlashcard {
  const BackupFlashcard(this.front, this.back);
  final String front, back;
  Map<String, dynamic> toJson() => {'front': front, 'back': back};
}

class BackupTerm {
  const BackupTerm(this.term, this.definition);
  final String term, definition;
  Map<String, dynamic> toJson() => {'term': term, 'definition': definition};
}

class BackupCard {
  const BackupCard({required this.questionHash, required this.state, required this.due, required this.stability, required this.difficulty, required this.reps, required this.lapses, required this.lastReview});
  final String questionHash, state, due;
  final num stability, difficulty;
  final int reps, lapses;
  final String? lastReview;
  Map<String, dynamic> toJson() => {
        'questionHash': questionHash,
        'card': {'state': state, 'due': due, 'stability': stability, 'difficulty': difficulty, 'reps': reps, 'lapses': lapses, 'lastReview': lastReview},
      };
}

class BackupExamRule {
  const BackupExamRule(this.path, this.count);
  final List<String> path;
  final int count;
}

class BackupExam {
  const BackupExam({required this.title, required this.instructions, required this.timeLimitSec, required this.marksCorrect, required this.marksWrong, required this.randomize, required this.rules});
  final String title, instructions;
  final int? timeLimitSec;
  final num marksCorrect, marksWrong;
  final bool randomize;
  final List<BackupExamRule> rules;
  Map<String, dynamic> toJson() => {
        'title': title,
        'instructions': instructions,
        'timeLimitSec': timeLimitSec,
        'marksCorrect': marksCorrect,
        'marksWrong': marksWrong,
        'randomize': randomize,
        'rules': [for (final r in rules) {'path': r.path, 'count': r.count}],
      };
}

class BackupItem {
  const BackupItem({required this.questionHash, required this.snapshot, required this.response, required this.flagged, required this.seconds, required this.mistakeReason, required this.confidence, required this.verdict, required this.credit, required this.marks});
  final String? questionHash;

  /// qtype, stem, explanation, answer, difficulty, path.
  final Map<String, dynamic> snapshot;
  final Map<String, dynamic>? response;
  final bool flagged;
  final int seconds;
  final String? mistakeReason, confidence, verdict;
  final num credit, marks;
  Map<String, dynamic> toJson() => {
        'questionHash': questionHash,
        'snapshot': snapshot,
        'response': response,
        'flagged': flagged,
        'seconds': seconds,
        'mistakeReason': mistakeReason,
        'confidence': confidence,
        'verdict': verdict,
        'credit': credit,
        'marks': marks,
      };
}

class BackupAttempt {
  const BackupAttempt({required this.kind, required this.title, required this.examTitle, required this.instantFeedback, required this.timeLimitSec, required this.marksCorrect, required this.marksWrong, required this.startedAt, required this.submittedAt, required this.secondsSpent, required this.items});
  final String kind, title, startedAt, submittedAt;
  final String? examTitle;
  final bool instantFeedback;
  final int? timeLimitSec;
  final num marksCorrect, marksWrong;
  final int secondsSpent;
  final List<BackupItem> items;
  Map<String, dynamic> toJson() => {
        'kind': kind,
        'title': title,
        'examTitle': examTitle,
        'instantFeedback': instantFeedback,
        'timeLimitSec': timeLimitSec,
        'marksCorrect': marksCorrect,
        'marksWrong': marksWrong,
        'startedAt': startedAt,
        'submittedAt': submittedAt,
        'secondsSpent': secondsSpent,
        'items': [for (final i in items) i.toJson()],
      };
}

class BackupCollection {
  const BackupCollection(this.name, this.hashes);
  final String name;
  final List<String> hashes;
  Map<String, dynamic> toJson() => {'name': name, 'hashes': hashes};
}

class Backup {
  const Backup({
    required this.createdAt,
    required this.questions,
    required this.notes,
    required this.bookmarks,
    required this.flashcards,
    required this.glossary,
    required this.examTarget,
    required this.dailyGoal,
    required this.cards,
    required this.exams,
    required this.attempts,
    required this.collections,
    required this.homeLayout,
  });
  final String createdAt;

  /// Question records exactly as in a question file; the import code reads them.
  final List<Map<String, dynamic>> questions;
  final List<BackupNote> notes;
  final List<String> bookmarks;
  final List<BackupFlashcard> flashcards;
  final List<BackupTerm> glossary;
  final ExamTarget examTarget;
  final int dailyGoal;
  final List<BackupCard> cards;
  final List<BackupExam> exams;
  final List<BackupAttempt> attempts;
  final List<BackupCollection> collections;

  /// {order, hidden}, or null when the layout was never changed. Carried along so a backup made on
  /// the web keeps it when the phone writes it out again; the phone has no Home layout yet.
  final Map<String, dynamic>? homeLayout;

  /// The data in the order the website writes it, without the manifest.
  Map<String, dynamic> toBody() => {
        'format': backupFormat,
        'version': 3,
        'createdAt': createdAt,
        'questions': questions,
        'notes': [for (final n in notes) n.toJson()],
        'bookmarks': bookmarks,
        'flashcards': [for (final c in flashcards) c.toJson()],
        'glossary': [for (final t in glossary) t.toJson()],
        'examTarget': {'title': examTarget.title, 'date': examTarget.date, 'subjectIds': examTarget.subjectIds},
        'dailyGoal': dailyGoal,
        'cards': [for (final c in cards) c.toJson()],
        'exams': [for (final e in exams) e.toJson()],
        'attempts': [for (final a in attempts) a.toJson()],
        'collections': [for (final c in collections) c.toJson()],
        'homeLayout': homeLayout,
      };

  /// The finished file text: the data plus its manifest (counts and SHA-256).
  String toFileText() {
    final body = toBody();
    final counts = {for (final k in counted) k: (body[k] as List).length};
    final sha = sha256.convert(utf8.encode(jsJson(body))).toString();
    return const JsonEncoder.withIndent('  ').convert({...body, 'manifest': {'schema': 3, 'counts': counts, 'sha256': sha}});
  }
}

// ---------- integrity ----------

sealed class Integrity {
  const Integrity();
}

/// An older file: nothing to check against.
class IntegrityNone extends Integrity {
  const IntegrityNone();
}

class IntegrityOk extends Integrity {
  const IntegrityOk(this.counts);
  final Map<String, int> counts;
}

class IntegrityDamaged extends Integrity {
  const IntegrityDamaged(this.reason);
  final String reason;
}

Map<String, dynamic> _obj(Object? v) => v is Map ? {for (final e in v.entries) '${e.key}': e.value} : <String, dynamic>{};
List<dynamic> _list(Object? v) => v is List ? v : const [];

/// Checks a version 3 file against its own manifest: record counts first, then SHA-256.
Integrity checkIntegrity(String text) {
  Object? raw;
  try {
    raw = jsonDecode(text);
  } catch (_) {
    return const IntegrityNone();
  }
  final o = _obj(raw);
  if (o['version'] != 3) return const IntegrityNone();
  final m = _obj(o['manifest']);
  final counts = _obj(m['counts']);
  if (m['schema'] != 3 || m['sha256'] is! String) return const IntegrityDamaged('The file has no valid manifest.');
  for (final k in counted) {
    final declared = counts[k];
    if (declared is! num || declared != _list(o[k]).length) {
      return IntegrityDamaged('The file says it holds ${declared ?? 'undefined'} $k, but ${_list(o[k]).length} are in it. It may be cut short.');
    }
  }
  final data = Map.of(_obj(raw))..remove('manifest');
  if (sha256.convert(utf8.encode(jsJson(data))).toString() != m['sha256']) {
    return const IntegrityDamaged('The file was changed or damaged after it was saved.');
  }
  return IntegrityOk({for (final k in counted) k: (counts[k] as num).toInt()});
}

// ---------- reading ----------

class ParsedBackup {
  const ParsedBackup.ok(Backup this.backup) : error = null;
  const ParsedBackup.fail(String this.error) : backup = null;
  final Backup? backup;
  final String? error;
}

String? _str(Object? v, int max) => v is String && v.trim().isNotEmpty && v.length <= max ? v : null;

num _num(Object? v, num min, num max, num fallback) => v is num && v.isFinite && v >= min && v <= max ? v : fallback;

String? _when(Object? v) => v is String && DateTime.tryParse(v) != null ? v : null;

int _round(num n) => n.round();

BackupExam? _cleanExam(Object? raw) {
  final x = _obj(raw);
  final title = _str(x['title'], 120);
  if (title == null) return null;
  final rules = <BackupExamRule>[];
  for (final r in _list(x['rules'])) {
    final y = _obj(r);
    final path = [for (final p in _list(y['path'])) if (p is String) p];
    final count = _num(y['count'], 1, 500, 0);
    if (count > 0) rules.add(BackupExamRule(path, _round(count)));
  }
  final limit = x['timeLimitSec'] == null ? null : _num(x['timeLimitSec'], 60, 86400, 0);
  return BackupExam(
    title: title,
    instructions: x['instructions'] is String ? (x['instructions'] as String).substring(0, (x['instructions'] as String).length.clamp(0, 2000)) : '',
    timeLimitSec: (limit == null || limit == 0) ? null : limit.toInt(),
    marksCorrect: _num(x['marksCorrect'], 0, 100, 1),
    marksWrong: _num(x['marksWrong'], 0, 100, 0),
    randomize: x['randomize'] == true,
    rules: rules,
  );
}

BackupCard? _cleanCard(Object? raw) {
  final x = _obj(raw);
  final c = _obj(x['card']);
  final due = _when(c['due']);
  if (x['questionHash'] is! String || due == null) return null;
  if (c['state'] != 'new' && c['state'] != 'review') return null;
  return BackupCard(
    questionHash: x['questionHash'] as String,
    state: c['state'] as String,
    due: due,
    stability: _num(c['stability'], 0, 100000, 0),
    difficulty: _num(c['difficulty'], 0, 100, 5),
    reps: _round(_num(c['reps'], 0, 100000, 0)),
    lapses: _round(_num(c['lapses'], 0, 100000, 0)),
    lastReview: _when(c['lastReview']),
  );
}

Map<String, dynamic>? _cleanResponse(Object? v) {
  final r = _obj(v);
  final choices = r['choices'];
  if (choices is List && choices.every((n) => n is int && n >= 0 && n < 20)) return {'choices': choices};
  final marks = r['marks'];
  if (marks is List && marks.length <= 20 && marks.every((m) => m == null || m is bool)) return {'marks': marks};
  final blanks = r['blanks'];
  if (blanks is List && blanks.length <= 10 && blanks.every((b) => b is String && b.length <= 500)) return {'blanks': blanks};
  return null;
}

BackupItem? _cleanItem(Object? raw) {
  final x = _obj(raw);
  final s = _obj(x['snapshot']);
  // The frozen question goes through the same checks as an imported one, so grading never meets a broken answer.
  final v = validateQuestion({'qtype': s['qtype'], 'stem': s['stem'], 'explanation': s['explanation'], 'answer': s['answer'], 'difficulty': s['difficulty'], 'path': s['path'], 'tags': const []});
  if (!v.isOk) return null;
  final q = v.value!;
  final path = s['path'];
  return BackupItem(
    questionHash: x['questionHash'] is String ? x['questionHash'] as String : null,
    snapshot: {
      'qtype': q.qtype,
      'stem': q.stem,
      'explanation': q.explanation,
      'answer': q.answer,
      'difficulty': q.difficulty,
      'path': [if (path is List) for (final p in path) if (p is String && p.trim().isNotEmpty) p.trim()],
    },
    response: _cleanResponse(x['response']),
    flagged: x['flagged'] == true,
    seconds: _round(_num(x['seconds'], 0, 86400, 0)),
    mistakeReason: mistakeReasons.contains(x['mistakeReason']) ? x['mistakeReason'] as String : null,
    confidence: confidences.contains(x['confidence']) ? x['confidence'] as String : null,
    verdict: verdicts.contains(x['verdict']) ? x['verdict'] as String : null,
    credit: _num(x['credit'], 0, 1, 0),
    marks: _num(x['marks'], -100, 100, 0),
  );
}

BackupAttempt? _cleanAttempt(Object? raw) {
  final x = _obj(raw);
  final title = _str(x['title'], 120);
  final startedAt = _when(x['startedAt']);
  final submittedAt = _when(x['submittedAt']);
  if (title == null || startedAt == null || submittedAt == null) return null;
  if (x['kind'] != 'practice' && x['kind'] != 'exam') return null;
  final items = _list(x['items']).take(500).map(_cleanItem).toList();
  if (items.isEmpty || items.any((i) => i == null)) return null;
  final limit = x['timeLimitSec'] == null ? null : _num(x['timeLimitSec'], 60, 86400, 0);
  return BackupAttempt(
    kind: x['kind'] as String,
    title: title,
    examTitle: x['examTitle'] is String ? x['examTitle'] as String : null,
    instantFeedback: x['instantFeedback'] == true,
    timeLimitSec: (limit == null || limit == 0) ? null : limit.toInt(),
    marksCorrect: _num(x['marksCorrect'], 0, 100, 1),
    marksWrong: _num(x['marksWrong'], 0, 100, 0),
    startedAt: startedAt,
    submittedAt: submittedAt,
    secondsSpent: _round(_num(x['secondsSpent'], 0, 86400 * 7, 0)),
    items: [for (final i in items) i!],
  );
}

Map<String, dynamic> cleanHomeLayout(Object? raw) {
  final o = _obj(raw);
  final order = <String>[];
  for (final id in _list(o['order'])) {
    if (homeSections.contains(id) && !order.contains(id)) order.add(id as String);
  }
  for (final id in homeSections) {
    if (!order.contains(id)) order.add(id);
  }
  final hidden = <String>[];
  for (final id in _list(o['hidden'])) {
    if (homeSections.contains(id) && !hidden.contains(id)) hidden.add(id as String);
  }
  return {'order': order, 'hidden': hidden};
}

/// Reads a backup file. Anything unusable is dropped quietly; a file that is not a backup is refused.
ParsedBackup parseBackup(String text, [DateTime? now]) {
  Object? raw;
  try {
    raw = jsonDecode(text);
  } catch (_) {
    return const ParsedBackup.fail('This file is not a Learivo backup.');
  }
  final o = _obj(raw);
  if (o['format'] != backupFormat) return const ParsedBackup.fail('This file is not a Learivo backup.');
  if (o['version'] != 1 && o['version'] != 2 && o['version'] != 3) return const ParsedBackup.fail('This backup was made by a newer version.');

  final flashcards = <BackupFlashcard>[];
  for (final c in _list(o['flashcards'])) {
    final x = _obj(c);
    final front = _str(x['front'], 2000), back = _str(x['back'], 5000);
    if (front != null && back != null) flashcards.add(BackupFlashcard(front, back));
  }
  final glossary = <BackupTerm>[];
  for (final t in _list(o['glossary'])) {
    final x = _obj(t);
    final term = _str(x['term'], 80), def = _str(x['definition'], 2000);
    if (term != null && def != null) glossary.add(BackupTerm(term, def));
  }
  final notes = <BackupNote>[];
  for (final n in _list(o['notes'])) {
    final x = _obj(n);
    final body = x['body'] is String ? x['body'] as String : '';
    final title = x['title'] is String ? x['title'] as String : '';
    if (body.trim().isEmpty && title.trim().isEmpty) continue;
    notes.add(BackupNote(x['questionHash'] is String ? x['questionHash'] as String : null, title, body));
  }
  final goal = o['dailyGoal'];
  final collections = <BackupCollection>[];
  for (final c in _list(o['collections'])) {
    final x = _obj(c);
    final name = _str(x['name'], 80);
    if (name != null) collections.add(BackupCollection(name, [for (final h in _list(x['hashes'])) if (h is String) h]));
  }
  return ParsedBackup.ok(Backup(
    createdAt: o['createdAt'] is String ? o['createdAt'] as String : '',
    questions: [for (final q in _list(o['questions'])) _obj(q)],
    notes: notes,
    bookmarks: [for (final h in _list(o['bookmarks'])) if (h is String) h],
    flashcards: flashcards,
    glossary: glossary,
    examTarget: cleanExamTarget(o['examTarget'], now),
    dailyGoal: goal is int && goal >= 1 && goal <= 500 ? goal : defaultGoal,
    cards: [for (final c in _list(o['cards'])) ?_cleanCard(c)],
    exams: [for (final e in _list(o['exams'])) ?_cleanExam(e)],
    attempts: [for (final a in _list(o['attempts'])) ?_cleanAttempt(a)],
    collections: collections,
    homeLayout: o['homeLayout'] != null && o['homeLayout'] != false ? cleanHomeLayout(o['homeLayout']) : null,
  ));
}

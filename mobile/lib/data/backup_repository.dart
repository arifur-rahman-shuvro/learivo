import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/backup.dart';
import '../domain/exam_rules.dart';
import '../domain/import_export.dart';
import '../domain/md5.dart';
import '../domain/scheduler.dart';
import 'attempts_repository.dart';
import 'cards_repository.dart';
import 'db/app_database.dart';
import 'exams_repository.dart';
import 'import_export_repository.dart';
import 'review_repository.dart';
import 'structure_repository.dart';
import 'workspace_repository.dart';

/// What a restore added. Anything already on the phone is left alone, so a restore can be repeated.
class RestoreResult {
  int questions = 0, questionsSkipped = 0, questionsInvalid = 0;
  int notes = 0, bookmarks = 0, flashcards = 0, glossary = 0, settings = 0;
  int cards = 0, exams = 0, attempts = 0, collections = 0;
  String? failure;

  int get total => questions + notes + bookmarks + flashcards + glossary + settings + cards + exams + attempts + collections;
}

/// Writes everything the student owns into one file, and puts a file back. The file is the website's
/// own format, so a backup made on the web restores here and the other way round.
class BackupRepository {
  BackupRepository({
    required this.db,
    required this.importExport,
    required this.workspace,
    required this.review,
    required this.cards,
    required this.exams,
    required this.attempts,
    required this.structure,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;
  final AppDatabase db;
  final ImportExportRepository importExport;
  final WorkspaceRepository workspace;
  final ReviewRepository review;
  final CardsRepository cards;
  final ExamsRepository exams;
  final AttemptsRepository attempts;
  final StructureRepository structure;
  final DateTime Function() _now;

  Future<Map<String, String>> _hashById() async => {for (final q in await db.select(db.questions).get()) q.id: contentHash(q.stem, q.qtype)};

  Future<Map<String, String>> _idByHash() async {
    final out = <String, String>{};
    for (final e in (await _hashById()).entries) {
      out[e.value] = e.key;
    }
    return out;
  }

  List<String> _pathOf(Map<String, TaxonomyNode> nodes, String? id) {
    final out = <String>[];
    var cur = id == null ? null : nodes[id];
    while (cur != null) {
      out.insert(0, cur.name);
      cur = cur.parentId == null ? null : nodes[cur.parentId];
    }
    return out;
  }

  /// Reads everything into a [Backup].
  Future<Backup> build() async {
    final hashOf = await _hashById();
    final nodes = {for (final n in await structure.nodes()) n.id: n};

    final questions = <Map<String, dynamic>>[
      for (final status in const ['active', 'archived']) for (final q in await importExport.exportable(status: status)) questionToRecord(q),
    ];
    final notes = [
      for (final n in await workspace.notes())
        if (n.questionId == null || hashOf.containsKey(n.questionId)) BackupNote(n.questionId == null ? null : hashOf[n.questionId], n.title ?? '', n.body),
    ];
    final bookmarks = [for (final id in await review.bookmarks()) if (hashOf[id] != null) hashOf[id]!];
    final flashcards = [for (final c in await cards.flashcards()) BackupFlashcard(c.front, c.back)];
    final glossary = [for (final t in await cards.terms()) BackupTerm(t.term, t.definition)];

    final reviewCards = <BackupCard>[];
    for (final c in await db.select(db.reviewCards).get()) {
      final h = hashOf[c.questionId];
      if (h == null) continue;
      final f = cardFromRow(c, _now());
      reviewCards.add(BackupCard(
        questionHash: h,
        state: f.state,
        due: f.due.toUtc().toIso8601String(),
        stability: f.stability,
        difficulty: f.difficulty,
        reps: f.reps,
        lapses: f.lapses,
        lastReview: f.lastReview?.toUtc().toIso8601String(),
      ));
    }

    final savedExams = await exams.exams();
    final backupExams = [
      for (final e in savedExams)
        BackupExam(
          title: e.title,
          instructions: e.instructions,
          timeLimitSec: e.timeLimitSec,
          marksCorrect: e.marksCorrect,
          marksWrong: e.marksWrong,
          randomize: e.randomize,
          rules: [for (final r in e.rules) BackupExamRule(_pathOf(nodes, r.nodeId), r.count)],
        ),
    ];
    final examTitle = {for (final e in savedExams) e.id: e.title};

    final history = <BackupAttempt>[];
    final heads = await (db.select(db.attempts)..where((t) => t.status.equals('submitted') & t.submittedAt.isNotNull())).get();
    for (final h in heads) {
      final view = await attempts.get(h.id);
      if (view == null || view.items.isEmpty) continue;
      history.add(BackupAttempt(
        kind: h.kind,
        title: h.title.trim().isEmpty ? 'Practice' : h.title,
        examTitle: h.examId == null ? null : examTitle[h.examId],
        instantFeedback: h.instantFeedback,
        timeLimitSec: h.timeLimitSec,
        marksCorrect: h.marksCorrect,
        marksWrong: h.marksWrong,
        startedAt: (h.startedAt ?? h.submittedAt!).toUtc().toIso8601String(),
        submittedAt: h.submittedAt!.toUtc().toIso8601String(),
        secondsSpent: h.secondsSpent,
        items: [
          for (final i in view.items)
            BackupItem(
              questionHash: i.row.questionId == null ? null : hashOf[i.row.questionId],
              snapshot: {
                'qtype': i.snapshot['qtype'],
                'stem': i.snapshot['stem'],
                'explanation': i.snapshot['explanation'] ?? '',
                'answer': i.snapshot['answer'],
                'difficulty': i.snapshot['difficulty'],
                'path': i.snapshot['path'] ?? const [],
              },
              response: i.row.response == null ? null : Map<String, dynamic>.from(jsonDecode(i.row.response!) as Map),
              flagged: i.row.flagged,
              seconds: i.row.seconds ?? 0,
              mistakeReason: i.row.mistakeReason,
              confidence: i.row.confidence,
              verdict: i.outcome.verdict.name,
              credit: i.row.credit ?? i.outcome.credit,
              marks: i.row.marks ?? 0,
            ),
        ],
      ));
    }
    history.sort((a, b) => a.startedAt.compareTo(b.startedAt));

    final links = await db.select(db.collectionQuestions).get();
    final collections = [
      for (final c in await structure.collections())
        BackupCollection(c.collection.name, [for (final l in links) if (l.collectionId == c.collection.id && hashOf[l.questionId] != null) hashOf[l.questionId]!]),
    ];

    return Backup(
      createdAt: _now().toUtc().toIso8601String(),
      questions: questions,
      notes: notes,
      bookmarks: bookmarks,
      flashcards: flashcards,
      glossary: glossary,
      examTarget: await workspace.examTarget(),
      dailyGoal: await workspace.dailyGoal(),
      cards: reviewCards,
      exams: backupExams,
      attempts: history,
      collections: collections,
      homeLayout: null,
    );
  }

  String _questionsFile(Backup b) => jsonEncode({'format': 'learivo-questions', 'version': 1, 'questions': b.questions});

  /// What a restore would add to the question bank, counted against what is already stored.
  Future<({int newQuestions, int existing, int invalid})> preview(Backup b) async {
    final have = await importExport.existingHashes();
    final rep = analyzeImport(_questionsFile(b), 'json', have);
    if (!rep.ok) return (newQuestions: 0, existing: 0, invalid: b.questions.length);
    return (newQuestions: rep.rows.where((r) => r.duplicate == null).length, existing: rep.rows.where((r) => r.duplicate != null).length, invalid: rep.errors.length);
  }

  /// Adds what is missing. Never changes or deletes anything that is already there.
  Future<RestoreResult> restore(Backup b) async {
    final r = RestoreResult();
    try {
      final have = await importExport.existingHashes();
      final rep = analyzeImport(_questionsFile(b), 'json', have);
      if (rep.ok) {
        final fresh = [for (final x in rep.rows) if (x.duplicate == null) x.input];
        r.questions = await importExport.importQuestions(fresh);
        r.questionsSkipped = rep.rows.length - fresh.length;
        r.questionsInvalid = rep.errors.length;
      }
      final idByHash = await _idByHash();

      final marked = await review.bookmarks();
      for (final h in b.bookmarks) {
        final id = idByHash[h];
        if (id != null && !marked.contains(id)) {
          await review.setBookmark(id, true);
          marked.add(id);
          r.bookmarks++;
        }
      }

      String noteKey(String? q, String t, String body) => '${q ?? ''}\u0000${t.trim()}\u0000${body.trim()}';
      final notes = await workspace.notes();
      final haveNotes = {for (final n in notes) noteKey(n.questionId, n.title ?? '', n.body)};
      final noted = {for (final n in notes) if (n.questionId != null) n.questionId!};
      for (final n in b.notes) {
        final qid = n.questionHash == null ? null : idByHash[n.questionHash];
        if (n.questionHash != null && qid == null) continue; // its question is not in this bank
        final key = noteKey(qid, n.title, n.body);
        if (haveNotes.contains(key)) continue;
        // This app keeps one note per question, so a question that already has a note keeps it.
        if (qid != null && noted.contains(qid)) continue;
        try {
          await workspace.saveNote(questionId: qid, title: n.title, body: n.body);
        } catch (_) {
          continue; // a note the phone's rules refuse (for example too long)
        }
        haveNotes.add(key);
        if (qid != null) noted.add(qid);
        r.notes++;
      }

      final haveCards = {for (final c in await cards.flashcards()) '${c.front}\u0000${c.back}'};
      for (final c in b.flashcards) {
        final key = '${c.front.trim()}\u0000${c.back.trim()}';
        if (haveCards.contains(key)) continue;
        try {
          await cards.saveFlashcard(front: c.front, back: c.back);
        } on FormatException {
          continue;
        }
        haveCards.add(key);
        r.flashcards++;
      }

      for (final t in b.glossary) {
        try {
          await cards.saveTerm(term: t.term, definition: t.definition);
          r.glossary++;
        } on FormatException {
          continue; // already there, or refused by the rules
        }
      }

      if (b.examTarget.date != null && (await workspace.examTarget()).date == null) {
        await workspace.setExamTarget(title: b.examTarget.title, date: b.examTarget.date, subjectIds: const []);
        r.settings++;
      }
      if (b.dailyGoal != defaultGoal && await workspace.dailyGoal() == defaultGoal) {
        await workspace.setDailyGoal(b.dailyGoal);
        r.settings++;
      }

      for (final c in b.cards) {
        final id = idByHash[c.questionHash];
        if (id == null) continue;
        final added = await review.restoreCard(
          id,
          FsrsCard(
            state: c.state,
            due: DateTime.parse(c.due),
            stability: c.stability.toDouble(),
            difficulty: c.difficulty.toDouble(),
            reps: c.reps,
            lapses: c.lapses,
            lastReview: c.lastReview == null ? null : DateTime.parse(c.lastReview!),
          ),
        );
        if (added) r.cards++;
      }

      await _collections(b, idByHash, r);
      await _history(b, idByHash, r);
    } catch (e) {
      r.failure = e is Error || e is Exception ? e.toString() : 'Something went wrong.';
    }
    return r;
  }

  Future<void> _collections(Backup b, Map<String, String> idByHash, RestoreResult r) async {
    final existing = {for (final c in await structure.collections()) c.collection.name.toLowerCase(): c.collection.id};
    for (final c in b.collections) {
      var id = existing[c.name.toLowerCase()];
      if (id == null) {
        try {
          id = await structure.addCollection(c.name);
        } on ArgumentError {
          continue;
        }
        existing[c.name.toLowerCase()] = id;
        r.collections++;
      }
      final inside = {for (final l in await (db.select(db.collectionQuestions)..where((t) => t.collectionId.equals(id!))).get()) l.questionId};
      for (final h in c.hashes) {
        final q = idByHash[h];
        if (q != null && !inside.contains(q)) await structure.setQuestionCollection(q, id, true);
      }
    }
  }

  Future<void> _history(Backup b, Map<String, String> idByHash, RestoreResult r) async {
    final nodes = await structure.nodes();
    final byPath = <String, String>{};
    for (final n in nodes) {
      byPath[_pathOf({for (final x in nodes) x.id: x}, n.id).join(' › ').toLowerCase()] = n.id;
    }
    final examId = {for (final e in await exams.exams()) e.title: e.id};
    for (final e in b.exams) {
      if (examId.containsKey(e.title)) continue;
      final rules = <ExamRule>[];
      for (final x in e.rules) {
        if (x.path.isEmpty) {
          rules.add(ExamRule(null, x.count));
        } else {
          final id = byPath[x.path.join(' › ').toLowerCase()];
          if (id != null) rules.add(ExamRule(id, x.count));
        }
      }
      if (rules.isEmpty) continue; // none of its subjects exist here
      try {
        examId[e.title] = await exams.save(
          title: e.title,
          instructions: e.instructions,
          timeLimitSec: e.timeLimitSec,
          marksCorrect: e.marksCorrect.toDouble(),
          marksWrong: e.marksWrong.toDouble(),
          randomize: e.randomize,
          rules: rules,
        );
        r.exams++;
      } on FormatException {
        continue;
      }
    }

    String key(DateTime t, String title) => '${t.toUtc().millisecondsSinceEpoch}\u0000${title.trim().isEmpty ? 'Practice' : title}';
    final have = {for (final a in await db.select(db.attempts).get()) if (a.startedAt != null) key(a.startedAt!, a.title)};
    for (final a in b.attempts) {
      final started = DateTime.parse(a.startedAt);
      final k = key(started, a.title);
      if (have.contains(k)) continue;
      await attempts.restoreFinished(
        kind: a.kind,
        title: a.title,
        examId: a.examTitle == null ? null : examId[a.examTitle],
        instantFeedback: a.instantFeedback,
        timeLimitSec: a.timeLimitSec,
        marksCorrect: a.marksCorrect.toDouble(),
        marksWrong: a.marksWrong.toDouble(),
        startedAt: started,
        submittedAt: DateTime.parse(a.submittedAt),
        secondsSpent: a.secondsSpent,
        items: [
          for (final x in a.items)
            (
              questionId: x.questionHash == null ? null : idByHash[x.questionHash],
              snapshot: x.snapshot,
              response: x.response,
              flagged: x.flagged,
              seconds: x.seconds,
              mistakeReason: x.mistakeReason,
              confidence: x.confidence,
              verdict: x.verdict ?? 'unanswered',
              credit: x.credit.toDouble(),
              marks: x.marks.toDouble(),
            ),
        ],
      );
      have.add(k);
      r.attempts++;
    }
  }
}

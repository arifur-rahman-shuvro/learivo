import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import '../core/logging.dart';
import '../data/db/app_database.dart';
import '../data/structure_repository.dart' show nodeKinds;
import '../domain/goals.dart' show cleanExamTarget;
import '../domain/merge.dart';
import 'questions_remote.dart';

/// A change that could not be applied by itself and needs the student to decide.
class SyncConflict {
  const SyncConflict({
    required this.id,
    required this.kind,
    required this.base,
    required this.mine,
    required this.theirs,
    required this.clashes,
    required this.at,
  });
  final String id;
  final String kind; // 'edited' or 'deleted'
  final Map<String, dynamic>? base;
  final Map<String, dynamic> mine;
  final Map<String, dynamic>? theirs;
  final List<String> clashes;
  final String at;

  Map<String, dynamic> toJson() =>
      {'id': id, 'kind': kind, 'base': base, 'mine': mine, 'theirs': theirs, 'clashes': clashes, 'at': at};

  factory SyncConflict.fromJson(Map<String, dynamic> j) => SyncConflict(
        id: j['id'] as String,
        kind: j['kind'] as String,
        base: j['base'] == null ? null : Map<String, dynamic>.from(j['base'] as Map),
        mine: Map<String, dynamic>.from(j['mine'] as Map),
        theirs: j['theirs'] == null ? null : Map<String, dynamic>.from(j['theirs'] as Map),
        clashes: [for (final c in j['clashes'] as List) c as String],
        at: j['at'] as String,
      );
}

class SyncReport {
  int sent = 0;
  int merged = 0;
  int conflicts = 0;
  int failed = 0;

  /// True when work stopped because the network was not available; try again later.
  bool transient = false;
}

/// Sends queued changes to the account and brings the account's questions down.
/// Rules are the web app's: ids made on the device, create is checked before it is sent,
/// an edit that started from an older version is merged field by field or held for the student.
class SyncEngine {
  SyncEngine(this.db, this.remote, {AttemptsRemote? attempts, ReviewRemote? review, WorkspaceRemote? workspace, StructureRemote? structure, CardsRemote? cards, ExamsRemote? exams, FocusRemote? focus, DateTime Function()? now})
      : attempts = attempts ?? (remote is AttemptsRemote ? remote as AttemptsRemote : null),
        review = review ?? (remote is ReviewRemote ? remote as ReviewRemote : null),
        workspace = workspace ?? (remote is WorkspaceRemote ? remote as WorkspaceRemote : null),
        structure = structure ?? (remote is StructureRemote ? remote as StructureRemote : null),
        exams = exams ?? (remote is ExamsRemote ? remote as ExamsRemote : null),
        focus = focus ?? (remote is FocusRemote ? remote as FocusRemote : null),
        cards = cards ?? (remote is CardsRemote ? remote as CardsRemote : null),
        _now = now ?? DateTime.now;
  final CardsRemote? cards;
  final ExamsRemote? exams;
  final FocusRemote? focus;
  final AppDatabase db;
  final QuestionsRemote remote;
  final AttemptsRemote? attempts;
  final ReviewRemote? review;
  final WorkspaceRemote? workspace;
  final StructureRemote? structure;
  final DateTime Function() _now;

  static const maxAttempts = 5;
  static const _conflictsKey = 'sync.conflicts';

  // ---------- conflicts (kept in the key-value table) ----------

  Future<List<SyncConflict>> conflicts() async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals(_conflictsKey))).getSingleOrNull();
    if (row == null) return [];
    return [for (final j in jsonDecode(row.value) as List) SyncConflict.fromJson(Map<String, dynamic>.from(j as Map))];
  }

  Future<void> _saveConflicts(List<SyncConflict> list) => db.into(db.kvEntries).insertOnConflictUpdate(
      KvEntriesCompanion.insert(key: _conflictsKey, value: jsonEncode([for (final c in list) c.toJson()])));

  Future<void> _hold(SyncConflict c) async {
    final all = await conflicts();
    all.removeWhere((x) => x.id == c.id);
    await _saveConflicts([...all, c]);
  }

  Future<void> dropConflict(String id) async {
    final all = await conflicts()..removeWhere((x) => x.id == id);
    await _saveConflicts(all);
  }

  // ---------- sending ----------

  Future<SyncReport> flush() async {
    final report = SyncReport();
    final rows = (await (db.select(db.outbox)..orderBy([(t) => OrderingTerm.asc(t.seq)])).get())
      ..sort(_byPriority);
    for (final row in rows) {
      if (row.attempts >= maxAttempts) {
        report.failed++;
        continue;
      }
      try {
        await _replay(row, report);
        await (db.delete(db.outbox)..where((t) => t.seq.equals(row.seq))).go();
      } catch (e) {
        if (isTransientError(e)) {
          report.transient = true;
          break;
        }
        await (db.update(db.outbox)..where((t) => t.seq.equals(row.seq))).write(
            OutboxCompanion(attempts: Value(row.attempts + 1), lastError: Value(redact('$e'))));
        report.failed++;
      }
    }
    return report;
  }

  /// Subjects, tags and collections go first (parents before children), so questions and links
  /// never point at something the account does not have yet; links go last.
  static int _byPriority(OutboxData a, OutboxData b) {
    int rank(OutboxData o) => switch (o.entity) {
          'node' || 'tag' || 'collection' || 'flashcard' || 'term' || 'examdef' => 0,
          'qtag' || 'qcoll' || 'qnode' => 2,
          _ => 1,
        };
    int depth(OutboxData o) {
      if (o.entity != 'node') return 0;
      if (o.op == 'node_delete') return -1;
      final kind = (jsonDecode(o.payload) as Map<String, dynamic>)['kind'] as String;
      return nodeKinds.indexOf(kind);
    }

    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final byDepth = depth(a).compareTo(depth(b));
    return byDepth != 0 ? byDepth : a.seq.compareTo(b.seq);
  }

  Map<String, dynamic> _columns(Map<String, dynamic> f) => {
        'qtype': f['qtype'],
        'stem': f['stem'],
        'explanation': f['explanation'] ?? '',
        'answer_spec': f['answer_spec'],
        'difficulty': f['difficulty'],
        'source': f['source'] ?? '',
      };

  /// The editable part with the web's field names, for the merge.
  Map<String, dynamic> _input(Map<String, dynamic> f) => {
        'qtype': f['qtype'],
        'stem': f['stem'],
        'explanation': f['explanation'] ?? '',
        'answer': f['answer_spec'],
        'difficulty': f['difficulty'],
        'source': f['source'] ?? '',
        'institution': '',
        'examName': '',
        'examYear': null,
        'path': <String>[],
        'tags': <String>[],
      };

  Future<void> _replay(OutboxData row, SyncReport report) async {
    final p = jsonDecode(row.payload) as Map<String, dynamic>;
    final id = row.entityId;
    switch (row.op) {
      case 'create':
        if (await remote.get(id) == null) {
          await remote.insert(id, {..._columns(p), 'taxonomy_node_id': p['taxonomy_node_id']});
        }
      case 'update':
        final cur = await remote.get(id);
        final fields = Map<String, dynamic>.from(p['fields'] as Map);
        final base = p['base'] == null ? null : _input(Map<String, dynamic>.from(p['base'] as Map));
        final mine = _input(fields);
        if (cur == null) {
          await _hold(SyncConflict(
              id: id, kind: 'deleted', base: base, mine: mine, theirs: null, clashes: const [], at: _now().toUtc().toIso8601String()));
          report.conflicts++;
          return;
        }
        var toSend = mine;
        if (cur.version != (p['baseVersion'] as num).toInt()) {
          final theirs = cur.toInput();
          final r = threeWay(base, mine, theirs);
          if (r.clashes.isNotEmpty) {
            await _hold(SyncConflict(
                id: id, kind: 'edited', base: base, mine: mine, theirs: theirs, clashes: r.clashes, at: _now().toUtc().toIso8601String()));
            report.conflicts++;
            return;
          }
          toSend = r.merged;
          report.merged++;
        }
        await remote.update(id, _columns({
          'qtype': toSend['qtype'],
          'stem': toSend['stem'],
          'explanation': toSend['explanation'],
          'answer_spec': toSend['answer'],
          'difficulty': toSend['difficulty'],
          'source': toSend['source'],
        }));
      case 'status':
        if (await remote.get(id) != null) await remote.setStatus(id, p['status'] as String);
      case 'delete':
        await remote.delete(id);
      case 'submit':
        await _sendAttempt(id, p);
      case 'reason_set':
        await (attempts ?? (throw StateError('Sessions cannot be sent: no connection to the account'))).setMistakeReason(p['attempt_id'] as String, (p['position'] as num).toInt(), p['mistake_reason'] as String?);
      case 'node_save':
        await _skipIfQuestionGone(() => _structure.saveNode(p));
      case 'node_delete':
        await _structure.deleteNode(id);
      case 'classify':
        await _skipIfQuestionGone(() => _structure.classify(p['question_id'] as String, p['taxonomy_node_id'] as String?));
      case 'tag_save':
        await _structure.saveTag(id, p['name'] as String);
      case 'tag_delete':
        await _structure.deleteTag(id);
      case 'qtag_set':
        await _skipIfQuestionGone(() => _structure.setTagLink(p['question_id'] as String, p['tag_id'] as String, p['on'] as bool));
      case 'coll_save':
        await _structure.saveCollection(id, p['name'] as String, (p['position'] as num).toInt());
      case 'coll_delete':
        await _structure.deleteCollection(id);
      case 'qcoll_set':
        await _skipIfQuestionGone(() => _structure.setCollectionLink(p['collection_id'] as String,
            p['question_id'] as String, p['on'] as bool, (p['position'] as num).toInt()));
      case 'card_add':
        await _skipIfQuestionGone(() => _review.addCards([id]));
      case 'card_save':
        await _skipIfQuestionGone(() => _review.saveCard(id, p));
      case 'card_remove':
        await _review.removeCard(id);
      case 'note_save':
        await _skipIfQuestionGone(() => _workspace.saveNote(p));
      case 'note_delete':
        await _workspace.deleteNote(id);
      case 'goal_set':
        await _workspace.setDailyGoal((p['daily_goal'] as num).toInt());
      case 'fc_save':
        await _cards.saveFlashcard(id, p['front'] as String, p['back'] as String);
      case 'fc_rate':
        await _cards.rateFlashcard(id, p);
      case 'fc_delete':
        await _cards.deleteFlashcard(id);
      case 'term_save':
        await _cards.saveTerm(id, p['term'] as String, p['definition'] as String);
      case 'term_delete':
        await _cards.deleteTerm(id);
      case 'examdef_save':
        await _exams.saveExam(id, p);
      case 'examdef_delete':
        await _exams.deleteExam(id);
      case 'focus_save':
        await _focus.saveFocus(id, p);
      case 'focus_delete':
        await _focus.deleteFocus(id);
      case 'exam_set':
        await _workspace.setExamTarget(cleanExamTarget({
          'title': p['title'],
          'date': p['date'],
          'subjectIds': p['subject_ids'],
        }));
      case 'bookmark_set':
        await _skipIfQuestionGone(() => _review.setBookmark(id, p['on'] as bool));
      default:
        throw StateError('Unknown change: ${row.op}');
    }
    report.sent++;
  }

  ReviewRemote get _review {
    final r = review;
    if (r == null) throw StateError('Review changes cannot be sent: no connection to the account');
    return r;
  }

  StructureRemote get _structure {
    final r = structure;
    if (r == null) throw StateError('Subjects and tags cannot be sent: no connection to the account');
    return r;
  }

  ExamsRemote get _exams {
    final c = exams;
    if (c == null) throw StateError('Exams cannot be sent: no connection to the account');
    return c;
  }

  /// Brings saved exams down. Exams with a change waiting keep what the device has.
  Future<void> pullExams() async {
    final c = exams;
    if (c == null) return;
    final remoteRows = await c.fetchExams();
    final waiting = {for (final o in await db.select(db.outbox).get()) if (o.entity == 'examdef') o.entityId};
    await db.transaction(() async {
      for (final r in remoteRows) {
        if (waiting.contains(r.id)) continue;
        await db.into(db.exams).insertOnConflictUpdate(ExamsCompanion.insert(
              id: r.id,
              title: r.title,
              timeLimitSec: Value(r.timeLimitSec),
              marksCorrect: Value(r.marksCorrect),
              marksWrong: Value(r.marksWrong),
              randomize: Value(r.randomize),
              rules: Value(jsonEncode(r.rules)),
              instructions: Value(r.instructions),
              updatedAt: Value(r.updatedAt),
            ));
      }
      final ids = {for (final r in remoteRows) r.id};
      for (final e in await db.select(db.exams).get()) {
        if (!ids.contains(e.id) && !waiting.contains(e.id)) {
          await (db.delete(db.exams)..where((t) => t.id.equals(e.id))).go();
        }
      }
    });
  }

  FocusRemote get _focus {
    final c = focus;
    if (c == null) throw StateError('Focus sessions cannot be sent: no connection to the account');
    return c;
  }

  /// Brings focus sessions down. A session is never edited, so only new ones are added, and ones
  /// removed on another device go. A session with a change waiting here is left alone.
  Future<void> pullFocus() async {
    final c = focus;
    if (c == null) return;
    final remoteRows = await c.fetchFocus();
    final waiting = {for (final o in await db.select(db.outbox).get()) if (o.entity == 'focus') o.entityId};
    await db.transaction(() async {
      for (final r in remoteRows) {
        if (waiting.contains(r.id)) continue;
        await db.into(db.focusSessions).insert(
              FocusSessionsCompanion.insert(
                id: r.id,
                kind: r.kind,
                status: r.status,
                startedAt: r.startedAt,
                endedAt: r.endedAt,
                focusSeconds: r.focusSeconds,
                plannedSeconds: Value(r.plannedSeconds),
                localDay: r.localDay,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
      final ids = {for (final r in remoteRows) r.id};
      // Only the newest 3000 come down, so an older local session is not proof it was removed.
      final oldest = remoteRows.isEmpty ? null : remoteRows.map((r) => r.startedAt).reduce((a, b) => a.isBefore(b) ? a : b);
      for (final s in await db.select(db.focusSessions).get()) {
        if (ids.contains(s.id) || waiting.contains(s.id)) continue;
        if (remoteRows.length >= 3000 && oldest != null && s.startedAt.isBefore(oldest)) continue;
        await (db.delete(db.focusSessions)..where((t) => t.id.equals(s.id))).go();
      }
    });
  }

  CardsRemote get _cards {
    final c = cards;
    if (c == null) throw StateError('Flashcards cannot be sent: no connection to the account');
    return c;
  }

  WorkspaceRemote get _workspace {
    final w = workspace;
    if (w == null) throw StateError('Notes cannot be sent: no connection to the account');
    return w;
  }

  /// A card or bookmark for a question that no longer exists in the account is dropped quietly.
  Future<void> _skipIfQuestionGone(Future<void> Function() send) async {
    try {
      await send();
    } catch (e) {
      final m = e.toString().toLowerCase();
      if (m.contains('23503') || m.contains('foreign key')) return;
      rethrow;
    }
  }

  /// Records a finished session: head, then items, then the result. Each step can be repeated
  /// after a dropped connection without creating a second copy.
  Future<void> _sendAttempt(String id, Map<String, dynamic> p) async {
    final remoteAttempts = attempts;
    if (remoteAttempts == null) throw StateError('Sessions cannot be sent: no connection to the account');
    final status = await remoteAttempts.attemptStatus(id);
    if (status == 'submitted') return;
    final head = Map<String, dynamic>.from(p['attempt'] as Map);
    final totals = Map<String, dynamic>.from(p['totals'] as Map);
    // A saved exam deleted on this phone since the session must not block it; the account would refuse the link.
    final examId = head['exam_id'] as String?;
    if (examId != null && await (db.select(db.exams)..where((t) => t.id.equals(examId))).getSingleOrNull() == null) {
      head['exam_id'] = null;
    }
    if (status == null) await remoteAttempts.insertAttemptHead({...head, 'status': 'in_progress'});
    final items = [for (final i in p['items'] as List) Map<String, dynamic>.from(i as Map)];
    final qids = [for (final i in items) if (i['question_id'] != null) i['question_id'] as String];
    final existing = await remoteAttempts.existingQuestionIds(qids);
    final rows = [
      for (final i in items)
        {
          ...i,
          // A question deleted since the session keeps its copy in the snapshot, like on the web.
          'question_id': existing.contains(i['question_id']) ? i['question_id'] : null,
          'answered_at': i['response'] == null ? null : totals['submitted_at'],
        }
    ];
    for (var k = 0; k < rows.length; k += 200) {
      await remoteAttempts.upsertItems(id, rows.sublist(k, min(k + 200, rows.length)));
    }
    await remoteAttempts.submitAttempt(id, totals);
  }

  // ---------- resolving a held conflict (needs the network, like the web) ----------

  Map<String, dynamic> _columnsFromInput(Map<String, dynamic> m) => _columns({
        'qtype': m['qtype'],
        'stem': m['stem'],
        'explanation': m['explanation'],
        'answer_spec': m['answer'],
        'difficulty': m['difficulty'],
        'source': m['source'],
      });

  /// Applies the student's decision. For an edit, [choices] maps each clashing field to 'mine' or
  /// 'theirs' (a field without a choice takes 'theirs'). For a deletion, [keepMine] true puts the
  /// question back with the student's edit; false accepts the deletion.
  /// Throws a transient error when offline; the conflict then stays held.
  Future<void> resolve(String id, {Map<String, String>? choices, bool keepMine = true}) async {
    final all = await conflicts();
    final c = all.where((x) => x.id == id).firstOrNull;
    if (c == null) return;
    if (c.kind == 'deleted') {
      if (keepMine) {
        if (await remote.get(id) == null) {
          await remote.insert(id, {..._columnsFromInput(c.mine), 'taxonomy_node_id': null});
        }
      } else {
        await (db.delete(db.questions)..where((t) => t.id.equals(id))).go();
      }
    } else {
      final cur = await remote.get(id);
      if (cur == null) {
        await remote.insert(id, {..._columnsFromInput(c.mine), 'taxonomy_node_id': null});
      } else {
        final r = threeWay(c.base, c.mine, cur.toInput());
        final merged = Map<String, dynamic>.from(r.merged);
        for (final k in r.clashes) {
          merged[k] = (choices?[k] ?? 'theirs') == 'mine' ? c.mine[k] : cur.toInput()[k];
        }
        await remote.update(id, _columnsFromInput(merged));
      }
    }
    await dropConflict(id);
    await pull();
  }

  // ---------- receiving ----------

  /// Replaces local questions with the account's, except ones with waiting changes or an open conflict.
  Future<void> pull() async {
    final all = await remote.fetchAll();
    final waiting = {
      for (final o in await (db.select(db.outbox)..where((t) => t.entity.equals('question'))).get()) o.entityId,
      for (final c in await conflicts()) c.id,
    };
    await db.transaction(() async {
      for (final r in all) {
        if (waiting.contains(r.id)) continue;
        await db.into(db.questions).insertOnConflictUpdate(QuestionsCompanion.insert(
              id: r.id,
              qtype: r.qtype,
              stem: r.stem,
              answerSpec: jsonEncode(r.answerSpec),
              explanation: Value(r.explanation),
              difficulty: Value(r.difficulty ?? 3),
              taxonomyNodeId: Value(r.taxonomyNodeId),
              source: Value(r.source),
              status: Value(r.status),
              contentHash: Value(r.contentHash),
              version: Value(r.version),
              createdAt: Value(r.createdAt),
              updatedAt: Value(r.updatedAt),
            ));
      }
      final remoteIds = {for (final r in all) r.id};
      final local = await db.select(db.questions).get();
      for (final q in local) {
        if (!remoteIds.contains(q.id) && !waiting.contains(q.id)) {
          await (db.delete(db.questions)..where((t) => t.id.equals(q.id))).go();
        }
      }
    });
  }

  /// Brings revision cards and bookmarks down, except ones with a change still waiting.
  Future<void> pullReview() async {
    final r = review;
    if (r == null) return;
    final cards = await r.fetchCards();
    final marks = await r.fetchBookmarks();
    final waiting = await db.select(db.outbox).get();
    final waitingCards = {for (final o in waiting) if (o.entity == 'card') o.entityId};
    final waitingMarks = {for (final o in waiting) if (o.entity == 'bookmark') o.entityId};
    await db.transaction(() async {
      for (final c in cards) {
        if (waitingCards.contains(c.questionId)) continue;
        await db.into(db.reviewCards).insertOnConflictUpdate(ReviewCardsCompanion.insert(
              questionId: c.questionId,
              state: Value(c.card.state),
              due: Value(c.card.due),
              stability: Value(c.card.stability),
              difficulty: Value(c.card.difficulty),
              reps: Value(c.card.reps),
              lapses: Value(c.card.lapses),
              lastReview: Value(c.card.lastReview),
            ));
      }
      final remoteCardIds = {for (final c in cards) c.questionId};
      for (final l in await db.select(db.reviewCards).get()) {
        if (!remoteCardIds.contains(l.questionId) && !waitingCards.contains(l.questionId)) {
          await (db.delete(db.reviewCards)..where((t) => t.questionId.equals(l.questionId))).go();
        }
      }
      for (final id in marks) {
        if (waitingMarks.contains(id)) continue;
        await db.into(db.bookmarks).insertOnConflictUpdate(BookmarksCompanion.insert(questionId: id));
      }
      for (final l in await db.select(db.bookmarks).get()) {
        if (!marks.contains(l.questionId) && !waitingMarks.contains(l.questionId)) {
          await (db.delete(db.bookmarks)..where((t) => t.questionId.equals(l.questionId))).go();
        }
      }
    });
  }

  /// Brings finished sessions made elsewhere (the web app) down so Progress counts them.
  /// Sessions already here, or still waiting to be sent, are left alone.
  Future<void> pullAttempts({int limit = 200}) async {
    final r = attempts;
    if (r == null) return;
    final heads = await r.fetchSubmittedAttempts(limit);
    if (heads.isEmpty) return;
    final have = {for (final a in await db.select(db.attempts).get()) a.id};
    final waiting = {for (final o in await db.select(db.outbox).get()) if (o.entity == 'attempt') o.entityId};
    final fresh = [for (final h in heads) if (!have.contains(h['id']) && !waiting.contains(h['id'])) h];
    if (fresh.isEmpty) return;
    final items = <Map<String, dynamic>>[];
    for (var k = 0; k < fresh.length; k += 10) {
      items.addAll(await r.fetchAttemptItems([for (final h in fresh.sublist(k, min(k + 10, fresh.length))) h['id'] as String]));
    }
    DateTime? when(Object? v) => v == null ? null : DateTime.parse(v as String).toUtc();
    double? num_(Object? v) => (v as num?)?.toDouble();
    await db.transaction(() async {
      for (final h in fresh) {
        await db.into(db.attempts).insertOnConflictUpdate(AttemptsCompanion.insert(
              id: h['id'] as String,
              kind: h['kind'] as String,
              status: 'submitted',
              questionCount: (h['question_count'] as num).toInt(),
              title: Value((h['title'] as String?) ?? ''),
              instantFeedback: Value(h['instant_feedback'] == true),
              timeLimitSec: Value((h['time_limit_sec'] as num?)?.toInt()),
              marksCorrect: Value(num_(h['marks_correct']) ?? 1),
              marksWrong: Value(num_(h['marks_wrong']) ?? 0),
              score: Value(num_(h['score'])),
              correctCount: Value((h['correct_count'] as num?)?.toInt()),
              partialCount: Value((h['partial_count'] as num?)?.toInt() ?? 0),
              wrongCount: Value((h['wrong_count'] as num?)?.toInt() ?? 0),
              unansweredCount: Value((h['unanswered_count'] as num?)?.toInt() ?? 0),
              secondsSpent: Value((h['seconds_spent'] as num?)?.toInt() ?? 0),
              startedAt: Value(when(h['started_at'])),
              submittedAt: Value(when(h['submitted_at'])),
            ));
      }
      for (final i in items) {
        await db.into(db.attemptItems).insertOnConflictUpdate(AttemptItemsCompanion.insert(
              id: (i['id'] as String?) ?? newId(),
              attemptId: i['attempt_id'] as String,
              position: (i['position'] as num).toInt(),
              snapshot: jsonEncode(i['snapshot']),
              questionId: Value(i['question_id'] as String?),
              response: Value(i['response'] == null ? null : jsonEncode(i['response'])),
              flagged: Value(i['flagged'] == true),
              isCorrect: Value(i['is_correct'] as bool?),
              marks: Value(num_(i['marks'])),
              credit: Value(num_(i['credit'])),
              mistakeReason: Value(i['mistake_reason'] as String?),
              seconds: Value((i['seconds'] as num?)?.toInt()),
              confidence: Value(i['confidence'] as String?),
            ));
      }
    });
  }

  /// Brings subjects, tags, collections and their links down, except items with a change waiting.
  Future<void> pullStructure() async {
    final r = structure;
    if (r == null) return;
    final remoteData = await r.fetchStructure();
    final waiting = await db.select(db.outbox).get();
    Set<String> ids(String entity) => {for (final o in waiting) if (o.entity == entity) o.entityId};
    final wNodes = ids('node'), wTags = ids('tag'), wColls = ids('collection');
    final wTagLinks = ids('qtag'), wCollLinks = ids('qcoll'), wClassify = ids('qnode');
    await db.transaction(() async {
      for (final n in remoteData.nodes) {
        if (wNodes.contains(n.id)) continue;
        await db.into(db.taxonomyNodes).insertOnConflictUpdate(TaxonomyNodesCompanion.insert(
            id: n.id, kind: n.kind, name: n.name, parentId: Value(n.parentId), position: Value(n.position), color: Value(n.color)));
      }
      final nodeIds = {for (final n in remoteData.nodes) n.id};
      for (final l in await db.select(db.taxonomyNodes).get()) {
        if (!nodeIds.contains(l.id) && !wNodes.contains(l.id)) {
          await (db.delete(db.taxonomyNodes)..where((t) => t.id.equals(l.id))).go();
        }
      }
      for (final e in remoteData.tags.entries) {
        if (wTags.contains(e.key)) continue;
        await db.into(db.tags).insertOnConflictUpdate(TagsCompanion.insert(id: e.key, name: e.value));
      }
      for (final l in await db.select(db.tags).get()) {
        if (!remoteData.tags.containsKey(l.id) && !wTags.contains(l.id)) {
          await (db.delete(db.tags)..where((t) => t.id.equals(l.id))).go();
        }
      }
      for (final c in remoteData.collections) {
        if (wColls.contains(c.id)) continue;
        await db.into(db.collections).insertOnConflictUpdate(
            CollectionsCompanion.insert(id: c.id, name: c.name, position: Value(c.position)));
      }
      final collIds = {for (final c in remoteData.collections) c.id};
      for (final l in await db.select(db.collections).get()) {
        if (!collIds.contains(l.id) && !wColls.contains(l.id)) {
          await (db.delete(db.collections)..where((t) => t.id.equals(l.id))).go();
        }
      }
      // Links
      final remoteTagPairs = {for (final l in remoteData.tagLinks) '${l.questionId}:${l.tagId}'};
      for (final l in remoteData.tagLinks) {
        if (wTagLinks.contains('${l.questionId}:${l.tagId}')) continue;
        await db.into(db.questionTags).insertOnConflictUpdate(
            QuestionTagsCompanion.insert(questionId: l.questionId, tagId: l.tagId));
      }
      for (final l in await db.select(db.questionTags).get()) {
        final key = '${l.questionId}:${l.tagId}';
        if (!remoteTagPairs.contains(key) && !wTagLinks.contains(key)) {
          await (db.delete(db.questionTags)..where((t) => t.questionId.equals(l.questionId) & t.tagId.equals(l.tagId))).go();
        }
      }
      final remoteCollPairs = {for (final l in remoteData.collectionLinks) '${l.collectionId}:${l.questionId}'};
      for (final l in remoteData.collectionLinks) {
        if (wCollLinks.contains('${l.collectionId}:${l.questionId}')) continue;
        await db.into(db.collectionQuestions).insertOnConflictUpdate(CollectionQuestionsCompanion.insert(
            collectionId: l.collectionId, questionId: l.questionId, position: Value(l.position)));
      }
      for (final l in await db.select(db.collectionQuestions).get()) {
        final key = '${l.collectionId}:${l.questionId}';
        if (!remoteCollPairs.contains(key) && !wCollLinks.contains(key)) {
          await (db.delete(db.collectionQuestions)
                ..where((t) => t.collectionId.equals(l.collectionId) & t.questionId.equals(l.questionId)))
              .go();
        }
      }
      // A question keeps the subject chosen here until that change has been sent.
      if (wClassify.isNotEmpty) {
        // pull() has already written the account's subject; put back the waiting ones.
        for (final o in waiting.where((o) => o.entity == 'qnode')) {
          final pl = jsonDecode(o.payload) as Map<String, dynamic>;
          await (db.update(db.questions)..where((t) => t.id.equals(o.entityId)))
              .write(QuestionsCompanion(taxonomyNodeId: Value(pl['taxonomy_node_id'] as String?)));
        }
      }
    });
  }

  /// Brings notes and the daily goal down, except ones with a change still waiting.
  Future<void> pullWorkspace() async {
    final w = workspace;
    if (w == null) return;
    final notes = await w.fetchNotes();
    final goal = await w.fetchDailyGoal();
    final exam = await w.fetchExamTarget();
    final waiting = await db.select(db.outbox).get();
    final waitingNotes = {for (final o in waiting) if (o.entity == 'note') o.entityId};
    final goalWaiting = waiting.any((o) => o.entity == 'prefs');
    final examWaiting = waiting.any((o) => o.entity == 'exam');
    await db.transaction(() async {
      for (final n in notes) {
        if (waitingNotes.contains(n.id)) continue;
        // A question has one note; drop a local one that the account replaced under another id.
        if (n.questionId != null) {
          await (db.delete(db.notes)..where((t) => t.questionId.equals(n.questionId!) & t.id.equals(n.id).not())).go();
        }
        await db.into(db.notes).insertOnConflictUpdate(NotesCompanion.insert(
              id: n.id,
              questionId: Value(n.questionId),
              title: Value(n.title),
              body: n.body,
              updatedAt: Value(n.updatedAt),
            ));
      }
      final remoteIds = {for (final n in notes) n.id};
      for (final l in await db.select(db.notes).get()) {
        if (!remoteIds.contains(l.id) && !waitingNotes.contains(l.id)) {
          await (db.delete(db.notes)..where((t) => t.id.equals(l.id))).go();
        }
      }
      if (!examWaiting) {
        await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(
            key: 'pref.exam_target',
            value: jsonEncode({'title': exam.title, 'date': exam.date, 'subjectIds': exam.subjectIds})));
      }
      if (goal != null && !goalWaiting) {
        await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: 'pref.daily_goal', value: '$goal'));
      }
    });
  }

  /// Brings flashcards and glossary terms down. Cards with a change waiting keep what the device has.
  Future<void> pullCards() async {
    final c = cards;
    if (c == null) return;
    final cardsRemote = await c.fetchFlashcards();
    final terms = await c.fetchTerms();
    final waiting = await db.select(db.outbox).get();
    final waitText = {for (final o in waiting) if (o.entity == 'flashcard') o.entityId};
    final waitDelete = {for (final o in waiting) if (o.entity == 'flashcard' && o.op == 'fc_delete') o.entityId};
    final waitRate = {for (final o in waiting) if (o.entity == 'flashcard_card') o.entityId};
    final waitTerm = {for (final o in waiting) if (o.entity == 'term') o.entityId};
    await db.transaction(() async {
      final local = {for (final r in await db.select(db.flashcards).get()) r.id: r};
      for (final r in cardsRemote) {
        if (waitDelete.contains(r.id)) continue;
        final mine = local[r.id];
        if (mine != null && waitText.contains(r.id) && waitRate.contains(r.id)) continue;
        final keepText = waitText.contains(r.id) && mine != null;
        final keepRate = waitRate.contains(r.id) && mine != null;
        await db.into(db.flashcards).insertOnConflictUpdate(FlashcardsCompanion.insert(
              id: r.id,
              front: keepText ? mine.front : r.front,
              back: keepText ? mine.back : r.back,
              state: Value(keepRate ? mine.state : r.card.state),
              due: Value(keepRate ? mine.due : r.card.due),
              stability: Value(keepRate ? mine.stability : r.card.stability),
              difficulty: Value(keepRate ? mine.difficulty : r.card.difficulty),
              reps: Value(keepRate ? mine.reps : r.card.reps),
              lapses: Value(keepRate ? mine.lapses : r.card.lapses),
              lastReview: Value(keepRate ? mine.lastReview : r.card.lastReview),
            ));
      }
      final remoteIds = {for (final r in cardsRemote) r.id};
      for (final id in local.keys) {
        if (!remoteIds.contains(id) && !waitText.contains(id)) {
          await (db.delete(db.flashcards)..where((t) => t.id.equals(id))).go();
        }
      }
      for (final t in terms) {
        if (waitTerm.contains(t.id)) continue;
        await db.into(db.glossaryTerms).insertOnConflictUpdate(
            GlossaryTermsCompanion.insert(id: t.id, term: t.term, definition: t.definition));
      }
      final termIds = {for (final t in terms) t.id};
      for (final t in await db.select(db.glossaryTerms).get()) {
        if (!termIds.contains(t.id) && !waitTerm.contains(t.id)) {
          await (db.delete(db.glossaryTerms)..where((x) => x.id.equals(t.id))).go();
        }
      }
    });
  }

  /// Send, then receive. Safe to call at any time and as often as needed.
  Future<SyncReport> sync() async {
    final report = await flush();
    if (report.transient) return report;
    try {
      await pull();
      await pullReview();
      await pullWorkspace();
      await pullStructure();
      await pullAttempts();
      await pullCards();
      await pullExams();
      await pullFocus();
    } catch (e) {
      if (isTransientError(e)) {
        report.transient = true;
      } else {
        rethrow;
      }
    }
    return report;
  }
}

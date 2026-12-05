import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import 'db/app_database.dart';

/// What the student can change on a question.
class QuestionDraft {
  const QuestionDraft({
    required this.qtype,
    required this.stem,
    required this.answerSpec,
    this.explanation,
    this.difficulty = 3,
    this.taxonomyNodeId,
    this.source,
  });
  final String qtype;
  final String stem;
  final Map<String, dynamic> answerSpec;
  final String? explanation;
  final int difficulty;
  final String? taxonomyNodeId;
  final String? source;

  Map<String, dynamic> toFields() => {
        'qtype': qtype,
        'stem': stem,
        'explanation': explanation,
        'answer_spec': answerSpec,
        'difficulty': difficulty,
        'taxonomy_node_id': taxonomyNodeId,
        'source': source,
      };
}

class QuestionFilter {
  const QuestionFilter({
    this.query = '',
    this.taxonomyNodeId,
    this.nodeIds,
    this.unclassified = false,
    this.tagId,
    this.collectionId,
    this.difficulty,
    this.status = 'active',
  });
  final String query;
  final String? taxonomyNodeId;

  /// A subject and everything below it.
  final List<String>? nodeIds;
  final bool unclassified;
  final String? tagId, collectionId;
  final int? difficulty;
  final String status;
}

/// Local question bank. Every write changes the local row and queues a change in the outbox
/// in one transaction, so nothing is lost if the app is killed or the phone is offline.
class QuestionsRepository {
  QuestionsRepository(this.db, {DateTime Function()? now, String Function()? idFactory})
      : _now = now ?? DateTime.now,
        _newId = idFactory ?? newId;

  final AppDatabase db;
  final DateTime Function() _now;
  final String Function() _newId;

  static String _escapeLike(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

  Expression<bool> _where($QuestionsTable t, QuestionFilter f) {
    Expression<bool> cond = t.status.equals(f.status);
    final q = f.query.trim();
    if (q.isNotEmpty) {
      final pattern = '%${_escapeLike(q)}%';
      cond = cond & (t.stem.like(pattern, escapeChar: r'\') | t.explanation.like(pattern, escapeChar: r'\'));
    }
    if (f.taxonomyNodeId != null) cond = cond & t.taxonomyNodeId.equals(f.taxonomyNodeId!);
    if (f.nodeIds != null) cond = cond & t.taxonomyNodeId.isIn(f.nodeIds!);
    if (f.unclassified) cond = cond & t.taxonomyNodeId.isNull();
    if (f.tagId != null) {
      final links = db.selectOnly(db.questionTags)
        ..addColumns([db.questionTags.questionId])
        ..where(db.questionTags.tagId.equals(f.tagId!));
      cond = cond & t.id.isInQuery(links);
    }
    if (f.collectionId != null) {
      final links = db.selectOnly(db.collectionQuestions)
        ..addColumns([db.collectionQuestions.questionId])
        ..where(db.collectionQuestions.collectionId.equals(f.collectionId!));
      cond = cond & t.id.isInQuery(links);
    }
    if (f.difficulty != null) cond = cond & t.difficulty.equals(f.difficulty!);
    return cond;
  }

  Future<List<Question>> list(QuestionFilter filter, {int limit = 50, int offset = 0}) {
    final s = db.select(db.questions)
      ..where((t) => _where(t, filter))
      ..orderBy([
        (t) => OrderingTerm.desc(t.updatedAt),
        (t) => OrderingTerm.asc(t.id),
      ])
      ..limit(limit, offset: offset);
    return s.get();
  }

  Future<int> count(QuestionFilter filter) async {
    final c = db.questions.id.count();
    final row = await (db.selectOnly(db.questions)
          ..addColumns([c])
          ..where(_where(db.questions, filter)))
        .getSingle();
    return row.read(c) ?? 0;
  }

  Future<Question?> get(String id) =>
      (db.select(db.questions)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<String> create(QuestionDraft d) async {
    final id = _newId();
    final now = _now().toUtc();
    await db.transaction(() async {
      await db.into(db.questions).insert(QuestionsCompanion.insert(
            id: id,
            qtype: d.qtype,
            stem: d.stem,
            answerSpec: jsonEncode(d.answerSpec),
            explanation: Value(d.explanation),
            difficulty: Value(d.difficulty),
            taxonomyNodeId: Value(d.taxonomyNodeId),
            source: Value(d.source),
            createdAt: Value(now),
            updatedAt: Value(now),
          ));
      await _queue('question', id, 'create', {'id': id, ...d.toFields()}, now);
    });
    return id;
  }

  /// Saves an edit locally. The server version stays as it was; it moves only when the server
  /// accepts the change. The queued change carries the base version and the original fields so a
  /// three-way merge can detect a clash.
  Future<void> update(String id, QuestionDraft d) async {
    final now = _now().toUtc();
    await db.transaction(() async {
      final old = await get(id);
      if (old == null) throw StateError('Question not found');
      final base = {
        'qtype': old.qtype,
        'stem': old.stem,
        'explanation': old.explanation,
        'answer_spec': jsonDecode(old.answerSpec),
        'difficulty': old.difficulty,
        'taxonomy_node_id': old.taxonomyNodeId,
        'source': old.source,
      };
      await (db.update(db.questions)..where((t) => t.id.equals(id))).write(QuestionsCompanion(
        qtype: Value(d.qtype),
        stem: Value(d.stem),
        answerSpec: Value(jsonEncode(d.answerSpec)),
        explanation: Value(d.explanation),
        difficulty: Value(d.difficulty),
        taxonomyNodeId: Value(d.taxonomyNodeId),
        source: Value(d.source),
        updatedAt: Value(now),
      ));
      await _queue('question', id, 'update',
          {'id': id, 'baseVersion': old.version, 'base': base, 'fields': d.toFields()}, now);
    });
  }

  /// Moves a question to the archive (or back) without deleting it.
  Future<void> setArchived(String id, bool archived) async {
    final now = _now().toUtc();
    await db.transaction(() async {
      final old = await get(id);
      if (old == null) throw StateError('Question not found');
      final status = archived ? 'archived' : 'active';
      await (db.update(db.questions)..where((t) => t.id.equals(id)))
          .write(QuestionsCompanion(status: Value(status), updatedAt: Value(now)));
      await _queue('question', id, 'status',
          {'id': id, 'baseVersion': old.version, 'status': status}, now);
    });
  }

  Future<void> delete(String id) async {
    final now = _now().toUtc();
    await db.transaction(() async {
      final old = await get(id);
      if (old == null) return;
      await (db.delete(db.questions)..where((t) => t.id.equals(id))).go();
      // The account removes its cards and bookmarks with the question; do the same here.
      await (db.delete(db.reviewCards)..where((t) => t.questionId.equals(id))).go();
      await (db.delete(db.bookmarks)..where((t) => t.questionId.equals(id))).go();
      await (db.delete(db.outbox)..where((t) => t.entityId.equals(id) & t.entity.isIn(['card', 'bookmark', 'qnode']))).go();
      // Its tag and collection links go with it (the account does the same).
      for (final l in await (db.select(db.questionTags)..where((t) => t.questionId.equals(id))).get()) {
        await (db.delete(db.outbox)..where((t) => t.entity.equals('qtag') & t.entityId.equals('$id:${l.tagId}'))).go();
      }
      for (final l in await (db.select(db.collectionQuestions)..where((t) => t.questionId.equals(id))).get()) {
        await (db.delete(db.outbox)..where((t) => t.entity.equals('qcoll') & t.entityId.equals('${l.collectionId}:$id'))).go();
      }
      await (db.delete(db.questionTags)..where((t) => t.questionId.equals(id))).go();
      await (db.delete(db.collectionQuestions)..where((t) => t.questionId.equals(id))).go();
      await _queue('question', id, 'delete', {'id': id, 'baseVersion': old.version}, now);
    });
  }

  /// Queues a change. Several edits to one question collapse into one, so replaying them is not
  /// mistaken for a clash with another device. A question created and deleted while offline never
  /// reaches the server. Must run inside a transaction.
  Future<void> _queue(String entity, String id, String op, Map<String, dynamic> payload, DateTime now) async {
    final pending = await (db.select(db.outbox)
          ..where((t) => t.entity.equals(entity) & t.entityId.equals(id))
          ..orderBy([(t) => OrderingTerm.asc(t.seq)]))
        .get();
    OutboxData? firstOf(String o) {
      for (final r in pending) {
        if (r.op == o) return r;
      }
      return null;
    }

    if (op == 'update') {
      final create = firstOf('create');
      if (create != null) {
        final fields = Map<String, dynamic>.from(payload['fields'] as Map);
        await (db.update(db.outbox)..where((t) => t.seq.equals(create.seq)))
            .write(OutboxCompanion(payload: Value(jsonEncode({'id': id, ...fields}))));
        return;
      }
      final upd = firstOf('update');
      if (upd != null) {
        final first = jsonDecode(upd.payload) as Map<String, dynamic>;
        await (db.update(db.outbox)..where((t) => t.seq.equals(upd.seq))).write(OutboxCompanion(
            payload: Value(jsonEncode({
          'id': id,
          'baseVersion': first['baseVersion'],
          'base': first['base'],
          'fields': payload['fields'],
        }))));
        return;
      }
    }
    if (op == 'delete') {
      final hadCreate = firstOf('create') != null;
      await (db.delete(db.outbox)..where((t) => t.entity.equals(entity) & t.entityId.equals(id))).go();
      if (hadCreate) return;
    }
    await db.into(db.outbox).insert(OutboxCompanion.insert(
          entity: entity,
          entityId: id,
          op: op,
          payload: jsonEncode(payload),
          createdAt: now,
        ));
  }
}

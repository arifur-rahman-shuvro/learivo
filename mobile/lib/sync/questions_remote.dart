import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../domain/goals.dart' show ExamTarget, cleanExamTarget;
import '../domain/scheduler.dart';

/// A question as it is in the account.
class RemoteQuestion {
  const RemoteQuestion({
    required this.id,
    required this.qtype,
    required this.stem,
    required this.explanation,
    required this.answerSpec,
    required this.difficulty,
    required this.taxonomyNodeId,
    required this.source,
    required this.status,
    required this.version,
    required this.contentHash,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id, qtype, stem, explanation, source, status, contentHash;
  final Map<String, dynamic> answerSpec;
  final int? difficulty;
  final String? taxonomyNodeId;
  final int version;
  final DateTime? createdAt, updatedAt;

  factory RemoteQuestion.fromRow(Map<String, dynamic> r) => RemoteQuestion(
        id: r['id'] as String,
        qtype: r['qtype'] as String,
        stem: r['stem'] as String,
        explanation: (r['explanation'] as String?) ?? '',
        answerSpec: Map<String, dynamic>.from(r['answer_spec'] as Map),
        difficulty: (r['difficulty'] as num?)?.toInt(),
        taxonomyNodeId: r['taxonomy_node_id'] as String?,
        source: (r['source'] as String?) ?? '',
        status: (r['status'] as String?) ?? 'active',
        version: (r['version'] as num).toInt(),
        contentHash: (r['content_hash'] as String?) ?? '',
        createdAt: r['created_at'] == null ? null : DateTime.parse(r['created_at'] as String).toUtc(),
        updatedAt: r['updated_at'] == null ? null : DateTime.parse(r['updated_at'] as String).toUtc(),
      );

  /// The editable part, with the web's field names (used by the merge).
  Map<String, dynamic> toInput() => {
        'qtype': qtype,
        'stem': stem,
        'explanation': explanation,
        'answer': answerSpec,
        'difficulty': difficulty,
        'source': source,
        'institution': '',
        'examName': '',
        'examYear': null,
        'path': <String>[],
        'tags': <String>[],
      };
}

abstract class QuestionsRemote {
  Future<RemoteQuestion?> get(String id);
  Future<void> insert(String id, Map<String, dynamic> columns);
  Future<void> update(String id, Map<String, dynamic> columns);
  Future<void> setStatus(String id, String status);
  Future<void> delete(String id);

  /// Every question in the account (paged inside).
  Future<List<RemoteQuestion>> fetchAll();
}

/// True for a failure a later try can fix (no connection), false for one that cannot.
bool isTransientError(Object e) {
  if (e is SocketException || e is TimeoutException) return true;
  final m = e.toString().toLowerCase();
  return RegExp(r'failed host lookup|socketexception|clientexception|network|timed? ?out|offline|connection (closed|reset|refused)|software caused')
      .hasMatch(m);
}

const _columns =
    'id, qtype, stem, explanation, answer_spec, difficulty, taxonomy_node_id, source, status, content_hash, version, created_at, updated_at';

/// Talks to Supabase directly. Row-level security limits every call to the signed-in user.
class SupabaseQuestionsRemote implements QuestionsRemote {
  SupabaseQuestionsRemote(this.client, this.userId);
  final sb.SupabaseClient client;
  final String userId;

  @override
  Future<RemoteQuestion?> get(String id) async {
    final row = await client.from('questions').select(_columns).eq('id', id).maybeSingle();
    return row == null ? null : RemoteQuestion.fromRow(row);
  }

  @override
  Future<void> insert(String id, Map<String, dynamic> columns) async {
    await client.from('questions').insert({'id': id, 'user_id': userId, ...columns});
  }

  @override
  Future<void> update(String id, Map<String, dynamic> columns) async {
    await client.from('questions').update(columns).eq('id', id);
  }

  @override
  Future<void> setStatus(String id, String status) async {
    await client.from('questions').update({'status': status}).eq('id', id);
  }

  @override
  Future<void> delete(String id) async {
    await client.from('questions').delete().eq('id', id);
  }

  @override
  Future<List<RemoteQuestion>> fetchAll() async {
    const page = 1000;
    final out = <RemoteQuestion>[];
    for (var from = 0;; from += page) {
      final rows = await client.from('questions').select(_columns).order('id').range(from, from + page - 1);
      out.addAll(rows.map((r) => RemoteQuestion.fromRow(r)));
      if (rows.length < page) break;
    }
    return out;
  }
}

/// What the account needs to record a finished practice session. All calls are safe to repeat.
abstract class AttemptsRemote {
  /// 'in_progress', 'submitted', or null when the account has no such session.
  Future<String?> attemptStatus(String id);
  Future<void> insertAttemptHead(Map<String, dynamic> head);

  /// Inserts items, ignoring ones whose (attempt, position) already exist.
  Future<void> upsertItems(String attemptId, List<Map<String, dynamic>> items);
  Future<void> submitAttempt(String id, Map<String, dynamic> totals);
  Future<void> setMistakeReason(String attemptId, int position, String? reason);

  /// The newest finished sessions (heads), newest first.
  Future<List<Map<String, dynamic>>> fetchSubmittedAttempts(int limit);

  /// All items of these sessions.
  Future<List<Map<String, dynamic>>> fetchAttemptItems(List<String> attemptIds);

  /// Which of these questions still exist in the account.
  Future<Set<String>> existingQuestionIds(List<String> ids);
}

class SupabaseAttemptsRemote implements AttemptsRemote {
  SupabaseAttemptsRemote(this.client, this.userId);
  final sb.SupabaseClient client;
  final String userId;

  @override
  Future<String?> attemptStatus(String id) async {
    final row = await client.from('attempts').select('status').eq('id', id).maybeSingle();
    return row?['status'] as String?;
  }

  @override
  Future<void> insertAttemptHead(Map<String, dynamic> head) async {
    await client.from('attempts').insert({...head, 'user_id': userId});
  }

  @override
  Future<void> upsertItems(String attemptId, List<Map<String, dynamic>> items) async {
    await client.from('attempt_items').upsert(
          [for (final i in items) {...i, 'attempt_id': attemptId, 'user_id': userId}],
          onConflict: 'attempt_id,position',
          ignoreDuplicates: true,
        );
  }

  @override
  Future<void> submitAttempt(String id, Map<String, dynamic> totals) async {
    await client.from('attempts').update({'status': 'submitted', ...totals}).eq('id', id).eq('status', 'in_progress');
  }

  @override
  Future<void> setMistakeReason(String attemptId, int position, String? reason) async {
    await client
        .from('attempt_items')
        .update({'mistake_reason': reason}).eq('attempt_id', attemptId).eq('position', position);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchSubmittedAttempts(int limit) async {
    final rows = await client
        .from('attempts')
        .select('id, kind, title, instant_feedback, time_limit_sec, marks_correct, marks_wrong, question_count, '
            'score, correct_count, partial_count, wrong_count, unanswered_count, seconds_spent, started_at, submitted_at')
        .eq('status', 'submitted')
        .order('submitted_at', ascending: false)
        .limit(limit);
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchAttemptItems(List<String> attemptIds) async {
    if (attemptIds.isEmpty) return [];
    const page = 1000;
    final out = <Map<String, dynamic>>[];
    for (var from = 0;; from += page) {
      final rows = await client
          .from('attempt_items')
          .select('id, attempt_id, position, question_id, snapshot, response, flagged, is_correct, marks, credit, '
              'mistake_reason, seconds, confidence')
          .inFilter('attempt_id', attemptIds)
          .order('attempt_id')
          .order('position')
          .range(from, from + page - 1);
      out.addAll(rows.map((r) => Map<String, dynamic>.from(r)));
      if (rows.length < page) return out;
    }
  }

  @override
  Future<Set<String>> existingQuestionIds(List<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await client.from('questions').select('id').inFilter('id', ids);
    return {for (final r in rows) r['id'] as String};
  }
}

/// A revision card as it is in the account.
class RemoteCard {
  const RemoteCard(this.questionId, this.card);
  final String questionId;
  final FsrsCard card;
}

/// Revision cards and bookmarks. All calls are safe to repeat.
abstract class ReviewRemote {
  Future<List<RemoteCard>> fetchCards();
  Future<Set<String>> fetchBookmarks();
  Future<void> addCards(List<String> questionIds);
  Future<void> saveCard(String questionId, Map<String, dynamic> card);
  Future<void> removeCard(String questionId);
  Future<void> setBookmark(String questionId, bool on);
}

class SupabaseReviewRemote implements ReviewRemote {
  SupabaseReviewRemote(this.client, this.userId);
  final sb.SupabaseClient client;
  final String userId;

  @override
  Future<List<RemoteCard>> fetchCards() async {
    const page = 1000;
    final out = <RemoteCard>[];
    for (var from = 0;; from += page) {
      final rows = await client
          .from('review_cards')
          .select('question_id, state, due, stability, difficulty, reps, lapses, last_review')
          .order('question_id')
          .range(from, from + page - 1);
      for (final r in rows) {
        out.add(RemoteCard(
          r['question_id'] as String,
          FsrsCard(
            state: r['state'] as String,
            due: DateTime.parse(r['due'] as String).toUtc(),
            stability: (r['stability'] as num).toDouble(),
            difficulty: (r['difficulty'] as num).toDouble(),
            reps: (r['reps'] as num).toInt(),
            lapses: (r['lapses'] as num).toInt(),
            lastReview: r['last_review'] == null ? null : DateTime.parse(r['last_review'] as String).toUtc(),
          ),
        ));
      }
      if (rows.length < page) break;
    }
    return out;
  }

  @override
  Future<Set<String>> fetchBookmarks() async {
    const page = 1000;
    final out = <String>{};
    for (var from = 0;; from += page) {
      final rows = await client.from('bookmarks').select('question_id').order('question_id').range(from, from + page - 1);
      out.addAll(rows.map((r) => r['question_id'] as String));
      if (rows.length < page) break;
    }
    return out;
  }

  @override
  Future<void> addCards(List<String> questionIds) async {
    await client.from('review_cards').upsert(
          [for (final id in questionIds) {'user_id': userId, 'question_id': id}],
          onConflict: 'user_id,question_id',
          ignoreDuplicates: true,
        );
  }

  @override
  Future<void> saveCard(String questionId, Map<String, dynamic> card) async {
    await client.from('review_cards').upsert({...card, 'user_id': userId, 'question_id': questionId}, onConflict: 'user_id,question_id');
  }

  @override
  Future<void> removeCard(String questionId) async {
    await client.from('review_cards').delete().eq('question_id', questionId);
  }

  @override
  Future<void> setBookmark(String questionId, bool on) async {
    if (on) {
      await client.from('bookmarks').upsert({'user_id': userId, 'question_id': questionId},
          onConflict: 'user_id,question_id', ignoreDuplicates: true);
    } else {
      await client.from('bookmarks').delete().eq('question_id', questionId);
    }
  }
}

class RemoteNote {
  const RemoteNote({required this.id, required this.questionId, required this.title, required this.body, required this.updatedAt});
  final String id;
  final String? questionId;
  final String title, body;
  final DateTime? updatedAt;
}

/// Notes and the daily goal. All calls are safe to repeat.
abstract class WorkspaceRemote {
  Future<List<RemoteNote>> fetchNotes();
  Future<void> saveNote(Map<String, dynamic> note);
  Future<void> deleteNote(String id);
  Future<int?> fetchDailyGoal();
  Future<void> setDailyGoal(int n);
  Future<ExamTarget> fetchExamTarget();
  Future<void> setExamTarget(ExamTarget t);
}

class SupabaseWorkspaceRemote implements WorkspaceRemote {
  SupabaseWorkspaceRemote(this.client, this.userId);
  final sb.SupabaseClient client;
  final String userId;

  @override
  Future<List<RemoteNote>> fetchNotes() async {
    final rows = await client
        .from('notes')
        .select('id, question_id, title, body, updated_at')
        .order('updated_at', ascending: false)
        .limit(1000);
    return [
      for (final r in rows)
        RemoteNote(
          id: r['id'] as String,
          questionId: r['question_id'] as String?,
          title: (r['title'] as String?) ?? '',
          body: r['body'] as String,
          updatedAt: r['updated_at'] == null ? null : DateTime.parse(r['updated_at'] as String).toUtc(),
        )
    ];
  }

  @override
  Future<void> saveNote(Map<String, dynamic> note) async {
    final row = {...note, 'user_id': userId};
    // One note per question: writing again replaces it, whichever device wrote the first one.
    await client.from('notes').upsert(row, onConflict: note['question_id'] != null ? 'user_id,question_id' : 'id');
  }

  @override
  Future<void> deleteNote(String id) async {
    await client.from('notes').delete().eq('id', id);
  }

  @override
  Future<int?> fetchDailyGoal() async {
    final row = await client.from('user_preferences').select('daily_goal').maybeSingle();
    return (row?['daily_goal'] as num?)?.toInt();
  }

  @override
  Future<void> setDailyGoal(int n) async {
    await client.from('user_preferences').update({'daily_goal': n}).eq('user_id', userId);
  }

  @override
  Future<ExamTarget> fetchExamTarget() async {
    final row = await client.from('user_preferences').select('exam_title, exam_date, exam_subjects').maybeSingle();
    return cleanExamTarget({
      'title': row?['exam_title'],
      'date': row?['exam_date'],
      'subjectIds': row?['exam_subjects'],
    });
  }

  @override
  Future<void> setExamTarget(ExamTarget t) async {
    await client
        .from('user_preferences')
        .update({'exam_title': t.title, 'exam_date': t.date, 'exam_subjects': t.subjectIds})
        .eq('user_id', userId);
  }
}

class RemoteNode {
  const RemoteNode({required this.id, required this.parentId, required this.kind, required this.name, required this.position, required this.color});
  final String id, kind, name;
  final String? parentId, color;
  final int position;
}

/// Everything fetched from the account's structure tables.
class RemoteStructure {
  const RemoteStructure({
    required this.nodes,
    required this.tags,
    required this.collections,
    required this.tagLinks,
    required this.collectionLinks,
  });
  final List<RemoteNode> nodes;
  final Map<String, String> tags; // id -> name
  final List<({String id, String name, int position})> collections;
  final List<({String questionId, String tagId})> tagLinks;
  final List<({String collectionId, String questionId, int position})> collectionLinks;
}

/// Subjects, tags, collections and their links. All calls are safe to repeat.
abstract class StructureRemote {
  Future<RemoteStructure> fetchStructure();
  Future<void> saveNode(Map<String, dynamic> node);
  Future<void> deleteNode(String id);
  Future<void> classify(String questionId, String? nodeId);
  Future<void> saveTag(String id, String name);
  Future<void> deleteTag(String id);
  Future<void> setTagLink(String questionId, String tagId, bool on);
  Future<void> saveCollection(String id, String name, int position);
  Future<void> deleteCollection(String id);
  Future<void> setCollectionLink(String collectionId, String questionId, bool on, int position);
}

class SupabaseStructureRemote implements StructureRemote {
  SupabaseStructureRemote(this.client, this.userId);
  final sb.SupabaseClient client;
  final String userId;

  Future<List<Map<String, dynamic>>> _all(String table, String columns, String order) async {
    const page = 1000;
    final out = <Map<String, dynamic>>[];
    for (var from = 0;; from += page) {
      final rows = await client.from(table).select(columns).order(order).range(from, from + page - 1);
      out.addAll(rows.map((r) => Map<String, dynamic>.from(r)));
      if (rows.length < page) return out;
    }
  }

  @override
  Future<RemoteStructure> fetchStructure() async {
    final nodes = await _all('taxonomy_nodes', 'id, parent_id, kind, name, position, color', 'id');
    final tags = await _all('tags', 'id, name', 'id');
    final colls = await _all('collections', 'id, name, position', 'id');
    final tagLinks = await _all('question_tags', 'question_id, tag_id', 'question_id');
    final collLinks = await _all('collection_questions', 'collection_id, question_id, position', 'question_id');
    return RemoteStructure(
      nodes: [
        for (final r in nodes)
          RemoteNode(
            id: r['id'] as String,
            parentId: r['parent_id'] as String?,
            kind: r['kind'] as String,
            name: r['name'] as String,
            position: (r['position'] as num?)?.toInt() ?? 0,
            color: r['color'] as String?,
          )
      ],
      tags: {for (final r in tags) r['id'] as String: r['name'] as String},
      collections: [
        for (final r in colls) (id: r['id'] as String, name: r['name'] as String, position: (r['position'] as num?)?.toInt() ?? 0)
      ],
      tagLinks: [for (final r in tagLinks) (questionId: r['question_id'] as String, tagId: r['tag_id'] as String)],
      collectionLinks: [
        for (final r in collLinks)
          (
            collectionId: r['collection_id'] as String,
            questionId: r['question_id'] as String,
            position: (r['position'] as num?)?.toInt() ?? 0
          )
      ],
    );
  }

  @override
  Future<void> saveNode(Map<String, dynamic> node) async {
    await client.from('taxonomy_nodes').upsert({...node, 'user_id': userId}, onConflict: 'id');
  }

  @override
  Future<void> deleteNode(String id) async {
    await client.from('taxonomy_nodes').delete().eq('id', id);
  }

  @override
  Future<void> classify(String questionId, String? nodeId) async {
    await client.from('questions').update({'taxonomy_node_id': nodeId}).eq('id', questionId);
  }

  @override
  Future<void> saveTag(String id, String name) async {
    await client.from('tags').upsert({'id': id, 'user_id': userId, 'name': name}, onConflict: 'id');
  }

  @override
  Future<void> deleteTag(String id) async {
    await client.from('tags').delete().eq('id', id);
  }

  @override
  Future<void> setTagLink(String questionId, String tagId, bool on) async {
    if (on) {
      await client.from('question_tags').upsert({'question_id': questionId, 'tag_id': tagId, 'user_id': userId},
          onConflict: 'question_id,tag_id', ignoreDuplicates: true);
    } else {
      await client.from('question_tags').delete().eq('question_id', questionId).eq('tag_id', tagId);
    }
  }

  @override
  Future<void> saveCollection(String id, String name, int position) async {
    await client
        .from('collections')
        .upsert({'id': id, 'user_id': userId, 'name': name, 'position': position}, onConflict: 'id');
  }

  @override
  Future<void> deleteCollection(String id) async {
    await client.from('collections').delete().eq('id', id);
  }

  @override
  Future<void> setCollectionLink(String collectionId, String questionId, bool on, int position) async {
    if (on) {
      await client.from('collection_questions').upsert(
          {'collection_id': collectionId, 'question_id': questionId, 'user_id': userId, 'position': position},
          onConflict: 'collection_id,question_id', ignoreDuplicates: true);
    } else {
      await client.from('collection_questions').delete().eq('collection_id', collectionId).eq('question_id', questionId);
    }
  }
}

/// A flashcard as the account holds it.
class RemoteFlashcard {
  const RemoteFlashcard({required this.id, required this.front, required this.back, required this.card});
  final String id, front, back;
  final FsrsCard card;
}

class RemoteTerm {
  const RemoteTerm({required this.id, required this.term, required this.definition});
  final String id, term, definition;
}

abstract class CardsRemote {
  Future<List<RemoteFlashcard>> fetchFlashcards();
  Future<void> saveFlashcard(String id, String front, String back);
  Future<void> rateFlashcard(String id, Map<String, dynamic> schedule);
  Future<void> deleteFlashcard(String id);
  Future<List<RemoteTerm>> fetchTerms();
  Future<void> saveTerm(String id, String term, String definition);
  Future<void> deleteTerm(String id);
}

class SupabaseCardsRemote implements CardsRemote {
  SupabaseCardsRemote(this.client, this.userId);
  final sb.SupabaseClient client;
  final String userId;

  @override
  Future<List<RemoteFlashcard>> fetchFlashcards() async {
    final rows = await client
        .from('flashcards')
        .select('id, front, back, state, due, stability, difficulty, reps, lapses, last_review')
        .order('created_at', ascending: true)
        .limit(5000);
    return [
      for (final r in rows)
        RemoteFlashcard(
          id: r['id'] as String,
          front: r['front'] as String,
          back: r['back'] as String,
          card: FsrsCard(
            state: (r['state'] as String?) ?? 'new',
            due: DateTime.parse(r['due'] as String).toUtc(),
            stability: (r['stability'] as num?)?.toDouble() ?? 0,
            difficulty: (r['difficulty'] as num?)?.toDouble() ?? 0,
            reps: (r['reps'] as num?)?.toInt() ?? 0,
            lapses: (r['lapses'] as num?)?.toInt() ?? 0,
            lastReview: r['last_review'] == null ? null : DateTime.parse(r['last_review'] as String).toUtc(),
          ),
        )
    ];
  }

  @override
  Future<void> saveFlashcard(String id, String front, String back) async {
    // Only the text is written, so a card studied on another device keeps its schedule.
    await client.from('flashcards').upsert({'id': id, 'user_id': userId, 'front': front, 'back': back}, onConflict: 'id');
  }

  @override
  Future<void> rateFlashcard(String id, Map<String, dynamic> schedule) async {
    await client.from('flashcards').update(schedule).eq('id', id);
  }

  @override
  Future<void> deleteFlashcard(String id) async {
    await client.from('flashcards').delete().eq('id', id);
  }

  @override
  Future<List<RemoteTerm>> fetchTerms() async {
    final rows = await client.from('glossary_terms').select('id, term, definition').limit(5000);
    return [for (final r in rows) RemoteTerm(id: r['id'] as String, term: r['term'] as String, definition: r['definition'] as String)];
  }

  @override
  Future<void> saveTerm(String id, String term, String definition) async {
    await client.from('glossary_terms').upsert({'id': id, 'user_id': userId, 'term': term, 'definition': definition}, onConflict: 'id');
  }

  @override
  Future<void> deleteTerm(String id) async {
    await client.from('glossary_terms').delete().eq('id', id);
  }
}

/// A saved exam as the account holds it.
class RemoteExam {
  const RemoteExam({
    required this.id,
    required this.title,
    required this.instructions,
    required this.timeLimitSec,
    required this.marksCorrect,
    required this.marksWrong,
    required this.randomize,
    required this.rules,
    required this.updatedAt,
  });
  final String id, title, instructions;
  final int? timeLimitSec;
  final double marksCorrect, marksWrong;
  final bool randomize;
  final List<Map<String, dynamic>> rules;
  final DateTime? updatedAt;
}

abstract class ExamsRemote {
  Future<List<RemoteExam>> fetchExams();

  /// [row] has title, instructions, time_limit_sec, marks_correct, marks_wrong, randomize, rules.
  Future<void> saveExam(String id, Map<String, dynamic> row);
  Future<void> deleteExam(String id);
}

class SupabaseExamsRemote implements ExamsRemote {
  SupabaseExamsRemote(this.client, this.userId);
  final sb.SupabaseClient client;
  final String userId;

  @override
  Future<List<RemoteExam>> fetchExams() async {
    final rows = await client
        .from('exams')
        .select('id, title, instructions, time_limit_sec, marks_correct, marks_wrong, randomize, rules, updated_at')
        .order('updated_at', ascending: false)
        .limit(1000);
    return [
      for (final r in rows)
        RemoteExam(
          id: r['id'] as String,
          title: r['title'] as String,
          instructions: (r['instructions'] as String?) ?? '',
          timeLimitSec: (r['time_limit_sec'] as num?)?.toInt(),
          marksCorrect: (r['marks_correct'] as num).toDouble(),
          marksWrong: (r['marks_wrong'] as num).toDouble(),
          randomize: r['randomize'] as bool,
          rules: [for (final x in (r['rules'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)],
          updatedAt: r['updated_at'] == null ? null : DateTime.parse(r['updated_at'] as String).toUtc(),
        )
    ];
  }

  @override
  Future<void> saveExam(String id, Map<String, dynamic> row) async {
    await client.from('exams').upsert({...row, 'id': id, 'user_id': userId}, onConflict: 'id');
  }

  @override
  Future<void> deleteExam(String id) async {
    await client.from('exams').delete().eq('id', id);
  }
}

/// A finished focus session as the account holds it.
class RemoteFocus {
  const RemoteFocus({
    required this.id,
    required this.kind,
    required this.status,
    required this.startedAt,
    required this.endedAt,
    required this.focusSeconds,
    required this.plannedSeconds,
    required this.localDay,
  });
  final String id, kind, status, localDay;
  final DateTime startedAt, endedAt;
  final int focusSeconds;
  final int? plannedSeconds;
}

abstract class FocusRemote {
  Future<List<RemoteFocus>> fetchFocus();

  /// [row] has kind, status, started_at, ended_at, focus_seconds, planned_seconds, local_day.
  /// Sending the same id again changes nothing.
  Future<void> saveFocus(String id, Map<String, dynamic> row);
  Future<void> deleteFocus(String id);
}

class SupabaseFocusRemote implements FocusRemote {
  SupabaseFocusRemote(this.client, this.userId);
  final sb.SupabaseClient client;
  final String userId;

  @override
  Future<List<RemoteFocus>> fetchFocus() async {
    final rows = await client
        .from('focus_sessions')
        .select('id, kind, status, started_at, ended_at, focus_seconds, planned_seconds, local_day')
        .order('started_at', ascending: false)
        .limit(3000);
    return [
      for (final r in rows)
        RemoteFocus(
          id: r['id'] as String,
          kind: r['kind'] as String,
          status: r['status'] as String,
          startedAt: DateTime.parse(r['started_at'] as String).toUtc(),
          endedAt: DateTime.parse(r['ended_at'] as String).toUtc(),
          focusSeconds: (r['focus_seconds'] as num).toInt(),
          plannedSeconds: (r['planned_seconds'] as num?)?.toInt(),
          localDay: r['local_day'] as String,
        )
    ];
  }

  @override
  Future<void> saveFocus(String id, Map<String, dynamic> row) async {
    // "Do nothing on conflict": a retry of a session that already arrived adds no second row.
    await client.from('focus_sessions').upsert({...row, 'id': id, 'user_id': userId}, onConflict: 'id', ignoreDuplicates: true);
  }

  @override
  Future<void> deleteFocus(String id) async {
    await client.from('focus_sessions').delete().eq('id', id);
  }
}


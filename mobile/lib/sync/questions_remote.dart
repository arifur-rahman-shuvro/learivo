import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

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
}

import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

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
  Future<Set<String>> existingQuestionIds(List<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await client.from('questions').select('id').inFilter('id', ids);
    return {for (final r in rows) r['id'] as String};
  }
}

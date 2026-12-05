import 'dart:io';

import 'package:learivo/domain/scheduler.dart';
import 'package:learivo/sync/questions_remote.dart';

/// An in-memory account that behaves like the database: version goes up on every update.
class FakeRemote implements QuestionsRemote, AttemptsRemote, ReviewRemote, WorkspaceRemote {
  final notes = <String, RemoteNote>{};
  int? dailyGoal;
  final cards = <String, RemoteCard>{};
  final marks = <String>{};
  int cardWrites = 0;
  final attempts = <String, String>{};
  final heads = <String, Map<String, dynamic>>{};
  final items = <String, Map<int, Map<String, dynamic>>>{};
  final totals = <String, Map<String, dynamic>>{};
  int headInserts = 0;
  final rows = <String, RemoteQuestion>{};
  bool offline = false;
  int inserts = 0;

  void _check() {
    if (offline) throw const SocketException('Failed host lookup');
  }

  void put(String id, {String stem = 'Remote stem', String explanation = '', int version = 1, int difficulty = 3, String status = 'active'}) {
    rows[id] = RemoteQuestion(
      id: id,
      qtype: 'single_choice',
      stem: stem,
      explanation: explanation,
      answerSpec: {
        'options': [
          {'text': 'A', 'correct': true},
          {'text': 'B', 'correct': false},
        ]
      },
      difficulty: difficulty,
      taxonomyNodeId: null,
      source: '',
      status: status,
      version: version,
      contentHash: 'h',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
  }

  RemoteQuestion _with(RemoteQuestion o, Map<String, dynamic> c, {String? status}) => RemoteQuestion(
        id: o.id,
        qtype: (c['qtype'] as String?) ?? o.qtype,
        stem: (c['stem'] as String?) ?? o.stem,
        explanation: c.containsKey('explanation') ? (c['explanation'] as String? ?? '') : o.explanation,
        answerSpec: c['answer_spec'] != null ? Map<String, dynamic>.from(c['answer_spec'] as Map) : o.answerSpec,
        difficulty: c.containsKey('difficulty') ? c['difficulty'] as int? : o.difficulty,
        taxonomyNodeId: o.taxonomyNodeId,
        source: c.containsKey('source') ? (c['source'] as String? ?? '') : o.source,
        status: status ?? o.status,
        version: o.version + 1,
        contentHash: o.contentHash,
        createdAt: o.createdAt,
        updatedAt: DateTime.utc(2026, 1, 2),
      );

  @override
  Future<RemoteQuestion?> get(String id) async {
    _check();
    return rows[id];
  }

  @override
  Future<void> insert(String id, Map<String, dynamic> columns) async {
    _check();
    inserts++;
    put(id, stem: columns['stem'] as String, explanation: columns['explanation'] as String? ?? '', difficulty: columns['difficulty'] as int? ?? 3);
  }

  @override
  Future<void> update(String id, Map<String, dynamic> columns) async {
    _check();
    rows[id] = _with(rows[id]!, columns);
  }

  @override
  Future<void> setStatus(String id, String status) async {
    _check();
    rows[id] = _with(rows[id]!, const {}, status: status);
  }

  @override
  Future<void> delete(String id) async {
    _check();
    rows.remove(id);
  }

  @override
  Future<List<RemoteQuestion>> fetchAll() async {
    _check();
    return rows.values.toList();
  }

  @override
  Future<String?> attemptStatus(String id) async {
    _check();
    return attempts[id];
  }

  @override
  Future<void> insertAttemptHead(Map<String, dynamic> head) async {
    _check();
    headInserts++;
    attempts[head['id'] as String] = head['status'] as String;
    heads[head['id'] as String] = head;
  }

  @override
  Future<void> upsertItems(String attemptId, List<Map<String, dynamic>> rows) async {
    _check();
    final m = items.putIfAbsent(attemptId, () => {});
    for (final r in rows) {
      m.putIfAbsent(r['position'] as int, () => r);
    }
  }

  @override
  Future<void> setMistakeReason(String attemptId, int position, String? reason) async {
    _check();
    final row = items[attemptId]?[position];
    if (row != null) items[attemptId]![position] = {...row, 'mistake_reason': reason};
  }

  @override
  Future<void> submitAttempt(String id, Map<String, dynamic> t) async {
    _check();
    if (attempts[id] == 'in_progress') {
      attempts[id] = 'submitted';
      totals[id] = t;
    }
  }

  @override
  Future<Set<String>> existingQuestionIds(List<String> ids) async {
    _check();
    return {for (final i in ids) if (rows.containsKey(i)) i};
  }

  @override
  Future<List<RemoteCard>> fetchCards() async {
    _check();
    return cards.values.toList();
  }

  @override
  Future<Set<String>> fetchBookmarks() async {
    _check();
    return {...marks};
  }

  @override
  Future<void> addCards(List<String> questionIds) async {
    _check();
    for (final id in questionIds) {
      cardWrites++;
      if (!rows.containsKey(id)) throw Exception('23503 foreign key violation');
      cards.putIfAbsent(id, () => RemoteCard(id, newCard(DateTime.utc(2026, 1, 1))));
    }
  }

  @override
  Future<void> saveCard(String questionId, Map<String, dynamic> card) async {
    _check();
    cardWrites++;
    if (!rows.containsKey(questionId)) throw Exception('23503 foreign key violation');
    cards[questionId] = RemoteCard(
      questionId,
      FsrsCard(
        state: card['state'] as String,
        due: DateTime.parse(card['due'] as String),
        stability: (card['stability'] as num).toDouble(),
        difficulty: (card['difficulty'] as num).toDouble(),
        reps: card['reps'] as int,
        lapses: card['lapses'] as int,
        lastReview: card['last_review'] == null ? null : DateTime.parse(card['last_review'] as String),
      ),
    );
  }

  @override
  Future<void> removeCard(String questionId) async {
    _check();
    cards.remove(questionId);
  }

  @override
  Future<void> setBookmark(String questionId, bool on) async {
    _check();
    if (on) {
      if (!rows.containsKey(questionId)) throw Exception('23503 foreign key violation');
      marks.add(questionId);
    } else {
      marks.remove(questionId);
    }
  }

  @override
  Future<List<RemoteNote>> fetchNotes() async {
    _check();
    return notes.values.toList();
  }

  @override
  Future<void> saveNote(Map<String, dynamic> note) async {
    _check();
    final qid = note['question_id'] as String?;
    if (qid != null && !rows.containsKey(qid)) throw Exception('23503 foreign key violation');
    // One note per question, like the account's unique index.
    var id = note['id'] as String;
    if (qid != null) {
      for (final e in notes.entries) {
        if (e.value.questionId == qid) id = e.key;
      }
    }
    notes[id] = RemoteNote(id: id, questionId: qid, title: note['title'] as String, body: note['body'] as String, updatedAt: null);
  }

  @override
  Future<void> deleteNote(String id) async {
    _check();
    notes.remove(id);
  }

  @override
  Future<int?> fetchDailyGoal() async {
    _check();
    return dailyGoal;
  }

  @override
  Future<void> setDailyGoal(int n) async {
    _check();
    dailyGoal = n;
  }
}

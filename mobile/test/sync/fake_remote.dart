import 'dart:io';

import 'package:learivo/domain/goals.dart';
import 'package:learivo/domain/scheduler.dart';
import 'package:learivo/sync/questions_remote.dart';

/// An in-memory account that behaves like the database: version goes up on every update.
class FakeRemote implements QuestionsRemote, AttemptsRemote, ReviewRemote, WorkspaceRemote, StructureRemote, CardsRemote, ExamsRemote, FocusRemote {
  final focusRows = <String, RemoteFocus>{};
  final examRows = <String, RemoteExam>{};
  final flashcardRows = <String, RemoteFlashcard>{};
  final termRows = <String, RemoteTerm>{};
  final nodes = <String, Map<String, dynamic>>{};
  final tagNames = <String, String>{};
  final collNames = <String, ({String name, int position})>{};
  final tagLinks = <String>{}; // 'question:tag'
  final collLinks = <String>{}; // 'collection:question'
  final nodeOf = <String, String?>{};
  final notes = <String, RemoteNote>{};
  int? dailyGoal;
  ExamTarget examTarget = const ExamTarget();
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
    if (columns['taxonomy_node_id'] != null) await classify(id, columns['taxonomy_node_id'] as String);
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
  Future<List<Map<String, dynamic>>> fetchSubmittedAttempts(int limit) async {
    _check();
    return [
      for (final e in attempts.entries)
        if (e.value == 'submitted') {...?heads[e.key], ...?totals[e.key], 'id': e.key}
    ].take(limit).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchAttemptItems(List<String> attemptIds) async {
    _check();
    return [
      for (final id in attemptIds)
        for (final i in (items[id] ?? {}).values) {...i, 'attempt_id': id}
    ];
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

  @override
  Future<ExamTarget> fetchExamTarget() async {
    _check();
    return examTarget;
  }

  @override
  Future<void> setExamTarget(ExamTarget t) async {
    _check();
    examTarget = t;
  }

  @override
  Future<RemoteStructure> fetchStructure() async {
    _check();
    return RemoteStructure(
      nodes: [
        for (final n in nodes.values)
          RemoteNode(
              id: n['id'] as String,
              parentId: n['parent_id'] as String?,
              kind: n['kind'] as String,
              name: n['name'] as String,
              position: n['position'] as int,
              color: null)
      ],
      tags: Map.of(tagNames),
      collections: [for (final e in collNames.entries) (id: e.key, name: e.value.name, position: e.value.position)],
      tagLinks: [
        for (final l in tagLinks) (questionId: l.split(':')[0], tagId: l.split(':')[1])
      ],
      collectionLinks: [
        for (final l in collLinks) (collectionId: l.split(':')[0], questionId: l.split(':')[1], position: 0)
      ],
    );
  }

  @override
  Future<void> saveNode(Map<String, dynamic> node) async {
    _check();
    final parent = node['parent_id'] as String?;
    if (parent != null && !nodes.containsKey(parent)) throw Exception('23503 foreign key violation');
    nodes[node['id'] as String] = node;
  }

  @override
  Future<void> deleteNode(String id) async {
    _check();
    nodes.remove(id);
    nodes.removeWhere((_, n) => n['parent_id'] == id);
  }

  @override
  Future<void> classify(String questionId, String? nodeId) async {
    _check();
    if (!rows.containsKey(questionId)) throw Exception('23503 foreign key violation');
    nodeOf[questionId] = nodeId;
    final o = rows[questionId]!;
    rows[questionId] = RemoteQuestion(
      id: o.id, qtype: o.qtype, stem: o.stem, explanation: o.explanation, answerSpec: o.answerSpec,
      difficulty: o.difficulty, taxonomyNodeId: nodeId, source: o.source, status: o.status,
      version: o.version, contentHash: o.contentHash, createdAt: o.createdAt, updatedAt: o.updatedAt,
    );
  }

  @override
  Future<void> saveTag(String id, String name) async {
    _check();
    if (tagNames.entries.any((e) => e.key != id && e.value.toLowerCase() == name.toLowerCase())) {
      throw Exception('23505 duplicate key value');
    }
    tagNames[id] = name;
  }

  @override
  Future<void> deleteTag(String id) async {
    _check();
    tagNames.remove(id);
    tagLinks.removeWhere((l) => l.endsWith(':$id'));
  }

  @override
  Future<void> setTagLink(String questionId, String tagId, bool on) async {
    _check();
    if (!on) {
      tagLinks.remove('$questionId:$tagId');
      return;
    }
    if (!rows.containsKey(questionId) || !tagNames.containsKey(tagId)) throw Exception('23503 foreign key violation');
    tagLinks.add('$questionId:$tagId');
  }

  @override
  Future<void> saveCollection(String id, String name, int position) async {
    _check();
    collNames[id] = (name: name, position: position);
  }

  @override
  Future<void> deleteCollection(String id) async {
    _check();
    collNames.remove(id);
    collLinks.removeWhere((l) => l.startsWith('$id:'));
  }

  @override
  Future<void> setCollectionLink(String collectionId, String questionId, bool on, int position) async {
    _check();
    if (!on) {
      collLinks.remove('$collectionId:$questionId');
      return;
    }
    if (!rows.containsKey(questionId) || !collNames.containsKey(collectionId)) throw Exception('23503 foreign key violation');
    collLinks.add('$collectionId:$questionId');
  }

  @override
  Future<List<RemoteFlashcard>> fetchFlashcards() async {
    _check();
    return flashcardRows.values.toList();
  }

  @override
  Future<void> saveFlashcard(String id, String front, String back) async {
    _check();
    final old = flashcardRows[id];
    flashcardRows[id] = RemoteFlashcard(
        id: id,
        front: front,
        back: back,
        card: old?.card ??
            FsrsCard(state: 'new', due: DateTime.utc(2026, 1, 1), stability: 0, difficulty: 0, reps: 0, lapses: 0, lastReview: null));
  }

  @override
  Future<void> rateFlashcard(String id, Map<String, dynamic> s) async {
    _check();
    final old = flashcardRows[id];
    if (old == null) return;
    flashcardRows[id] = RemoteFlashcard(
        id: id,
        front: old.front,
        back: old.back,
        card: FsrsCard(
            state: s['state'] as String,
            due: DateTime.parse(s['due'] as String).toUtc(),
            stability: (s['stability'] as num).toDouble(),
            difficulty: (s['difficulty'] as num).toDouble(),
            reps: (s['reps'] as num).toInt(),
            lapses: (s['lapses'] as num).toInt(),
            lastReview: s['last_review'] == null ? null : DateTime.parse(s['last_review'] as String).toUtc()));
  }

  @override
  Future<void> deleteFlashcard(String id) async {
    _check();
    flashcardRows.remove(id);
  }

  @override
  Future<List<RemoteTerm>> fetchTerms() async {
    _check();
    return termRows.values.toList();
  }

  @override
  Future<void> saveTerm(String id, String term, String definition) async {
    _check();
    termRows[id] = RemoteTerm(id: id, term: term, definition: definition);
  }

  @override
  Future<void> deleteTerm(String id) async {
    _check();
    termRows.remove(id);
  }

  @override
  Future<List<RemoteExam>> fetchExams() async {
    _check();
    return examRows.values.toList();
  }

  @override
  Future<void> saveExam(String id, Map<String, dynamic> row) async {
    _check();
    examRows[id] = RemoteExam(
      id: id,
      title: row['title'] as String,
      instructions: row['instructions'] as String,
      timeLimitSec: row['time_limit_sec'] as int?,
      marksCorrect: (row['marks_correct'] as num).toDouble(),
      marksWrong: (row['marks_wrong'] as num).toDouble(),
      randomize: row['randomize'] as bool,
      rules: [for (final x in row['rules'] as List) Map<String, dynamic>.from(x as Map)],
      updatedAt: DateTime.utc(2026, 12, 6),
    );
  }

  @override
  Future<void> deleteExam(String id) async {
    _check();
    examRows.remove(id);
  }

  @override
  Future<List<RemoteFocus>> fetchFocus() async {
    _check();
    return focusRows.values.toList();
  }

  @override
  Future<void> saveFocus(String id, Map<String, dynamic> row) async {
    _check();
    focusRows.putIfAbsent(
      id,
      () => RemoteFocus(
        id: id,
        kind: row['kind'] as String,
        status: row['status'] as String,
        startedAt: DateTime.parse(row['started_at'] as String).toUtc(),
        endedAt: DateTime.parse(row['ended_at'] as String).toUtc(),
        focusSeconds: row['focus_seconds'] as int,
        plannedSeconds: row['planned_seconds'] as int?,
        localDay: row['local_day'] as String,
      ),
    );
  }

  @override
  Future<void> deleteFocus(String id) async {
    _check();
    focusRows.remove(id);
  }
}

import 'dart:io';

import 'package:learivo/sync/questions_remote.dart';

/// An in-memory account that behaves like the database: version goes up on every update.
class FakeRemote implements QuestionsRemote {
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
}

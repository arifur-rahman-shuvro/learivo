import 'dart:convert';


import '../domain/games/brain.dart';
import '../domain/insights.dart' show byArea;
import 'stats_repository.dart';
import 'db/app_database.dart';

class Best {
  const Best(this.score, this.plays);
  final int score, plays;
}

/// Reads the student's questions for Brain Gym and keeps each game's best score on this phone only.
/// What the games read when one opens.
class BrainData {
  const BrainData(this.questions, this.glossary, this.stats);
  final List<BrainQuestion> questions;
  final List<String> glossary;

  /// Accuracy per subject and chapter from finished sessions.
  final List<({String name, int correct, int total})> stats;
}

class BrainRepository {
  BrainRepository(this.db);
  final AppDatabase db;

  Future<BrainData> data() async {
    final qs = await questions();
    final terms = [for (final t in await db.select(db.glossaryTerms).get()) t.term];
    final facts = (await StatsRepository(db).load()).facts;
    return BrainData(qs, terms, [for (final a in byArea(facts, 2)) (name: a.name, correct: a.correct, total: a.total)]);
  }

  Future<List<BrainQuestion>> questions() async {
    final qs = await (db.select(db.questions)..where((t) => t.status.equals('active'))).get();
    final nodes = {for (final n in await db.select(db.taxonomyNodes).get()) n.id: n};
    List<String> pathOf(String? id) {
      final out = <String>[];
      var cur = id == null ? null : nodes[id];
      while (cur != null) {
        out.insert(0, cur.name);
        cur = cur.parentId == null ? null : nodes[cur.parentId];
      }
      return out;
    }

    return [
      for (final q in qs)
        () {
          final spec = jsonDecode(q.answerSpec) as Map<String, dynamic>;
          final o = spec['options'];
          return BrainQuestion(
            id: q.id,
            qtype: q.qtype,
            stem: q.stem,
            explanation: q.explanation ?? '',
            path: pathOf(q.taxonomyNodeId),
            blanks: spec['blanks'] is List
                ? [
                    for (final b in spec['blanks'] as List)
                      if (b is Map && b['accepted'] is List) [for (final a in b['accepted'] as List) '$a'],
                  ]
                : const [],
            options: o is List
                ? [for (final x in o) if (x is Map && x['text'] is String) (text: x['text'] as String, correct: x['correct'] == true)]
                : const [],
          );
        }(),
    ];
  }

  String _key(String game) => 'brain.$game';

  Future<Best> best(String game) async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals(_key(game)))).getSingleOrNull();
    if (row == null) return const Best(0, 0);
    try {
      final j = jsonDecode(row.value) as Map<String, dynamic>;
      int ok(Object? n) => n is num && n.isFinite && n >= 0 ? n.floor() : 0;
      return Best(ok(j['score']), ok(j['plays']));
    } catch (_) {
      return const Best(0, 0);
    }
  }

  /// Records a finished round. Returns the new best and whether this score beat the old one.
  Future<({Best best, bool record})> saveRound(String game, int score) async {
    final old = await best(game);
    final next = Best(score > old.score ? score : old.score, old.plays + 1);
    await db.into(db.kvEntries).insertOnConflictUpdate(
        KvEntriesCompanion.insert(key: _key(game), value: jsonEncode({'score': next.score, 'plays': next.plays})));
    return (best: next, record: next.score > old.score && score > 0);
  }
}

import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/insights.dart';
import 'db/app_database.dart';

/// Everything Progress shows, read from the finished sessions on this phone.
class ProgressData {
  const ProgressData(this.facts, this.sessions, this.dues);
  final List<Fact> facts;
  final List<SessionSummary> sessions;

  /// When each revision card is due.
  final List<DateTime> dues;
}

class StatsRepository {
  StatsRepository(this.db);
  final AppDatabase db;

  Future<ProgressData> load({int factLimit = 5000}) async {
    // Same rule as the web: answered questions of submitted sessions, newest first.
    final q = db.select(db.attemptItems).join([
      innerJoin(db.attempts, db.attempts.id.equalsExp(db.attemptItems.attemptId)),
    ])
      ..where(db.attempts.status.equals('submitted') &
          db.attemptItems.isCorrect.isNotNull() &
          db.attemptItems.response.isNotNull() &
          db.attempts.submittedAt.isNotNull())
      ..orderBy([OrderingTerm.desc(db.attempts.submittedAt)])
      ..limit(factLimit);
    final facts = <Fact>[];
    for (final row in await q.get()) {
      final item = row.readTable(db.attemptItems);
      final attempt = row.readTable(db.attempts);
      List<String> path = const [];
      try {
        final p = (jsonDecode(item.snapshot) as Map<String, dynamic>)['path'];
        if (p is List) path = [for (final x in p) '$x'];
      } catch (_) {}
      facts.add(Fact(
        at: attempt.submittedAt!.toLocal(),
        path: path,
        correct: item.isCorrect == true,
        reason: item.mistakeReason,
        confidence: item.confidence,
        seconds: item.seconds ?? 0,
      ));
    }
    final attempts = await (db.select(db.attempts)
          ..where((t) => t.status.equals('submitted') & t.submittedAt.isNotNull())
          ..orderBy([(t) => OrderingTerm.desc(t.submittedAt)])
          ..limit(200))
        .get();
    final sessions = [
      for (final a in attempts)
        SessionSummary(
          kind: a.kind,
          title: a.title,
          submittedAt: a.submittedAt!.toLocal(),
          questionCount: a.questionCount,
          marksCorrect: a.marksCorrect,
          score: a.score ?? 0,
          secondsSpent: a.secondsSpent,
          answered: (a.correctCount ?? 0) + a.partialCount + a.wrongCount,
          correct: a.correctCount ?? 0,
        )
    ];
    final cards = await db.select(db.reviewCards).get();
    return ProgressData(facts, sessions, [for (final c in cards) if (c.due != null) c.due!.toLocal()]);
  }
}

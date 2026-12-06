import 'dart:math';

import 'package:drift/drift.dart';

import '../domain/goals.dart';
import '../domain/insights.dart' show weakAreas;
import '../domain/practice_pick.dart';
import 'db/app_database.dart';
import 'questions_repository.dart';
import 'stats_repository.dart';
import 'workspace_repository.dart';

/// What a Smart mix would draw on right now.
class SmartPreview {
  const SmartPreview(this.due, this.weak, this.fresh, this.focus);
  final int due, weak, fresh;
  final bool focus;
}

/// Chooses the questions for a practice session: by subject, tag, collection and filter,
/// leaning towards the coming exam's subjects, or as a Smart mix. Same rules as the web.
class PracticePicker {
  PracticePicker(this.db, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _now;

  // ---------- history ----------

  /// Latest graded answer per question, from finished sessions (the web's question_history).
  Future<Map<String, Past>> past() async {
    final rows = await _answered();
    final out = <String, Past>{};
    final counts = <String, int>{};
    for (final r in rows) {
      if (r.item.isCorrect == null || r.item.response == null) continue;
      final id = r.item.questionId!;
      counts[id] = (counts[id] ?? 0) + 1;
      out.putIfAbsent(
          id,
          () => Past(
              lastCorrect: r.item.isCorrect!,
              times: 0,
              reason: r.item.mistakeReason,
              confidence: r.item.confidence));
    }
    return {
      for (final e in out.entries)
        e.key: Past(lastCorrect: e.value.lastCorrect, times: counts[e.key]!, reason: e.value.reason, confidence: e.value.confidence)
    };
  }

  /// Questions whose latest appearance in a finished session was left unanswered.
  Future<Set<String>> skipped() async {
    final seen = <String>{};
    final out = <String>{};
    for (final r in await _answered()) {
      final id = r.item.questionId!;
      if (!seen.add(id)) continue;
      if (r.item.response == null) out.add(id);
    }
    return out;
  }

  Future<List<({AttemptItem item, Attempt attempt})>> _answered() async {
    final q = db.select(db.attemptItems).join([
      innerJoin(db.attempts, db.attempts.id.equalsExp(db.attemptItems.attemptId)),
    ])
      ..where(db.attempts.status.equals('submitted') & db.attemptItems.questionId.isNotNull())
      ..orderBy([OrderingTerm.desc(db.attempts.startedAt), OrderingTerm.desc(db.attemptItems.position)]);
    return [for (final r in await q.get()) (item: r.readTable(db.attemptItems), attempt: r.readTable(db.attempts))];
  }

  Future<Set<String>> _bookmarks() async => {for (final b in await db.select(db.bookmarks).get()) b.questionId};

  /// The subject or chapter a Progress label like "Maths › Algebra" stands for, if it still exists.
  Future<String?> nodeForLabel(String label) async {
    final nodes = await _nodes();
    final byId = {for (final n in nodes) n.id: n};
    for (final n in nodes) {
      final parts = <String>[];
      TaxonomyNode? cur = n;
      while (cur != null) {
        parts.insert(0, cur.name);
        cur = cur.parentId == null ? null : byId[cur.parentId];
      }
      if (parts.join(' › ') == label) return n.id;
    }
    return null;
  }

  // ---------- pools ----------

  Future<List<TaxonomyNode>> _nodes() => db.select(db.taxonomyNodes).get();

  Set<String> _subtree(List<TaxonomyNode> nodes, String id) {
    final out = <String>{};
    void walk(String x) {
      if (!out.add(x)) return;
      for (final n in nodes.where((n) => n.parentId == x)) {
        walk(n.id);
      }
    }

    walk(id);
    return out;
  }

  /// Active questions under a subject (and its chapters), with the tag and collection, if chosen.
  Future<List<Question>> pool({String? nodeId, String? tagId, String? collectionId, int? difficulty}) async {
    final nodes = nodeId == null ? const <TaxonomyNode>[] : await _nodes();
    return QuestionsRepository(db).list(
      QuestionFilter(
        nodeIds: nodeId == null ? null : _subtree(nodes, nodeId).toList(),
        tagId: tagId,
        collectionId: collectionId,
        difficulty: difficulty,
      ),
      limit: 5000,
    );
  }

  /// Questions of the coming exam's chosen subjects, or null when there is no such exam.
  Future<bool Function(Question)?> examFocus() async {
    final now = _now();
    final exam = await WorkspaceRepository(db, now: _now).examTarget();
    final date = exam.date;
    if (date == null || (daysUntil(date, now) ?? -1) < 0) return null;
    final nodes = await _nodes();
    final tops = [for (final n in nodes) if (n.parentId == null) n.id];
    final chosen = liveSubjects(exam.subjectIds, tops);
    if (chosen.isEmpty) return null;
    final sets = [for (final id in chosen) _subtree(nodes, id)];
    return (q) => q.taxonomyNodeId != null && sets.any((s) => s.contains(q.taxonomyNodeId));
  }

  // ---------- practice ----------

  Future<List<Question>> eligible({String? nodeId, String? tagId, String? collectionId, int? difficulty, String filter = 'all'}) async {
    final rows = await pool(nodeId: nodeId, tagId: tagId, collectionId: collectionId, difficulty: difficulty);
    if (filter == 'all') return rows;
    final past = filter == 'bookmarked' ? const <String, Past>{} : await this.past();
    final ids = applyFilter(
      [for (final q in rows) q.id],
      filter,
      past,
      filter == 'bookmarked' ? await _bookmarks() : const {},
      filter == 'skipped' ? await skipped() : const {},
    ).toSet();
    return [for (final q in rows) if (ids.contains(q.id)) q];
  }

  /// How many questions a setup could draw, for the live hint on the form.
  Future<int> countAvailable({String? nodeId, String? tagId, String? collectionId, int? difficulty, String filter = 'all'}) async =>
      (await eligible(nodeId: nodeId, tagId: tagId, collectionId: collectionId, difficulty: difficulty, filter: filter)).length;

  Future<List<Question>> pick({
    String? nodeId,
    String? tagId,
    String? collectionId,
    int? difficulty,
    String filter = 'all',
    required int count,
    Random? rng,
  }) async {
    final r = rng ?? Random();
    double rand() => r.nextDouble();
    final rows = await eligible(nodeId: nodeId, tagId: tagId, collectionId: collectionId, difficulty: difficulty, filter: filter);
    // With no subject, tag or collection chosen, lean towards the subjects of the coming exam.
    final focus = nodeId == null && tagId == null && collectionId == null ? await examFocus() : null;
    return focus != null ? focusedDraw(rows, count, focus, rand) : shuffled(rows, rand).take(count).toList();
  }

  // ---------- smart mix ----------

  static const smartSize = 20;

  Future<({SmartPools pools, Set<String>? focusIds, Map<String, Question> byId})> _smart() async {
    final rows = await pool();
    final byId = {for (final q in rows) q.id: q};
    final nodes = await _nodes();
    final nodeById = {for (final n in nodes) n.id: n};
    String area(Question q) {
      final parts = <String>[];
      var cur = q.taxonomyNodeId == null ? null : nodeById[q.taxonomyNodeId];
      while (cur != null) {
        parts.insert(0, cur.name);
        cur = cur.parentId == null ? null : nodeById[cur.parentId];
      }
      return parts.take(2).join(' › ');
    }

    final now = _now().toUtc();
    final cards = await db.select(db.reviewCards).get();
    final due = [
      for (final c in cards)
        if (byId.containsKey(c.questionId) && c.due != null && !c.due!.toUtc().isAfter(now)) c.questionId
    ];
    final past = await this.past();
    final skipped = await this.skipped();
    final facts = (await StatsRepository(db).load(factLimit: 2000)).facts;
    final weakNames = {for (final a in weakAreas(facts)) a.name};
    final weak = [
      for (final q in rows)
        if (weakNames.contains(area(q)) || inGroup(past[q.id], 'overconfident') || inGroup(past[q.id], 'shaky') || skipped.contains(q.id)) q.id
    ];
    final fresh = [for (final q in rows) if (!past.containsKey(q.id)) q.id];
    final focus = await examFocus();
    return (
      pools: SmartPools(due: due, weak: weak, fresh: fresh, rest: [for (final q in rows) q.id]),
      focusIds: focus == null ? null : {for (final q in rows) if (focus(q)) q.id},
      byId: byId,
    );
  }

  List<String> _compose(SmartPools p, Set<String>? focusIds, Pick pick) =>
      focusIds != null ? composeSmartFocused(p, smartSize, focusIds.contains, pick) : composeSmart(p, smartSize, pick);

  Future<List<Question>> smartPick({Random? rng}) async {
    final r = rng ?? Random();
    final s = await _smart();
    final ids = _compose(s.pools, s.focusIds, (xs) => shuffled(xs, () => r.nextDouble()));
    return [for (final id in ids) s.byId[id]!];
  }

  Future<SmartPreview> smartPreview() async {
    final s = await _smart();
    final picked = _compose(s.pools, s.focusIds, (xs) => [...xs]).toSet();
    int within(List<String> ids) => ids.where(picked.contains).length;
    final p = s.pools;
    return SmartPreview(
      within(p.due),
      within([for (final id in p.weak) if (!p.due.contains(id)) id]),
      within([for (final id in p.fresh) if (!p.due.contains(id) && !p.weak.contains(id)) id]),
      s.focusIds != null,
    );
  }
}

import 'dart:convert';

import '../domain/import_export.dart';
import '../domain/md5.dart';
import '../domain/similarity.dart';
import 'db/app_database.dart';
import 'questions_repository.dart';
import 'structure_repository.dart';

/// Brings questions in from a file and writes the bank out as a file.
class ImportExportRepository {
  ImportExportRepository(this.db, this.questions, this.structure);
  final AppDatabase db;
  final QuestionsRepository questions;
  final StructureRepository structure;

  /// Content hashes of everything in the bank, archived questions included.
  Future<Set<String>> existingHashes() async =>
      {for (final q in await db.select(db.questions).get()) contentHash(q.stem, q.qtype)};

  /// Every question in the bank (archived too), for spotting near copies.
  Future<List<SimilarityItem>> existingForSimilarity() async => [
        for (final q in await db.select(db.questions).get())
          SimilarityItem(id: q.id, stem: q.stem, qtype: q.qtype, options: optionTexts(jsonDecode(q.answerSpec) as Map<String, dynamic>)),
      ];

  /// Adds the questions with their subjects and tags. All or nothing. Returns how many were added.
  Future<int> importQuestions(List<ImportedQuestion> rows) async {
    var n = 0;
    await db.transaction(() async {
      for (final r in rows) {
        final node = await structure.ensurePath(r.path);
        final id = await questions.create(QuestionDraft(
          qtype: r.qtype,
          stem: r.stem,
          explanation: r.explanation.isEmpty ? null : r.explanation,
          answerSpec: r.answer,
          difficulty: r.difficulty ?? 3,
          taxonomyNodeId: node,
          source: r.source.isEmpty ? null : r.source,
        ));
        for (final t in r.tags) {
          await structure.setQuestionTag(id, await structure.ensureTag(t), true);
        }
        n++;
      }
    });
    return n;
  }

  /// The bank in the web's file shape. Institution and exam fields are empty: this app does not keep them yet.
  Future<List<ImportedQuestion>> exportable({String status = 'active'}) async {
    final nodes = {for (final n in await structure.nodes()) n.id: n};
    final tagNames = {for (final t in await db.select(db.tags).get()) t.id: t.name};
    final links = await db.select(db.questionTags).get();
    final byQuestion = <String, List<String>>{};
    for (final l in links) {
      final name = tagNames[l.tagId];
      if (name != null) byQuestion.putIfAbsent(l.questionId, () => []).add(name);
    }
    final all = await (db.select(db.questions)..where((t) => t.status.equals(status))).get()
      ..sort((a, b) => (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0)));
    return [
      for (final q in all)
        ImportedQuestion(
          qtype: q.qtype,
          stem: q.stem,
          explanation: q.explanation ?? '',
          answer: Map<String, dynamic>.from(jsonDecode(q.answerSpec) as Map),
          difficulty: q.difficulty,
          source: q.source ?? '',
          institution: '',
          examName: '',
          examYear: null,
          path: _path(nodes, q.taxonomyNodeId),
          tags: (byQuestion[q.id] ?? [])..sort(),
        )
    ];
  }

  List<String> _path(Map<String, TaxonomyNode> nodes, String? id) {
    final out = <String>[];
    var cur = id == null ? null : nodes[id];
    while (cur != null) {
      out.insert(0, cur.name);
      cur = cur.parentId == null ? null : nodes[cur.parentId];
    }
    return out;
  }
}

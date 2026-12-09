import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/duplicates.dart';
import '../domain/similarity.dart';
import 'db/app_database.dart';
import 'questions_repository.dart';
import 'structure_repository.dart';

/// Reads the active questions for the duplicate finder and archives extra copies. Nothing is deleted.
class DuplicatesRepository {
  DuplicatesRepository(this.db, this.questions, this.structure);
  final AppDatabase db;
  final QuestionsRepository questions;
  final StructureRepository structure;

  static const _dismissedKey = 'duplicates.dismissed';

  Future<List<DupeItem>> load() async {
    final qs = await (db.select(db.questions)..where((t) => t.status.equals('active'))).get();
    final tagLinks = await db.select(db.questionTags).get();
    final colLinks = await db.select(db.collectionQuestions).get();
    final tags = <String, List<String>>{};
    for (final l in tagLinks) {
      (tags[l.questionId] ??= []).add(l.tagId);
    }
    final cols = <String, List<String>>{};
    for (final l in colLinks) {
      (cols[l.questionId] ??= []).add(l.collectionId);
    }
    return [
      for (final q in qs)
        DupeItem(
          id: q.id,
          stem: q.stem,
          qtype: q.qtype,
          createdAt: q.createdAt?.toUtc().toIso8601String() ?? '',
          tagIds: tags[q.id] ?? const [],
          collectionIds: cols[q.id] ?? const [],
          options: optionTexts(jsonDecode(q.answerSpec) as Map<String, dynamic>),
        ),
    ];
  }

  /// Moves the extras' tags and collections to the question that stays, then archives the extras.
  /// Returns how many were archived.
  Future<int> merge(DuplicateGroup g) async {
    for (final t in g.moveTags) {
      await structure.setQuestionTag(g.keep.id, t, true);
    }
    for (final c in g.moveCollections) {
      await structure.setQuestionCollection(g.keep.id, c, true);
    }
    for (final e in g.extras) {
      await questions.setArchived(e.id, true);
    }
    return g.extras.length;
  }

  Future<Set<String>> dismissed() async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals(_dismissedKey))).getSingleOrNull();
    if (row == null) return {};
    try {
      return {for (final x in jsonDecode(row.value) as List) '$x'};
    } catch (_) {
      return {};
    }
  }

  Future<void> dismiss(String pairKeyValue) async {
    final all = {...await dismissed(), pairKeyValue}.toList();
    final keep = all.length > 2000 ? all.sublist(all.length - 2000) : all;
    await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: _dismissedKey, value: jsonEncode(keep)));
  }
}

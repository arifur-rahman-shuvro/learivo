import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  Questions,
  QuestionVersions,
  TaxonomyNodes,
  Tags,
  QuestionTags,
  Collections,
  CollectionQuestions,
  Exams,
  Attempts,
  AttemptItems,
  Bookmarks,
  Notes,
  ReviewCards,
  Flashcards,
  GlossaryTerms,
  FocusSessions,
  KvEntries,
  Outbox,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Opens the database file that belongs to one user. Different users never share a file.
  factory AppDatabase.forUser(String userId) =>
      AppDatabase(driftDatabase(name: 'learivo_${userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}'));

  @override
  int get schemaVersion => 1;

  /// Number of changes still waiting to be sent (drives the "unsent changes" warning).
  Future<int> pendingChangeCount() async {
    final count = outbox.seq.count();
    final row = await (selectOnly(outbox)..addColumns([count])).getSingle();
    return row.read(count) ?? 0;
  }
}

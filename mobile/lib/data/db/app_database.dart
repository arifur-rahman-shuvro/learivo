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
  Books,
  BookBookmarks,
  BookHighlights,
  KvEntries,
  Outbox,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Opens the database file that belongs to one user. Different users never share a file.
  factory AppDatabase.forUser(String userId) =>
      AppDatabase(driftDatabase(name: 'learivo_${userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}'));

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // v2: practice sessions keep their title, limits, marking and result counts.
            await m.addColumn(attempts, attempts.title);
            await m.addColumn(attempts, attempts.timeLimitSec);
            await m.addColumn(attempts, attempts.marksCorrect);
            await m.addColumn(attempts, attempts.marksWrong);
            await m.addColumn(attempts, attempts.partialCount);
            await m.addColumn(attempts, attempts.wrongCount);
            await m.addColumn(attempts, attempts.unansweredCount);
          }
          if (from < 3) {
            // v3: saved exams keep their instructions and last change time.
            await m.addColumn(exams, exams.instructions);
            await m.addColumn(exams, exams.updatedAt);
          }
          if (from < 4) {
            // v4: PDF books kept on this phone.
            await m.createTable(books);
          }
          if (from < 5) {
            // v5: bookmarks and highlights in books.
            await m.createTable(bookBookmarks);
            await m.createTable(bookHighlights);
          }
          if (from < 6 && from >= 4) {
            // v6: reading time per book. (Older databases get the books table with this column already.)
            await m.addColumn(books, books.readSeconds);
          }
        },
      );

  /// Number of changes still waiting to be sent (drives the "unsent changes" warning).
  Future<int> pendingChangeCount() async {
    final count = outbox.seq.count();
    final row = await (selectOnly(outbox)..addColumns([count])).getSingle();
    return row.read(count) ?? 0;
  }
}

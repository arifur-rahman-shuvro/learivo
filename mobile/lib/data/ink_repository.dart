import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/pdf_ink.dart';
import 'db/app_database.dart';

/// Pen strokes per book. Kept on this phone only (like the web, where they live in the browser), as
/// one stored list per book.
class InkRepository {
  InkRepository(this.db);
  final AppDatabase db;

  static String key(String bookId) => 'ink.$bookId';

  Future<List<InkStroke>> load(String bookId) async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals(key(bookId)))).getSingleOrNull();
    if (row == null) return [];
    try {
      final j = jsonDecode(row.value);
      if (j is! List) return [];
      return [
        for (final x in j)
          if (InkStroke.fromJson(x) case final s?) s,
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> save(String bookId, List<InkStroke> strokes) async {
    if (strokes.isEmpty) {
      await clear(bookId);
      return;
    }
    await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: key(bookId), value: jsonEncode([for (final s in strokes) s.toJson()])));
  }

  Future<void> clear(String bookId) => (db.delete(db.kvEntries)..where((t) => t.key.equals(key(bookId)))).go();
}

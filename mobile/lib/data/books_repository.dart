import 'dart:typed_data';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import 'book_files.dart';
import 'db/app_database.dart';
import 'file_gateway.dart' show maxBookBytes;

/// The student's PDF books on this phone. Not synced: like the web, books stay on the device.
class BooksRepository {
  BooksRepository(this.db, this.files, {DateTime Function()? now, String Function()? idFactory})
      : _now = now ?? DateTime.now,
        _newId = idFactory ?? newId;
  final AppDatabase db;
  final BookFiles files;
  final DateTime Function() _now;
  final String Function() _newId;

  /// Most recently opened (or added) first.
  Future<List<Book>> list() async {
    final rows = await db.select(db.books).get();
    rows.sort((a, b) => (b.openedAt ?? b.addedAt).compareTo(a.openedAt ?? a.addedAt));
    return rows;
  }

  Future<Book?> get(String id) => (db.select(db.books)..where((t) => t.id.equals(id))).getSingleOrNull();

  static String titleFrom(String fileName) {
    final t = fileName.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '').replaceAll(RegExp(r'[_]+'), ' ').trim();
    return t.isEmpty ? 'Untitled book' : t;
  }

  /// Keeps the file and a record of it. Throws [FormatException] with a message to show the student.
  Future<Book> add(String fileName, Uint8List bytes) async {
    if (bytes.isEmpty) throw const FormatException('That file is empty.');
    if (bytes.length > maxBookBytes) throw const FormatException('That PDF is larger than 100 MB. Use a smaller file.');
    // Every PDF starts with %PDF- somewhere in its first kilobyte.
    final head = String.fromCharCodes(bytes.sublist(0, bytes.length < 1024 ? bytes.length : 1024));
    if (!head.contains('%PDF-')) throw const FormatException('That file is not a PDF.');
    final id = _newId();
    await files.write(id, bytes);
    final now = _now().toUtc();
    try {
      await db.into(db.books).insert(BooksCompanion.insert(
            id: id,
            title: titleFrom(fileName),
            fileName: fileName,
            sizeBytes: bytes.length,
            addedAt: now,
          ));
    } catch (_) {
      await files.delete(id);
      rethrow;
    }
    return (await get(id))!;
  }

  Future<void> rename(String id, String title) async {
    final t = title.trim();
    if (t.isEmpty) throw const FormatException('Give the book a title.');
    if (t.length > 200) throw const FormatException('The title is too long.');
    await (db.update(db.books)..where((r) => r.id.equals(id))).write(BooksCompanion(title: Value(t)));
  }

  /// Remembers the page and marks the book as just opened.
  Future<void> saveProgress(String id, int page) =>
      (db.update(db.books)..where((r) => r.id.equals(id))).write(BooksCompanion(lastPage: Value(page < 1 ? 1 : page), openedAt: Value(_now().toUtc())));

  Future<void> remove(String id) async {
    await (db.delete(db.books)..where((r) => r.id.equals(id))).go();
    await files.delete(id);
  }
}

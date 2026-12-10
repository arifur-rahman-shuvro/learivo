import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import '../domain/pdf_marks.dart';
import '../domain/reading_theme.dart';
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

  static const _themeKey = 'pref.reader_theme';

  /// The reading theme chosen for the PDF reader (kept on this phone).
  Future<ReadingTheme> readerTheme() async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals(_themeKey))).getSingleOrNull();
    return ReadingTheme.parse(row?.value);
  }

  Future<void> setReaderTheme(ReadingTheme t) =>
      db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: _themeKey, value: t.name));

  Future<void> rename(String id, String title) async {
    final t = title.trim();
    if (t.isEmpty) throw const FormatException('Give the book a title.');
    if (t.length > 200) throw const FormatException('The title is too long.');
    await (db.update(db.books)..where((r) => r.id.equals(id))).write(BooksCompanion(title: Value(t)));
  }

  /// Remembers the page and marks the book as just opened.
  Future<void> saveProgress(String id, int page) =>
      (db.update(db.books)..where((r) => r.id.equals(id))).write(BooksCompanion(lastPage: Value(page < 1 ? 1 : page), openedAt: Value(_now().toUtc())));

  /// Adds reading time (seconds) to a book. Ignores zero and negative amounts.
  Future<void> addReadingTime(String id, int seconds) async {
    if (seconds <= 0) return;
    await db.customUpdate(
      'UPDATE books SET read_seconds = read_seconds + ? WHERE id = ?',
      variables: [Variable.withInt(seconds), Variable.withString(id)],
      updates: {db.books},
    );
  }

  Future<void> remove(String id) async {
    await (db.delete(db.bookBookmarks)..where((r) => r.bookId.equals(id))).go();
    await (db.delete(db.bookHighlights)..where((r) => r.bookId.equals(id))).go();
    await (db.delete(db.kvEntries)..where((r) => r.key.equals('ink.$id'))).go();
    await (db.delete(db.books)..where((r) => r.id.equals(id))).go();
    await files.delete(id);
  }

  // ---------- bookmarks ----------

  Future<List<BookBookmark>> bookmarks(String bookId) =>
      (db.select(db.bookBookmarks)..where((t) => t.bookId.equals(bookId))..orderBy([(t) => OrderingTerm.asc(t.page)])).get();

  /// Marks the page, or removes the mark when it is already marked. Returns true when marked now.
  Future<bool> toggleBookmark(String bookId, int page) async {
    final existing = await (db.select(db.bookBookmarks)..where((t) => t.bookId.equals(bookId) & t.page.equals(page))).get();
    if (existing.isNotEmpty) {
      await (db.delete(db.bookBookmarks)..where((t) => t.bookId.equals(bookId) & t.page.equals(page))).go();
      return false;
    }
    await db.into(db.bookBookmarks).insert(BookBookmarksCompanion.insert(
          id: _newId(),
          bookId: bookId,
          page: page,
          label: 'Page $page',
          createdAt: _now().toUtc(),
        ));
    return true;
  }

  Future<void> deleteBookmark(String id) => (db.delete(db.bookBookmarks)..where((t) => t.id.equals(id))).go();

  // ---------- highlights ----------

  static const noteLimit = 1000;

  Future<List<BookHighlight>> highlights(String bookId) => (db.select(db.bookHighlights)
        ..where((t) => t.bookId.equals(bookId))
        ..orderBy([(t) => OrderingTerm.asc(t.page), (t) => OrderingTerm.asc(t.createdAt)]))
      .get();

  static List<PageRect> rectsOf(BookHighlight h) => [
        for (final r in jsonDecode(h.rects) as List)
          PageRect((r['x'] as num).toDouble(), (r['y'] as num).toDouble(), (r['w'] as num).toDouble(), (r['h'] as num).toDouble())
      ];

  /// Saves marked text. Returns null when there is nothing to mark.
  Future<String?> addHighlight(String bookId, int page, List<PageRect> rects, String text, {String color = 'yellow'}) async {
    if (rects.isEmpty) return null;
    final id = _newId();
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    await db.into(db.bookHighlights).insert(BookHighlightsCompanion.insert(
          id: id,
          bookId: bookId,
          page: page,
          rects: jsonEncode([for (final r in rects) {'x': r.x, 'y': r.y, 'w': r.w, 'h': r.h}]),
          quote: clean.length > 500 ? clean.substring(0, 500) : clean,
          color: Value(highlightColors.contains(color) ? color : 'yellow'),
          createdAt: _now().toUtc(),
        ));
    return id;
  }

  Future<void> updateHighlight(String id, {String? note, String? color}) async {
    if (note != null && note.length > noteLimit) throw const FormatException('The note is too long (1000 characters at most).');
    await (db.update(db.bookHighlights)..where((t) => t.id.equals(id))).write(BookHighlightsCompanion(
      note: note == null ? const Value.absent() : Value(note),
      color: color == null || !highlightColors.contains(color) ? const Value.absent() : Value(color),
    ));
  }

  Future<void> deleteHighlight(String id) => (db.delete(db.bookHighlights)..where((t) => t.id.equals(id))).go();
}

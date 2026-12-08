import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/books_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/domain/reading_theme.dart';

import 'books_test.dart' show MemoryBookFiles;

void main() {
  test('normal leaves colours alone', () {
    expect(ReadingTheme.normal.apply(10, 200, 99), (10, 200, 99));
  });

  test('sepia turns white into cream and keeps black', () {
    final (r, g, b) = ReadingTheme.sepia.apply(255, 255, 255);
    expect(r > g && g > b, isTrue, reason: 'warm: red highest, blue lowest');
    expect(r, greaterThan(230));
    expect(ReadingTheme.sepia.apply(0, 0, 0), (0, 0, 0));
  });

  test('night turns white pages dark and black text light', () {
    final (r, g, b) = ReadingTheme.night.apply(255, 255, 255);
    expect([r, g, b].every((c) => c <= 2), isTrue);
    final (r2, g2, b2) = ReadingTheme.night.apply(0, 0, 0);
    expect([r2, g2, b2].every((c) => c >= 253), isTrue);
  });

  test('night keeps a yellow highlight yellowish (red and green above blue)', () {
    final (r, g, b) = ReadingTheme.night.apply(255, 235, 59);
    expect(r > b && g > b, isTrue);
  });

  test('parse falls back to normal', () {
    expect(ReadingTheme.parse('night'), ReadingTheme.night);
    expect(ReadingTheme.parse('nonsense'), ReadingTheme.normal);
    expect(ReadingTheme.parse(null), ReadingTheme.normal);
  });

  test('the chosen theme is remembered', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final books = BooksRepository(db, MemoryBookFiles());
    expect(await books.readerTheme(), ReadingTheme.normal);
    await books.setReaderTheme(ReadingTheme.night);
    expect(await books.readerTheme(), ReadingTheme.night);
    await books.setReaderTheme(ReadingTheme.sepia);
    expect(await books.readerTheme(), ReadingTheme.sepia);
    await db.close();
  });
}

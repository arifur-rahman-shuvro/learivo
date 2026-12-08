import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/books_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/domain/reading_clock.dart';

import 'books_test.dart' show MemoryBookFiles, pdf;

void main() {
  test('clock counts only while running and keeps the leftover fraction', () {
    var now = DateTime.utc(2026, 12, 8, 6);
    final c = ReadingClock(() => now);
    expect(c.take(), 0);
    c.start();
    now = now.add(const Duration(milliseconds: 1500));
    expect(c.take(), 1);
    now = now.add(const Duration(milliseconds: 600)); // 0.5 s carried + 0.6 s = 1.1 s
    expect(c.take(), 1);
    c.stop();
    now = now.add(const Duration(minutes: 10)); // background time is not counted
    expect(c.take(), 0);
    c.start();
    now = now.add(const Duration(seconds: 5));
    c.stop();
    expect(c.take(), 5);
    expect(c.running, isFalse);
  });

  test('time text', () {
    expect(readingTimeText(0), 'under a minute');
    expect(readingTimeText(59), 'under a minute');
    expect(readingTimeText(60), '1 min');
    expect(readingTimeText(12 * 60 + 30), '12 min');
    expect(readingTimeText(3600), '1 h 00 min');
    expect(readingTimeText(3600 + 5 * 60), '1 h 05 min');
    expect(readingTimeText(2 * 3600 + 59 * 60), '2 h 59 min');
  });

  test('reading time adds up on the book and ignores zero or negative', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final books = BooksRepository(db, MemoryBookFiles());
    final b = await books.add('a.pdf', pdf('x'));
    expect(b.readSeconds, 0);
    await books.addReadingTime(b.id, 90);
    await books.addReadingTime(b.id, 30);
    await books.addReadingTime(b.id, 0);
    await books.addReadingTime(b.id, -5);
    expect((await books.get(b.id))!.readSeconds, 120);
    await db.close();
  });
}

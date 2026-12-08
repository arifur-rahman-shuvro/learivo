import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/book_files.dart';
import 'package:learivo/data/books_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/books/books_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'books_test.dart' show MemoryBookFiles, pdf;
import 'fake_auth.dart';

void main() {
  testWidgets('Books shows each book\'s reading time and the total', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final files = MemoryBookFiles();
    final repo = BooksRepository(db, files);
    final a = (await tester.runAsync(() => repo.add('Anatomy.pdf', pdf('a'))))!;
    final b = (await tester.runAsync(() => repo.add('Physiology.pdf', pdf('b'))))!;
    await tester.runAsync(() async {
      await repo.addReadingTime(a.id, 20 * 60);
      await repo.addReadingTime(b.id, 45 * 60 + 30);
    });
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        bookFilesProvider.overrideWithValue(files),
      ],
      child: const MaterialApp(home: BooksScreen()),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.textContaining('read 20 min'), findsOneWidget);
    expect(find.textContaining('read 45 min'), findsOneWidget);
    expect(find.text('Total reading time: 1 h 05 min'), findsOneWidget);
  });
}

import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/book_files.dart';
import 'package:learivo/data/books_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/file_gateway.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/domain/pdf_marks.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/books/books_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';

class MemoryBookFiles implements BookFiles {
  final stored = <String, Uint8List>{};
  @override
  Future<void> write(String id, Uint8List bytes) async => stored[id] = bytes;
  @override
  Future<String?> pathOf(String id) async => stored.containsKey(id) ? '/memory/$id.pdf' : null;
  @override
  Future<void> delete(String id) async => stored.remove(id);
}

class PdfFiles implements FileGateway {
  PickedBytes? next;
  @override
  Future<PickedText?> pickText() async => null;
  @override
  Future<void> shareText(String fileName, String mimeType, String content) async {}
  @override
  Future<PickedBytes?> pickPdf() async => next;
}

Uint8List pdf([String body = '']) => Uint8List.fromList('%PDF-1.4\n$body\n%%EOF'.codeUnits);

void main() {
  late AppDatabase db;
  late MemoryBookFiles files;
  late BooksRepository books;
  var tick = 0;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    files = MemoryBookFiles();
    n = 0;
    tick = 0;
    books = BooksRepository(db, files, now: () => DateTime.utc(2026, 12, 6).add(Duration(seconds: ++tick)), idFactory: () => 'b${++n}');
  });
  tearDown(() => db.close());

  test('add keeps the file and a record; the title comes from the file name', () async {
    final b = await books.add('Gray_Anatomy 40th.PDF', pdf('x'));
    expect(b.title, 'Gray Anatomy 40th');
    expect(b.lastPage, 1);
    expect(b.openedAt, isNull);
    expect(files.stored.keys, ['b1']);
    expect(BooksRepository.titleFrom('.pdf'), 'Untitled book');
  });

  test('add refuses files that are not PDFs, empty, and leaves nothing behind', () async {
    await expectLater(books.add('a.pdf', Uint8List(0)), throwsA(isA<FormatException>().having((e) => e.message, 'm', 'That file is empty.')));
    await expectLater(books.add('a.pdf', Uint8List.fromList('hello'.codeUnits)), throwsA(isA<FormatException>().having((e) => e.message, 'm', 'That file is not a PDF.')));
    expect(files.stored, isEmpty);
    expect(await books.list(), isEmpty);
  });

  test('progress is remembered and the last opened book comes first', () async {
    final a = await books.add('a.pdf', pdf());
    final b = await books.add('b.pdf', pdf());
    expect((await books.list()).map((x) => x.id), [b.id, a.id]);
    await books.saveProgress(a.id, 17);
    final list = await books.list();
    expect(list.first.id, a.id);
    expect(list.first.lastPage, 17);
    await books.saveProgress(a.id, 0);
    expect((await books.get(a.id))!.lastPage, 1);
  });

  test('rename is validated; remove deletes the record and the file', () async {
    final a = await books.add('a.pdf', pdf());
    await expectLater(books.rename(a.id, '  '), throwsA(isA<FormatException>()));
    await books.rename(a.id, '  Physiology ');
    expect((await books.get(a.id))!.title, 'Physiology');
    await books.remove(a.id);
    expect(await books.get(a.id), isNull);
    expect(files.stored, isEmpty);
  });

  test('bookmarks toggle per page and highlights keep their boxes, note and colour', () async {
    final a = await books.add('a.pdf', pdf());
    expect(await books.toggleBookmark(a.id, 5), isTrue);
    expect(await books.toggleBookmark(a.id, 2), isTrue);
    expect((await books.bookmarks(a.id)).map((b) => (b.page, b.label)), [(2, 'Page 2'), (5, 'Page 5')]);
    expect(await books.toggleBookmark(a.id, 5), isFalse);
    expect((await books.bookmarks(a.id)).map((b) => b.page), [2]);

    expect(await books.addHighlight(a.id, 3, const [], 'nothing'), isNull);
    final id = await books.addHighlight(a.id, 3, const [PageRect(0.1, 0.2, 0.3, 0.01)], '  Some\n  marked   text ', color: 'nope');
    var h = (await books.highlights(a.id)).single;
    expect(h.quote, 'Some marked text');
    expect(h.color, 'yellow', reason: 'an unknown colour falls back to yellow');
    expect(BooksRepository.rectsOf(h).single.w, 0.3);
    await books.updateHighlight(id!, note: 'remember', color: 'pink');
    h = (await books.highlights(a.id)).single;
    expect([h.note, h.color], ['remember', 'pink']);
    await expectLater(books.updateHighlight(id, note: 'x' * 1001), throwsA(isA<FormatException>()));

    // Marks belong to their book and go with it.
    final b = await books.add('b.pdf', pdf());
    await books.toggleBookmark(b.id, 1);
    await books.remove(a.id);
    expect(await books.highlights(a.id), isEmpty);
    expect(await books.bookmarks(a.id), isEmpty);
    expect(await books.bookmarks(b.id), hasLength(1));
  });

  test('a version 3 database upgrades to add the books tables', () async {
    final raw = NativeDatabase.memory(setup: (d) {
      d.execute('PRAGMA user_version = 3');
    });
    final old = AppDatabase(raw);
    addTearDown(old.close);
    // The file says version 3, so opening it runs the upgrade, which must create the books table.
    await old.into(old.books).insert(BooksCompanion.insert(id: 'x', title: 'T', fileName: 'T.pdf', sizeBytes: 1, addedAt: DateTime.utc(2026)));
    expect((await old.select(old.books).get()).single.lastPage, 1);
    expect(await old.select(old.bookBookmarks).get(), isEmpty);
    expect(await old.select(old.bookHighlights).get(), isEmpty);
  });

  test('a version 5 database upgrades to add reading time and keeps its books', () async {
    final raw = NativeDatabase.memory(setup: (d) {
      d.execute('''CREATE TABLE books (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, file_name TEXT NOT NULL,
        size_bytes INTEGER NOT NULL, added_at INTEGER NOT NULL, opened_at INTEGER NULL, last_page INTEGER NOT NULL DEFAULT 1)''');
      d.execute("INSERT INTO books (id, title, file_name, size_bytes, added_at, last_page) VALUES ('old', 'Old', 'Old.pdf', 5, 1767225600, 7)");
      d.execute('PRAGMA user_version = 5');
    });
    final old = AppDatabase(raw);
    addTearDown(old.close);
    final b = (await old.select(old.books).get()).single;
    expect((b.id, b.lastPage, b.readSeconds), ('old', 7, 0));
  });

  testWidgets('Books screen: add a PDF, see it listed, and remove it', (tester) async {
    final gateway = PdfFiles();
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        bookFilesProvider.overrideWithValue(files),
        fileGatewayProvider.overrideWithValue(gateway),
      ],
      child: const MaterialApp(home: BooksScreen()),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.textContaining('No books yet'), findsOneWidget);

    gateway.next = PickedBytes('Notes_week1.pdf', pdf('abc'));
    await tester.tap(find.text('Add a PDF'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('Notes week1'), findsOneWidget);
    expect(find.textContaining('not opened yet'), findsOneWidget);

    gateway.next = PickedBytes('fake.pdf', Uint8List.fromList('nope'.codeUnits));
    await tester.tap(find.text('Add a PDF'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('That file is not a PDF.'), findsOneWidget);

    await tester.tap(find.byTooltip('More for Notes week1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('Notes week1'), findsNothing);
    expect(files.stored, isEmpty);
  });
}

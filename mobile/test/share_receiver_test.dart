import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/share_receiver.dart';
import 'package:learivo/data/books_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/platform/shared_files.dart';
import 'package:material_ui/material_ui.dart';

import 'books_test.dart' show MemoryBookFiles, pdf;

class FakeShared implements SharedPdfSource {
  SharedPdf? pending;
  final _c = StreamController<SharedPdf>.broadcast();
  @override
  Future<SharedPdf?> takePending() async {
    final p = pending;
    pending = null;
    return p;
  }

  @override
  Stream<SharedPdf> get incoming => _c.stream;
  void arrive(SharedPdf p) => _c.add(p);
}

SharedPdf shared(String name, Uint8List bytes) => SharedPdf(name, () async => bytes);

void main() {
  late AppDatabase db;
  late MemoryBookFiles files;
  late FakeShared source;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    files = MemoryBookFiles();
    source = FakeShared();
  });
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPdfSourceProvider.overrideWithValue(source),
        booksRepositoryProvider.overrideWithValue(BooksRepository(db, files)),
      ],
      child: const MaterialApp(home: Scaffold(body: ShareReceiver(child: Text('home')))),
    ));
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) => tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300))).then((_) => tester.pump());

  testWidgets('a PDF shared while the app is open is added to Books', (tester) async {
    await open(tester);
    await tester.runAsync(() async => source.arrive(shared('Pharmacology_notes.pdf', pdf('a'))));
    await settle(tester);
    expect(find.text('Added "Pharmacology notes" to Books.'), findsOneWidget);
    final list = (await tester.runAsync(() => BooksRepository(db, files).list()))!;
    expect(list.map((b) => b.title), ['Pharmacology notes']);
  });

  testWidgets('a PDF that arrived before the app was ready is added at start', (tester) async {
    source.pending = shared('early.pdf', pdf('b'));
    await open(tester);
    await settle(tester);
    expect(find.text('Added "early" to Books.'), findsOneWidget);
    expect(source.pending, isNull);
  });

  testWidgets('a file that is not a PDF is refused with a message', (tester) async {
    await open(tester);
    await tester.runAsync(() async => source.arrive(shared('fake.pdf', Uint8List.fromList('hello'.codeUnits))));
    await settle(tester);
    expect(find.text('That file is not a PDF.'), findsOneWidget);
    final list = (await tester.runAsync(() => BooksRepository(db, files).list()))!;
    expect(list, isEmpty);
  });
}

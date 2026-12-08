import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/share_receiver.dart';
import 'package:learivo/data/books_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/workspace_repository.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/sync/questions_remote.dart';
import 'package:learivo/platform/shared_files.dart';
import 'package:material_ui/material_ui.dart';

import 'books_test.dart' show MemoryBookFiles, pdf;
import 'fake_auth.dart';
import 'sync/fake_remote.dart';

class FakeShared implements SharedSource {
  SharedItem? pending;
  final _c = StreamController<SharedItem>.broadcast();
  @override
  Future<SharedItem?> takePending() async {
    final p = pending;
    pending = null;
    return p;
  }

  @override
  Stream<SharedItem> get incoming => _c.stream;
  void arrive(SharedItem p) => _c.add(p);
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
        sharedSourceProvider.overrideWithValue(source),
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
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

  testWidgets('shared text becomes a note titled by the subject, or the first line', (tester) async {
    await open(tester);
    await tester.runAsync(() async {
      source.arrive(const SharedText('Beta blockers end in -olol\nand slow the heart.', subject: 'Pharm tip'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      source.arrive(const SharedText('Second one\nbody line'));
    });
    await settle(tester);
    expect(find.text('Saved as a note. Open Notes to see it.'), findsWidgets);
    final notes = (await tester.runAsync(() => WorkspaceRepository(db).notes()))!;
    expect(notes.map((n) => n.title).toSet(), {'Pharm tip', 'Second one'});
    expect(notes.firstWhere((n) => n.title == 'Pharm tip').body, startsWith('Beta blockers'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shared text that is too long is refused, not cut', (tester) async {
    await open(tester);
    await tester.runAsync(() async => source.arrive(SharedText('x' * 10001)));
    await settle(tester);
    expect(find.textContaining('longer than 10,000'), findsOneWidget);
    expect((await tester.runAsync(() => WorkspaceRepository(db).notes()))!, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  test('note title: subject wins, long first lines are shortened', () {
    expect(shareNoteTitle(const SharedText('abc', subject: ' S ')), 'S');
    expect(shareNoteTitle(SharedText('x' * 100)).length, 80);
  });
}

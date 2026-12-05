import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/cards_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/domain/scheduler.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/cards/flashcards_screen.dart';
import 'package:learivo/features/cards/glossary_screen.dart';
import 'package:learivo/sync/questions_remote.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:learivo/sync/sync_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

void main() {
  late AppDatabase db;
  late FakeRemote remote;
  late SyncEngine engine;
  late CardsRepository repo;
  late DateTime clock;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    engine = SyncEngine(db, remote);
    clock = DateTime.utc(2026, 12, 5, 12);
    repo = CardsRepository(db, now: () => clock);
  });
  tearDown(() => db.close());

  test('web messages for empty and long text', () async {
    await expectLater(repo.saveFlashcard(front: ' ', back: 'x'), throwsA(isA<FormatException>().having((e) => e.message, 'm', 'Write the front of the card.')));
    await expectLater(repo.saveFlashcard(front: 'x', back: 'y' * 5001), throwsA(isA<FormatException>().having((e) => e.message, 'm', 'The back is too long.')));
    await expectLater(repo.saveTerm(term: 'a' * 81, definition: 'x'), throwsA(isA<FormatException>()));
  });

  test('a card syncs, is studied, edited and deleted', () async {
    final id = await repo.saveFlashcard(front: 'Aorta?', back: 'Largest artery');
    expect(await repo.dueCount(), 1);
    await engine.sync();
    expect(remote.flashcardRows[id]!.back, 'Largest artery');

    final next = await repo.rateFlashcard(id, 3);
    expect(next.reps, 1);
    expect(await repo.dueCount(), 0);
    await engine.sync();
    expect(remote.flashcardRows[id]!.card.reps, 1);
    expect(remote.flashcardRows[id]!.card.due.isAfter(clock), isTrue);

    await repo.saveFlashcard(id: id, front: 'Aorta?', back: 'Largest artery of the body');
    await engine.sync();
    expect(remote.flashcardRows[id]!.back, 'Largest artery of the body');
    expect(remote.flashcardRows[id]!.card.reps, 1, reason: 'editing text keeps the schedule');

    await repo.deleteFlashcard(id);
    await engine.sync();
    expect(remote.flashcardRows, isEmpty);
    expect(await repo.flashcards(), isEmpty);
  });

  test('study offline: text is sent before the rating, and nothing is lost', () async {
    remote.offline = true;
    final id = await repo.saveFlashcard(front: 'Q', back: 'A');
    await repo.rateFlashcard(id, 4);
    final r = await engine.sync();
    expect(r.transient, isTrue);
    remote.offline = false;
    await engine.sync();
    expect(remote.flashcardRows[id]!.card.reps, 1);
    expect(await db.select(db.outbox).get(), isEmpty);
  });

  test('pull brings cards from another device and keeps waiting local edits', () async {
    remote.flashcardRows['r1'] = RemoteFlashcard(
        id: 'r1', front: 'Remote front', back: 'Remote back',
        card: FsrsCard(state: 'review', due: DateTime.utc(2026, 12, 1), stability: 2, difficulty: 5, reps: 2, lapses: 0, lastReview: DateTime.utc(2026, 11, 28)));
    remote.flashcardRows['r2'] = RemoteFlashcard(
        id: 'r2', front: 'Other', back: 'Other back',
        card: FsrsCard(state: 'new', due: DateTime.utc(2026, 12, 1), stability: 0, difficulty: 0, reps: 0, lapses: 0, lastReview: null));
    await engine.sync();
    expect((await repo.flashcards()).length, 2);

    remote.offline = true;
    await repo.saveFlashcard(id: 'r1', front: 'My edit', back: 'Remote back');
    remote.offline = false;
    await engine.pullCards();
    final mine = (await repo.flashcards()).firstWhere((c) => c.id == 'r1');
    expect(mine.front, 'My edit');
    expect(mine.reps, 2);

    remote.flashcardRows.remove('r2');
    await repo.deleteFlashcard('r1');
    await engine.pullCards();
    expect((await repo.flashcards()).any((c) => c.id == 'r1'), isFalse, reason: 'a card waiting to be deleted is not brought back');
    expect((await repo.flashcards()).any((c) => c.id == 'r2'), isFalse, reason: 'deleted elsewhere');
  });

  test('glossary: unique name ignoring case, sync and delete', () async {
    final id = await repo.saveTerm(term: 'Aorta', definition: 'Main artery');
    await expectLater(repo.saveTerm(term: ' aorta ', definition: 'x'), throwsA(isA<FormatException>()));
    await repo.saveTerm(id: id, term: 'Aorta', definition: 'Main artery of the body');
    await engine.sync();
    expect(remote.termRows[id]!.definition, 'Main artery of the body');
    expect((await repo.terms(query: 'artery')).single.term, 'Aorta');
    await repo.deleteTerm(id);
    await engine.sync();
    expect(remote.termRows, isEmpty);
  });

  Future<Widget> app(Widget home) async => ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
          databaseProvider.overrideWithValue(db),
          questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
        ],
        child: MaterialApp(home: home),
      );

  testWidgets('add a flashcard and study it', (tester) async {
    await tester.pumpWidget(await app(const FlashcardsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('No flashcards yet'), findsOneWidget);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'New card'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(EditableText));
    await tester.enterText(fields.at(0), 'What is the aorta?');
    await tester.enterText(fields.at(1), 'The largest artery');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('What is the aorta?'), findsOneWidget);
    expect(find.text('1 card due'), findsOneWidget);

    await tester.tap(find.text('Study due cards'));
    await tester.pumpAndSettle();
    expect(find.text('What is the aorta?'), findsOneWidget);
    expect(find.text('The largest artery'), findsNothing);
    await tester.tap(find.text('Show answer'));
    await tester.pumpAndSettle();
    expect(find.text('The largest artery'), findsOneWidget);
    await tester.tap(find.text('Good'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You studied 1 card'), findsOneWidget);
  });

  testWidgets('add a term and a duplicate is refused', (tester) async {
    await tester.pumpWidget(await app(const GlossaryScreen()));
    await tester.pumpAndSettle();
    Future<void> add(String t, String d) async {
      await tester.tap(find.widgetWithText(FloatingActionButton, 'New term'));
      await tester.pumpAndSettle();
      final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(EditableText));
      await tester.enterText(fields.at(0), t);
      await tester.enterText(fields.at(1), d);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await add('ECG', 'Heart tracing');
    expect(find.text('ECG'), findsOneWidget);
    await add('ecg', 'again');
    expect(find.textContaining('already have a term'), findsOneWidget);
  });
}

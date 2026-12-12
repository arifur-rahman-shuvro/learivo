import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/backup_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/file_gateway.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/domain/backup.dart';
import 'package:learivo/domain/backup_seal.dart';
import 'package:learivo/domain/exam_rules.dart';
import 'package:learivo/domain/import_export.dart';
import 'package:learivo/domain/md5.dart';
import 'package:learivo/domain/scheduler.dart';
import 'package:learivo/features/account/backup_screen.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';
import 'transfer_screen_test.dart' show FakeFiles;

ImportedQuestion q(String stem, {List<String> path = const ['Anatomy']}) => ImportedQuestion(
      qtype: 'sba',
      stem: stem,
      explanation: 'Because.',
      answer: {
        'options': [
          {'text': 'Right', 'correct': true},
          {'text': 'Wrong', 'correct': false},
        ],
      },
      difficulty: 3,
      source: '',
      institution: '',
      examName: '',
      examYear: null,
      path: path,
      tags: const ['heart'],
    );

BackupRepository repoFor(AppDatabase db) {
  final c = ProviderContainer(overrides: [authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')), databaseProvider.overrideWithValue(db)]);
  addTearDown(c.dispose);
  return c.read(backupRepositoryProvider);
}

Map<String, dynamic> body(Backup b) {
  final m = Map<String, dynamic>.from(jsonDecode(jsonEncode(b.toBody())) as Map)..remove('createdAt');
  (m['questions'] as List).sort((x, y) => '${(x as Map)['stem']}'.compareTo('${(y as Map)['stem']}'));
  return m;
}

void main() {
  late AppDatabase from, to;
  setUp(() {
    from = AppDatabase(NativeDatabase.memory());
    to = AppDatabase(NativeDatabase.memory());
  });
  tearDown(() async {
    await from.close();
    await to.close();
  });

  Future<void> seed(BackupRepository r) async {
    await r.importExport.importQuestions([q('Which nerve supplies the diaphragm?'), q('Which artery feeds the gut?')]);
    final ids = {for (final x in await from.select(from.questions).get()) x.stem: x.id};
    await r.review.setBookmark(ids['Which nerve supplies the diaphragm?']!, true);
    await r.workspace.saveNote(questionId: ids['Which artery feeds the gut?'], title: 'Gut', body: 'Coeliac, SMA, IMA');
    await r.workspace.saveNote(title: 'General', body: 'Remember the ward round');
    await r.cards.saveFlashcard(front: 'ECG lead I', back: 'Left arm vs right arm');
    await r.cards.saveTerm(term: 'Ischaemia', definition: 'Low blood supply');
    await r.review.restoreCard(ids['Which nerve supplies the diaphragm?']!, FsrsCard(state: 'review', due: DateTime.utc(2026, 12, 20), stability: 4.5, difficulty: 6, reps: 3, lapses: 1, lastReview: DateTime.utc(2026, 12, 10)));
    await r.workspace.setExamTarget(title: 'Final', date: '2027-06-01', subjectIds: const []);
    await r.workspace.setDailyGoal(30);
    final coll = await r.structure.addCollection('Revise soon');
    await r.structure.setQuestionCollection(ids['Which artery feeds the gut?']!, coll, true);
    final anatomy = (await r.structure.nodes()).firstWhere((n) => n.name == 'Anatomy').id;
    await r.exams.save(title: 'Mock 1', timeLimitSec: 3600, marksWrong: 0.25, rules: [ExamRule(anatomy, 1)]);
    await r.attempts.restoreFinished(
      kind: 'practice',
      title: 'Quick practice',
      examId: null,
      instantFeedback: true,
      timeLimitSec: null,
      marksCorrect: 1,
      marksWrong: 0,
      startedAt: DateTime.utc(2026, 12, 2, 8),
      submittedAt: DateTime.utc(2026, 12, 2, 8, 5),
      secondsSpent: 300,
      items: [
        (
          questionId: ids['Which nerve supplies the diaphragm?'],
          snapshot: {
            'qtype': 'sba',
            'stem': 'Which nerve supplies the diaphragm?',
            'explanation': '',
            'answer': {
              'options': [
                {'text': 'Right', 'correct': true},
                {'text': 'Wrong', 'correct': false},
              ],
            },
            'difficulty': 3,
            'path': ['Anatomy'],
          },
          response: {'choices': [1]},
          flagged: true,
          seconds: 20,
          mistakeReason: 'careless',
          confidence: 'sure',
          verdict: 'wrong',
          credit: 0,
          marks: 0,
        ),
      ],
    );
  }

  test('everything saved on one phone comes back on an empty one, and the file then matches', () async {
    final a = repoFor(from);
    await seed(a);
    final built = await a.build();
    final text = built.toFileText();
    expect(checkIntegrity(text), isA<IntegrityOk>());

    final b = repoFor(to);
    final parsed = parseBackup(text, DateTime(2026, 12, 12)).backup!;
    final pv = await b.preview(parsed);
    expect([pv.newQuestions, pv.existing], [2, 0]);
    final r = await b.restore(parsed);
    expect(r.failure, isNull);
    expect([r.questions, r.notes, r.bookmarks, r.flashcards, r.glossary, r.cards, r.exams, r.attempts, r.collections], [2, 2, 1, 1, 1, 1, 1, 1, 1]);

    final again = await b.build();
    expect(jsonEncode(body(again)), jsonEncode(body(built)), reason: 'a restored phone writes the same backup');

    // Sessions and changes made here are queued for the account.
    final queued = await to.select(to.outbox).get();
    expect(queued.where((o) => o.entity == 'attempt' && o.op == 'submit'), hasLength(1));
    expect(queued.any((o) => o.entity == 'attempt_item'), isTrue);
    expect(queued.any((o) => o.entity == 'card'), isTrue);
  });

  test('restoring the same file again adds nothing', () async {
    final a = repoFor(from);
    await seed(a);
    final parsed = parseBackup((await a.build()).toFileText(), DateTime(2026, 12, 12)).backup!;
    final b = repoFor(to);
    await b.restore(parsed);
    final second = await b.restore(parsed);
    expect(second.failure, isNull);
    expect(second.total, 0);
    expect(second.questionsSkipped, 2);
  });

  test("a backup made by the website restores here", () async {
    final text = File('test/fixtures/backup_v3.json').readAsStringSync();
    final b = repoFor(to);
    final r = await b.restore(parseBackup(text, DateTime(2026, 12, 12)).backup!);
    expect(r.failure, isNull);
    expect(r.questions, 1);
    expect(r.flashcards, 1);
    expect(r.glossary, 1);
    expect(r.attempts, 1);
    expect(r.collections, 1);
    expect(await b.workspace.dailyGoal(), 25);
    expect((await b.workspace.examTarget()).date, '2027-06-01');
    expect(contentHash('x', 'sba'), isNotEmpty);
  });

  testWidgets('the screen saves a protected file and restores it again', (tester) async {
    final a = repoFor(from);
    await tester.runAsync(() => seed(a));
    final files = FakeFiles();
    Widget app(AppDatabase db) => ProviderScope(
          key: UniqueKey(),
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
            databaseProvider.overrideWithValue(db),
            questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
            fileGatewayProvider.overrideWithValue(files),
          ],
          child: const MaterialApp(home: BackupScreen()),
        );
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(from));
    await tester.enterText(find.byKey(const Key('backup-pass')), 'short');
    await tester.tap(find.byKey(const Key('backup-save')));
    await tester.pump();
    expect(find.byKey(const Key('backup-error')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('backup-pass')), 'a long enough phrase');
    await tester.tap(find.byKey(const Key('backup-save')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 20)));
    await tester.pump();
    expect(files.shared, hasLength(1));
    expect(files.shared.single.$1, endsWith('-protected.json'));
    expect(isSealed(files.shared.single.$3), isTrue);
    expect(find.byKey(const Key('backup-message')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    files.next = PickedText('b.json', files.shared.single.$3);
    await tester.pumpWidget(app(to));
    await tester.tap(find.byKey(const Key('backup-choose')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('restore-pass')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('restore-pass')), 'not the phrase');
    await tester.tap(find.byKey(const Key('backup-unlock')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 20)));
    await tester.pump();
    expect(find.textContaining('does not open'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('restore-pass')), 'a long enough phrase');
    await tester.tap(find.byKey(const Key('backup-unlock')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 20)));
    await tester.pump();
    expect(find.byKey(const Key('backup-preview')), findsOneWidget);
    expect(find.textContaining('File check passed'), findsOneWidget);
    await tester.tap(find.byKey(const Key('backup-restore')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await tester.pump();
    expect(find.byKey(const Key('backup-result')), findsOneWidget);
    expect(find.textContaining('Restored 2 questions'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

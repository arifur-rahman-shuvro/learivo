import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/domain/grading.dart';

QuestionDraft q(String stem, {int difficulty = 3, List<bool> correct = const [true, false, false]}) => QuestionDraft(
      qtype: 'single_choice',
      stem: stem,
      difficulty: difficulty,
      explanation: 'Because $stem',
      answerSpec: {
        'options': [
          for (var i = 0; i < correct.length; i++) {'text': 'Opt $i', 'correct': correct[i]},
        ],
      },
    );

void main() {
  late AppDatabase db;
  late QuestionsRepository questions;
  late AttemptsRepository attempts;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    n = 0;
    questions = QuestionsRepository(db, idFactory: () => 'q${++n}');
    attempts = AttemptsRepository(db);
  });
  tearDown(() => db.close());

  test('start returns null when the bank has no matching question', () async {
    expect(await attempts.start(const PracticeSetup()), isNull);
    await questions.create(q('Easy', difficulty: 1));
    expect(await attempts.start(const PracticeSetup(difficulty: 5)), isNull);
  });

  test('start draws the requested count and freezes a copy of each question', () async {
    for (var i = 1; i <= 6; i++) {
      await questions.create(q('Question $i'));
    }
    final id = await attempts.start(const PracticeSetup(count: 4), rng: Random(1));
    final view = (await attempts.get(id!))!;
    expect(view.items, hasLength(4));
    expect(view.attempt.status, 'in_progress');
    expect(view.items.map((i) => i.row.position), [0, 1, 2, 3]);
    expect(view.items.first.stem, startsWith('Question'));
    // Editing the bank later does not change the session.
    final firstId = view.items.first.row.questionId!;
    final before = view.items.first.stem;
    await questions.update(firstId, q('Changed text'));
    expect((await attempts.get(id))!.items.first.stem, before);
  });

  test('answers are saved at once and a session can be resumed', () async {
    await questions.create(q('Only one'));
    final id = (await attempts.start(const PracticeSetup(count: 1)))!;
    await attempts.patchItem(id, 0, response: const Response.choices([0]), flagged: true, seconds: 12);
    final resumed = await attempts.inProgress();
    expect(resumed!.id, id);
    final item = (await attempts.get(id))!.items.single;
    expect(item.response!.choices, [0]);
    expect(item.row.flagged, isTrue);
    expect(item.row.seconds, 12);
    await attempts.patchItem(id, 0, clearResponse: true);
    expect((await attempts.get(id))!.items.single.answered, isFalse);
  });

  test('submit grades like the web: right, wrong and skipped', () async {
    for (final s in ['A', 'B', 'C']) {
      await questions.create(q(s));
    }
    final id = (await attempts.start(const PracticeSetup(count: 3)))!;
    final items = (await attempts.get(id))!.items;
    await attempts.patchItem(id, 0, response: const Response.choices([0])); // correct (option 0)
    await attempts.patchItem(id, 1, response: const Response.choices([1])); // wrong
    // item 2 left unanswered
    await attempts.submit(id);
    final view = (await attempts.get(id))!;
    expect(view.attempt.status, 'submitted');
    expect(view.attempt.score, 1);
    expect(view.attempt.correctCount, 1);
    expect(view.attempt.wrongCount, 1);
    expect(view.attempt.unansweredCount, 1);
    expect(view.items.map((i) => i.verdict), [Verdict.correct, Verdict.wrong, Verdict.unanswered]);
    expect(items, hasLength(3));
    expect(await attempts.inProgress(), isNull);
    expect((await attempts.recent()).single.id, id);
  });

  test('discard removes the session and its items', () async {
    await questions.create(q('x'));
    final id = (await attempts.start(const PracticeSetup(count: 1)))!;
    await attempts.discard(id);
    expect(await attempts.get(id), isNull);
    expect(await db.select(db.attemptItems).get(), isEmpty);
  });

  test('upgrading a version 1 database adds the new attempt columns and keeps rows', () async {
    final upgraded = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('''
        CREATE TABLE attempts (
          id TEXT NOT NULL PRIMARY KEY, kind TEXT NOT NULL, status TEXT NOT NULL, exam_id TEXT NULL,
          instant_feedback INTEGER NOT NULL DEFAULT 0, question_count INTEGER NOT NULL,
          score REAL NULL, correct_count INTEGER NULL, seconds_spent INTEGER NOT NULL DEFAULT 0,
          started_at INTEGER NULL, submitted_at INTEGER NULL
        )''');
      raw.execute('''
        CREATE TABLE exams (
          id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, time_limit_sec INTEGER NULL,
          marks_correct REAL NOT NULL DEFAULT 1, marks_wrong REAL NOT NULL DEFAULT 0,
          randomize INTEGER NOT NULL DEFAULT 0, rules TEXT NOT NULL DEFAULT '[]'
        )''');
      raw.execute("INSERT INTO exams (id, title) VALUES ('e1', 'Old exam')");
      raw.execute("INSERT INTO attempts (id, kind, status, question_count) VALUES ('old1', 'practice', 'submitted', 5)");
      raw.execute('PRAGMA user_version = 1');
    }));
    addTearDown(upgraded.close);
    final row = await (upgraded.select(upgraded.attempts)..where((t) => t.id.equals('old1'))).getSingle();
    expect(row.questionCount, 5);
    expect(row.title, '');
    expect(row.marksCorrect, 1);
    expect(row.wrongCount, 0);
    final exam = await (upgraded.select(upgraded.exams)..where((t) => t.id.equals('e1'))).getSingle();
    expect(exam.title, 'Old exam');
    expect(exam.instructions, '');
    expect(exam.updatedAt, isNull);
  });
}

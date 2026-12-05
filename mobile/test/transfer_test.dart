import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/import_export_repository.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/structure_repository.dart';
import 'package:learivo/domain/import_export.dart';
import 'package:learivo/sync/sync_engine.dart';

import 'sync/fake_remote.dart';

void main() {
  late AppDatabase db;
  late QuestionsRepository questions;
  late StructureRepository structure;
  late ImportExportRepository io;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    n = 0;
    questions = QuestionsRepository(db, idFactory: () => 'q${++n}');
    structure = StructureRepository(db, idFactory: () => 's${++n}');
    io = ImportExportRepository(db, questions, structure);
  });
  tearDown(() => db.close());

  const file = '''[
  {"type":"single_choice","stem":"Which vessel leaves the heart?","options":["Aorta","Vena cava"],"correct":1,
   "subject":"Anatomy","chapter":"Thorax","tags":"high yield;cardio"},
  {"type":"true_false","stem":"The heart has four chambers","options":["Yes","No"],"correct":1,"subject":"anatomy","tags":"Cardio"}
]''';

  test('importing creates questions, subjects and tags once, and they sync', () async {
    final report = analyzeImport(file, 'json', await io.existingHashes());
    expect(report.rows, hasLength(2));
    expect(await io.importQuestions([for (final r in report.rows) r.input]), 2);

    expect(await questions.count(const QuestionFilter()), 2);
    // "anatomy" matches the existing "Anatomy" ignoring capitals; "Cardio" matches "cardio".
    expect((await structure.nodes()).map((x) => x.name), unorderedEquals(['Anatomy', 'Thorax']));
    expect((await structure.tags()).map((t) => t.tag.name), unorderedEquals(['high yield', 'cardio']));

    final remote = FakeRemote();
    final report2 = await SyncEngine(db, remote).flush();
    expect(report2.failed, 0);
    expect(remote.rows, hasLength(2));
    expect(remote.tagLinks, hasLength(3));
  });

  test('a second import of the same file is seen as copies', () async {
    final first = analyzeImport(file, 'json', await io.existingHashes());
    await io.importQuestions([for (final r in first.rows) r.input]);
    final again = analyzeImport(file, 'json', await io.existingHashes());
    expect(again.rows.every((r) => r.duplicate == 'bank'), isTrue);
  });

  test('export then import into an empty bank gives the same questions', () async {
    final first = analyzeImport(file, 'json', await io.existingHashes());
    await io.importQuestions([for (final r in first.rows) r.input]);
    final out = await io.exportable();
    expect(out, hasLength(2));
    expect(out.first.path, isNotEmpty);

    final db2 = AppDatabase(NativeDatabase.memory());
    addTearDown(db2.close);
    final q2 = QuestionsRepository(db2);
    final s2 = StructureRepository(db2);
    final io2 = ImportExportRepository(db2, q2, s2);
    for (final format in ['json', 'csv']) {
      final text = format == 'json' ? exportJson(out) : exportCsv(out);
      final back = analyzeImport(text, format, {});
      expect(back.errors, isEmpty);
      expect([for (final r in back.rows) r.input.stem], [for (final q in out) q.stem]);
      expect([for (final r in back.rows) r.input.tags], [for (final q in out) q.tags]);
    }
    expect(await io2.importQuestions([for (final r in analyzeImport(exportJson(out), 'json', {}).rows) r.input]), 2);
  });
}

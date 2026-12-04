import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';

AppDatabase memoryDb() => AppDatabase(NativeDatabase.memory());

void main() {
  test('stores and reads a question with defaults', () async {
    final db = memoryDb();
    addTearDown(db.close);
    await db.into(db.questions).insert(QuestionsCompanion.insert(
          id: 'q1',
          qtype: 'single_choice',
          stem: 'Capital of Bangladesh?',
          answerSpec: '{"correct":"b"}',
        ));
    final q = await (db.select(db.questions)..where((t) => t.id.equals('q1'))).getSingle();
    expect(q.stem, 'Capital of Bangladesh?');
    expect(q.version, 1);
    expect(q.status, 'active');
    expect(q.difficulty, 3);
  });

  test('stores Bangla text unchanged', () async {
    final db = memoryDb();
    addTearDown(db.close);
    const bangla = 'বাংলাদেশের রাজধানী কোনটি?';
    await db.into(db.notes).insert(NotesCompanion.insert(id: 'n1', body: bangla));
    final n = await db.select(db.notes).getSingle();
    expect(n.body, bangla);
  });

  test('outbox counts pending changes and keeps order', () async {
    final db = memoryDb();
    addTearDown(db.close);
    expect(await db.pendingChangeCount(), 0);
    for (final id in ['a', 'b', 'c']) {
      await db.into(db.outbox).insert(OutboxCompanion.insert(
            entity: 'note',
            entityId: id,
            op: 'upsert',
            payload: '{}',
            createdAt: DateTime.utc(2026, 12, 4),
          ));
    }
    expect(await db.pendingChangeCount(), 3);
    final rows = await (db.select(db.outbox)..orderBy([(t) => OrderingTerm.asc(t.seq)])).get();
    expect(rows.map((r) => r.entityId), ['a', 'b', 'c']);
  });

  test('two users have separate databases', () async {
    final a = memoryDb();
    final b = memoryDb();
    addTearDown(a.close);
    addTearDown(b.close);
    await a.into(a.glossaryTerms).insert(GlossaryTermsCompanion.insert(id: 'g1', term: 'ECG', definition: 'x'));
    expect(await a.select(a.glossaryTerms).get(), hasLength(1));
    expect(await b.select(b.glossaryTerms).get(), isEmpty);
  });
}

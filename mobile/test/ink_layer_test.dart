import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/ink_repository.dart';
import 'package:learivo/domain/pdf_ink.dart';
import 'package:learivo/features/books/ink_layer.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  var n = 0;
  InkController make({List<InkStroke> strokes = const [], void Function(List<InkStroke>)? onSave}) =>
      InkController(strokes: strokes, onSave: onSave, idFactory: () => 's${n++}', now: () => DateTime.utc(2026, 12, 10));

  Future<void> page(WidgetTester tester, InkController c, {Size size = const Size(300, 400)}) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: SizedBox.fromSize(size: size, child: InkLayer(controller: c, page: 1))))));
  }

  testWidgets('with no tool, touches pass through and nothing is drawn', (tester) async {
    final c = make();
    await page(tester, c);
    expect(find.byKey(const Key('ink-surface')), findsNothing);
    await tester.dragFrom(const Offset(400, 300), const Offset(50, 0));
    expect(c.strokes, isEmpty);
  });

  testWidgets('the pen turns a drag into one stroke in page fractions, with the chosen colour and thickness', (tester) async {
    final saves = <int>[];
    final c = make(onSave: (s) => saves.add(s.length))
      ..setTool(InkTool.pen)
      ..setColor('red')
      ..setWidth('thick');
    await page(tester, c);
    final box = tester.getRect(find.byKey(const Key('ink-surface')));
    final g = await tester.startGesture(box.topLeft + const Offset(30, 40));
    for (var i = 1; i <= 8; i++) {
      await g.moveBy(const Offset(30, 0));
    }
    await g.up();
    await tester.pump();
    expect(c.strokes.length, 1);
    final s = c.strokes.single;
    expect([s.page, s.color, s.width, s.id], [1, 'red', 'thick', 's0']);
    expect(s.points.first.x, closeTo(0.1, 1e-9));
    expect(s.points.first.y, closeTo(0.1, 1e-9));
    expect(s.points.last.x, closeTo(0.9, 1e-9));
    expect(s.points.length, 2); // a straight line is reduced to its ends
    expect(saves, [1]);
    expect(c.canUndo, isTrue);
  });

  testWidgets('the eraser removes the strokes it touches, and Undo brings them back', (tester) async {
    const near = InkStroke(id: 'near', page: 1, color: 'blue', width: 'thin', points: [Pt(0.1, 0.5), Pt(0.9, 0.5)], createdAt: '');
    const far = InkStroke(id: 'far', page: 1, color: 'blue', width: 'thin', points: [Pt(0.1, 0.9), Pt(0.9, 0.9)], createdAt: '');
    const other = InkStroke(id: 'other', page: 2, color: 'blue', width: 'thin', points: [Pt(0.1, 0.5), Pt(0.9, 0.5)], createdAt: '');
    final c = make(strokes: [near, far, other])..setTool(InkTool.eraser);
    await page(tester, c);
    final box = tester.getRect(find.byKey(const Key('ink-surface')));
    final g = await tester.startGesture(Offset(box.left + 150, box.top + 200));
    await g.moveBy(const Offset(20, 0));
    await g.up();
    await tester.pump();
    expect([for (final s in c.strokes) s.id], ['far', 'other']);
    expect(c.undo(), isTrue);
    expect([for (final s in c.strokes) s.id], containsAll(['near', 'far', 'other']));
    expect(c.undo(), isFalse);
  });

  testWidgets('with Finger writes off, a finger does not write but a stylus does', (tester) async {
    final c = make()
      ..setTool(InkTool.pen)
      ..setFingerDraws(false);
    await page(tester, c);
    final box = tester.getRect(find.byKey(const Key('ink-surface')));
    var g = await tester.startGesture(box.center);
    await g.moveBy(const Offset(40, 0));
    await g.up();
    expect(c.strokes, isEmpty);
    g = await tester.startGesture(box.center, kind: PointerDeviceKind.stylus);
    await g.moveBy(const Offset(40, 0));
    await g.up();
    expect(c.strokes.length, 1);
  });

  test('undo of a new stroke removes it; the stroke cap stops more writing with a message', () {
    final c = make();
    c.add(1, const [Pt(0.1, 0.1), Pt(0.2, 0.2)]);
    expect(c.strokes.length, 1);
    expect(c.undo(), isTrue);
    expect(c.strokes, isEmpty);
    final full = make(strokes: [for (var i = 0; i < maxStrokes; i++) InkStroke(id: 'x$i', page: 1, color: 'black', width: 'thin', points: const [Pt(0, 0)], createdAt: '')]);
    full.add(1, const [Pt(0.1, 0.1)]);
    expect(full.strokes.length, maxStrokes);
    expect(full.message, contains('a lot of writing'));
  });

  testWidgets('the toolbar switches tool, colour and thickness and reports an empty Undo', (tester) async {
    final c = make()..setTool(InkTool.pen);
    var empty = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: InkToolbar(controller: c, onUndoEmpty: () => empty++))));
    await tester.tap(find.byKey(const Key('ink-color-green')));
    await tester.tap(find.byKey(const Key('ink-width-thin')));
    await tester.pump();
    expect([c.color, c.width], ['green', 'thin']);
    await tester.tap(find.byKey(const Key('ink-undo')));
    expect(empty, 1);
    await tester.tap(find.byKey(const Key('ink-tool-eraser')));
    await tester.pump();
    expect(c.tool, InkTool.eraser);
    expect(find.byKey(const Key('ink-color-green')), findsNothing);
    await tester.tap(find.byKey(const Key('ink-finger')));
    await tester.pump();
    expect(c.fingerDraws, isFalse);
  });

  test('InkRepository keeps strokes per book and forgets a book on clear', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = InkRepository(db);
    const s = InkStroke(id: 'a', page: 3, color: 'green', width: 'medium', points: [Pt(0.1, 0.2), Pt(0.5, 0.6)], createdAt: 't');
    expect(await repo.load('b1'), isEmpty);
    await repo.save('b1', [s]);
    await repo.save('b2', [s, s]);
    expect((await repo.load('b1')).single.page, 3);
    expect((await repo.load('b2')).length, 2);
    await repo.save('b1', []);
    expect(await repo.load('b1'), isEmpty);
    expect((await repo.load('b2')).length, 2);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/features/practice/palette_cell.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('palette description says answered, flagged and current', () {
    expect(PaletteCell.describe(7, answered: false, flagged: false, current: false), 'Question 7, not answered');
    expect(PaletteCell.describe(3, answered: true, flagged: true, current: false), 'Question 3, answered, flagged');
    expect(PaletteCell.describe(1, answered: true, flagged: false, current: true), 'Question 1, answered, current question');
  });

  testWidgets('a palette cell is a labelled button, big enough to tap', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(child: PaletteCell(number: 5, answered: true, flagged: true, current: false, onTap: () => taps++)),
      ),
    ));
    expect(find.bySemanticsLabel('Question 5, answered, flagged'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tester.tap(find.byType(PaletteCell));
    expect(taps, 1);
    handle.dispose();
  });
}

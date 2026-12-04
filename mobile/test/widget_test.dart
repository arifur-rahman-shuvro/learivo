import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/app.dart';

void main() {
  testWidgets('shows the five sections and switches between them', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: LearivoApp()));
    await tester.pumpAndSettle();

    for (final label in ['Home', 'Study', 'Practice', 'Review', 'Progress']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Today, goal, streak and due cards.'), findsOneWidget);

    await tester.tap(find.text('Practice').last);
    await tester.pumpAndSettle();
    expect(find.text('Practice sets and timed exams.'), findsOneWidget);
  });
}

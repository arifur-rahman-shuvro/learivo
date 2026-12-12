import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learivo/app/routes.dart';
import 'package:learivo/features/games/game_settings_screen.dart';
import 'package:learivo/features/games/tictactoe_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('every named route can be built from its own location', () {
    for (final d in routeDefs) {
      final location = d.pattern.replaceAll(':id', 'abc');
      expect(screenForLocation(location), isNotNull, reason: location);
    }
    expect(screenForLocation('/nope'), isNull);
  });

  test('locations carry ids and optional values', () {
    expect(Routes.session('a1'), '/practice/session/a1');
    expect(Routes.results('a1'), '/practice/results/a1');
    expect(Routes.question(), '/study/question');
    expect(Routes.question('q 1'), '/study/question?id=q+1');
    expect(Routes.note(questionId: 'q1'), '/notes/edit?questionId=q1');
    expect(Routes.book('b1'), '/books/read/b1');
  });

  testWidgets('with the router: opens by name, comes back, and a link opens a screen directly', (tester) async {
    final router = GoRouter(initialLocation: '/start', routes: [
      GoRoute(
        path: '/start',
        builder: (context, _) => Scaffold(
          body: TextButton(key: const Key('go'), onPressed: () => openRoute<void>(context, Routes.gameSettings), child: const Text('go')),
        ),
      ),
      ...screenRoutes(),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.byKey(const Key('go')));
    await tester.pumpAndSettle();
    expect(find.byType(GameSettingsScreen), findsOneWidget);
    expect(router.state.uri.path, '/games/settings');
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('go')), findsOneWidget);

    router.go('/games/tictactoe');
    await tester.pumpAndSettle();
    expect(find.byType(TicTacToeScreen), findsOneWidget);
  });
}

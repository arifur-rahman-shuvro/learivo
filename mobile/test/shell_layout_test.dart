import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learivo/app/router.dart';
import 'package:learivo/app/theme.dart';
import 'package:learivo/features/shell/app_shell.dart';
import 'package:material_ui/material_ui.dart';

Widget _app() {
  final router = GoRouter(initialLocation: '/home', routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(navigationShell: shell),
      branches: [
        for (final s in sections)
          StatefulShellBranch(routes: [GoRoute(path: s.path, builder: (_, _) => Center(child: Text('page ${s.label}')))]),
      ],
    ),
  ]);
  return MaterialApp.router(routerConfig: router, theme: buildTheme(LearivoTheme.defaultTheme, Brightness.light));
}

void main() {
  testWidgets('phone: bottom bar', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const Key('nav-rail')), findsNothing);
  });

  testWidgets('tablet: side rail, switching tabs works, content stays 720 wide', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav-rail')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('page Home'), findsOneWidget);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('page Review'), findsOneWidget);
    expect(tester.getSize(find.text('page Review').first).width, lessThan(720));
  });
}

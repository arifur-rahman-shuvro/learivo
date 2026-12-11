import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/page_glow.dart';
import '../../app/router.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 720;
    void select(int i) => navigationShell.goBranch(i, initialLocation: i == navigationShell.currentIndex);
    final body = Stack(children: [
      const Positioned.fill(child: PageGlow()),
      // The tab screens draw on top of the glow, so their own backgrounds are see-through here only.
      Theme(
        data: theme.copyWith(scaffoldBackgroundColor: const Color(0x00000000)),
        child: SafeArea(
          // On a tablet the lists stay a comfortable reading width instead of stretching edge to edge.
          child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: navigationShell)),
        ),
      ),
    ]);
    if (wide) {
      return Scaffold(
        body: Row(children: [
          SafeArea(
            child: NavigationRail(
              key: const Key('nav-rail'),
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: select,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final s in sections)
                  NavigationRailDestination(icon: Icon(s.icon), selectedIcon: Icon(s.selectedIcon), label: Text(s.label)),
              ],
            ),
          ),
          Expanded(child: body),
        ]),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: select,
        destinations: [
          for (final s in sections)
            NavigationDestination(icon: Icon(s.icon), selectedIcon: Icon(s.selectedIcon), label: s.label),
        ],
      ),
    );
  }
}

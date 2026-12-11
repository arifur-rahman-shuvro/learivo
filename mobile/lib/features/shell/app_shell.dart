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
    return Scaffold(
      body: Stack(children: [
        const Positioned.fill(child: PageGlow()),
        // The tab screens draw on top of the glow, so their own backgrounds are see-through here only.
        Theme(data: theme.copyWith(scaffoldBackgroundColor: const Color(0x00000000)), child: SafeArea(child: navigationShell)),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (i) =>
            navigationShell.goBranch(i, initialLocation: i == navigationShell.currentIndex),
        destinations: [
          for (final s in sections)
            NavigationDestination(icon: Icon(s.icon), selectedIcon: Icon(s.selectedIcon), label: s.label),
        ],
      ),
    );
  }
}

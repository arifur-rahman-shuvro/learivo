import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/home/home_screen.dart';
import '../features/practice/practice_screen.dart';
import '../features/progress/progress_screen.dart';
import '../features/review/review_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/spike/pdf_spike_screen.dart';
import '../features/study/study_screen.dart';
import '../features/shell/section_screen.dart';

/// Bottom-navigation sections, same names as the web app.
class Section {
  const Section(this.path, this.label, this.icon, this.selectedIcon, this.blurb);
  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String blurb;
}

const sections = <Section>[
  Section('/home', 'Home', Icons.home_outlined, Icons.home, 'Today, goal, streak and due cards.'),
  Section('/study', 'Study', Icons.menu_book_outlined, Icons.menu_book, 'Your question bank and notes.'),
  Section('/practice', 'Practice', Icons.quiz_outlined, Icons.quiz, 'Practice sets and timed exams.'),
  Section('/review', 'Review', Icons.replay_outlined, Icons.replay, 'Due cards, mistakes and bookmarks.'),
  Section('/progress', 'Progress', Icons.insights_outlined, Icons.insights, 'Readiness, charts and achievements.'),
];

GoRouter buildRouter() => GoRouter(
  initialLocation: '/home',
  routes: [
    GoRoute(path: '/spike/pdf', builder: (context, state) => const PdfSpikeScreen()),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
      branches: [
        for (final s in sections)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: s.path,
                builder: (context, state) => switch (s.path) {
                  '/home' => const HomeScreen(),
                  '/progress' => const ProgressScreen(),
                  '/study' => const StudyScreen(),
                  '/practice' => const PracticeScreen(),
                  '/review' => const ReviewScreen(),
                  _ => SectionScreen(section: s),
                },
              ),
            ],
          ),
      ],
    ),
  ],
);

final routerProvider = Provider<GoRouter>((ref) {
  final router = buildRouter();
  ref.onDispose(router.dispose);
  return router;
});

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/exams_repository.dart';
import '../features/account/account_screen.dart';
import '../features/account/backup_screen.dart';
import '../features/account/coach_screen.dart';
import '../features/books/books_screen.dart';
import '../features/books/reader_screen.dart';
import '../features/cards/flashcards_screen.dart';
import '../features/cards/glossary_screen.dart';
import '../features/focus/focus_screen.dart';
import '../features/games/brain_games.dart';
import '../features/games/cricket_screen.dart';
import '../features/games/game_settings_screen.dart';
import '../features/games/games_screen.dart';
import '../features/games/penalty_screen.dart';
import '../features/games/pingpong_screen.dart';
import '../features/games/racing_screen.dart';
import '../features/games/tictactoe_screen.dart';
import '../features/library/library_screen.dart';
import '../features/notes/notes_screen.dart';
import '../features/practice/exam_editor_screen.dart';
import '../features/practice/player_screen.dart';
import '../features/practice/results_screen.dart';
import '../features/progress/achievements_screen.dart';
import '../features/review/review_session_screen.dart';
import '../features/study/conflicts_screen.dart';
import '../features/study/duplicates_screen.dart';
import '../features/study/question_editor_screen.dart';
import '../features/transfer/ai_connection_screen.dart';
import '../features/transfer/prompt_maker_screen.dart';
import '../features/transfer/transfer_screen.dart';

/// Every screen that is opened on top of the tabs, with a name (a path) so that notifications, the
/// home-screen widget and links can open it, and so the system can bring it back after it closes the app.
/// Examples: `/games/cricket`, `/practice/session/abc`, `/study/question?id=abc`.
typedef _Build = Widget Function(Map<String, String> path, Map<String, String> query, Object? extra);

class RouteDef {
  const RouteDef(this.pattern, this.build);
  final String pattern;
  final _Build build;
}

String? _q(Map<String, String> q, String k) => (q[k] == null || q[k]!.isEmpty) ? null : q[k];

/// Builders for building a location string, so no screen has to spell a path by hand.
abstract final class Routes {
  static const account = '/account';
  static const coach = '/account/coach';
  static const backup = '/account/backup';
  static const focus = '/focus';
  static const achievements = '/achievements';
  static const notes = '/notes';
  static const games = '/games';
  static const gameSettings = '/games/settings';
  static const reviewSession = '/review/session';
  static const flashcards = '/review/flashcards';
  static const flashcardStudy = '/review/flashcards/study';
  static const glossary = '/review/glossary';
  static const examEditor = '/practice/exam';
  static const library = '/study/library';
  static const transfer = '/study/transfer';
  static const duplicates = '/study/duplicates';
  static const conflicts = '/study/conflicts';
  static const promptMaker = '/study/prompt';
  static const aiConnection = '/study/ai';
  static const books = '/books';

  static String _with(String path, Map<String, String> query) => Uri(path: path, queryParameters: query.isEmpty ? null : query).toString();
  static String note({String? noteId, String? questionId}) =>
      _with('/notes/edit', {if (noteId != null) 'noteId': noteId, if (questionId != null) 'questionId': questionId});
  static String question([String? id]) => _with('/study/question', {if (id != null) 'id': id});
  static String session(String attemptId) => '/practice/session/$attemptId';
  static String results(String attemptId) => '/practice/results/$attemptId';
  static String book(String bookId) => '/books/read/$bookId';
}

final routeDefs = <RouteDef>[
  RouteDef(Routes.account, (p, q, e) => const AccountScreen()),
  RouteDef(Routes.coach, (p, q, e) => const CoachScreen()),
  RouteDef(Routes.backup, (p, q, e) => const BackupScreen()),
  RouteDef(Routes.focus, (p, q, e) => const FocusScreen()),
  RouteDef(Routes.achievements, (p, q, e) => const AchievementsScreen()),
  RouteDef(Routes.notes, (p, q, e) => const NotesScreen()),
  RouteDef('/notes/edit', (p, q, e) => NoteEditorScreen(noteId: _q(q, 'noteId'), questionId: _q(q, 'questionId'))),
  RouteDef(Routes.games, (p, q, e) => const GamesScreen()),
  RouteDef(Routes.gameSettings, (p, q, e) => const GameSettingsScreen()),
  RouteDef('/games/streak', (p, q, e) => const StreakRunScreen()),
  RouteDef('/games/blitz', (p, q, e) => const BlitzScreen()),
  RouteDef('/games/gap', (p, q, e) => const GapScreen()),
  RouteDef('/games/boss', (p, q, e) => const BossScreen()),
  RouteDef('/games/tictactoe', (p, q, e) => const TicTacToeScreen()),
  RouteDef('/games/penalty', (p, q, e) => const PenaltyScreen()),
  RouteDef('/games/pingpong', (p, q, e) => const PingPongScreen()),
  RouteDef('/games/cricket', (p, q, e) => const CricketScreen()),
  RouteDef('/games/racing', (p, q, e) => const RacingScreen()),
  RouteDef(Routes.reviewSession, (p, q, e) => const ReviewSessionScreen()),
  RouteDef(Routes.flashcards, (p, q, e) => const FlashcardsScreen()),
  RouteDef(Routes.flashcardStudy, (p, q, e) => const FlashcardStudyScreen()),
  RouteDef(Routes.glossary, (p, q, e) => const GlossaryScreen()),
  RouteDef(Routes.examEditor, (p, q, e) => ExamEditorScreen(exam: e is SavedExam ? e : null)),
  RouteDef('/practice/session/:id', (p, q, e) => PlayerScreen(attemptId: p['id']!)),
  RouteDef('/practice/results/:id', (p, q, e) => ResultsScreen(attemptId: p['id']!)),
  RouteDef('/study/question', (p, q, e) => QuestionEditorScreen(questionId: _q(q, 'id'))),
  RouteDef(Routes.library, (p, q, e) => const LibraryScreen()),
  RouteDef(Routes.transfer, (p, q, e) => TransferScreen(
        initialText: e is Map ? e['text'] as String? : _q(q, 'text'),
        initialNote: e is Map ? e['note'] as String? : _q(q, 'note'),
      )),
  RouteDef(Routes.duplicates, (p, q, e) => const DuplicatesScreen()),
  RouteDef(Routes.conflicts, (p, q, e) => const ConflictsScreen()),
  RouteDef(Routes.promptMaker, (p, q, e) => const PromptMakerScreen()),
  RouteDef(Routes.aiConnection, (p, q, e) => const AiConnectionScreen()),
  RouteDef(Routes.books, (p, q, e) => const BooksScreen()),
  RouteDef('/books/read/:id', (p, q, e) => ReaderScreen(bookId: p['id']!)),
];

/// The routes go_router knows about (all open full screen, above the tab bar).
List<GoRoute> screenRoutes() => [
      for (final d in routeDefs)
        GoRoute(path: d.pattern, builder: (context, state) => d.build(state.pathParameters, state.uri.queryParameters, state.extra)),
    ];

/// Builds the screen for a location by hand. Used only when there is no router (plain widget tests).
Widget? screenForLocation(String location, {Object? extra}) {
  final uri = Uri.parse(location);
  final segs = uri.pathSegments;
  for (final d in routeDefs) {
    final want = Uri.parse(d.pattern).pathSegments;
    if (want.length != segs.length) continue;
    final params = <String, String>{};
    var ok = true;
    for (var i = 0; i < want.length; i++) {
      if (want[i].startsWith(':')) {
        params[want[i].substring(1)] = segs[i];
      } else if (want[i] != segs[i]) {
        ok = false;
        break;
      }
    }
    if (ok) return d.build(params, uri.queryParameters, extra);
  }
  return null;
}

/// Opens a screen by its location. With the app's router this is a real named route; without one
/// (plain widget tests) it falls back to pushing the same screen directly.
Future<T?> openRoute<T>(BuildContext context, String location, {Object? extra, bool replace = false}) {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    return replace ? router.pushReplacement<T>(location, extra: extra) : router.push<T>(location, extra: extra);
  }
  final screen = screenForLocation(location, extra: extra);
  assert(screen != null, 'No screen for $location');
  final route = MaterialPageRoute<T>(builder: (_) => screen ?? const SizedBox.shrink());
  final nav = Navigator.of(context);
  return replace ? nav.pushReplacement<T, Object?>(route) : nav.push<T>(route);
}

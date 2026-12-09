import 'package:material_ui/material_ui.dart';

import '../../domain/games/brain.dart';
import 'brain_round.dart';

double _zero() => 0.5;

/// Streak run: keep answering until the first wrong answer.
class StreakRunScreen extends StatelessWidget {
  const StreakRunScreen({super.key});
  static const min = 3;

  @override
  Widget build(BuildContext context) => BrainGate(
        game: 'streak',
        title: 'Streak run',
        how: 'Answer questions from your own bank one after another. Every right answer adds to your streak. The first wrong answer ends the run, so read carefully.',
        needs: 'Streak run needs at least $min single-answer questions in your bank. Add some in Study, then come back.',
        enough: (qs) => choiceItems(qs, _zero).length >= min,
        builder: (qs) => BrainRound(
          game: 'streak',
          title: 'Streak run',
          rules: const Rules.streak(),
          unit: 'in a row',
          build: (rnd) => shuffle(choiceItems(qs, rnd), rnd),
          verdict: (s) => s.won ? 'You answered all ${s.right} questions in a row!' : 'Your streak: ${s.best} in a row',
        ),
      );
}

/// True or false blitz: quick statements built from the student's questions.
class BlitzScreen extends StatelessWidget {
  const BlitzScreen({super.key});
  static const min = 6, limit = 15;

  @override
  Widget build(BuildContext context) => BrainGate(
        game: 'blitz',
        title: 'True or false blitz',
        how: 'Up to $limit statements from your own questions. Tap True or False. Each one shows why straight away, and there is no timer.',
        needs: 'This needs at least $min statements: true or false questions, or single-answer questions, in your bank. Add some in Study, then come back.',
        enough: (qs) => statementItems(qs, _zero).length >= min,
        builder: (qs) => BrainRound(
          game: 'blitz',
          title: 'True or false blitz',
          rules: const Rules.count(limit),
          unit: 'right',
          build: (rnd) => shuffle(statementItems(qs, rnd), rnd),
          verdict: (s) => '${s.right} of ${s.right + s.wrong} right',
        ),
      );
}

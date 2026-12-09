import 'package:material_ui/material_ui.dart';

import '../../data/brain_repository.dart';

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
        enough: (d) => choiceItems(d.questions, _zero).length >= min,
        builder: (d) => BrainRound(
          game: 'streak',
          title: 'Streak run',
          rules: const Rules.streak(),
          unit: 'in a row',
          build: (rnd) => shuffle(choiceItems(d.questions, rnd), rnd),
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
        enough: (d) => statementItems(d.questions, _zero).length >= min,
        builder: (d) => BrainRound(
          game: 'blitz',
          title: 'True or false blitz',
          rules: const Rules.count(limit),
          unit: 'right',
          build: (rnd) => shuffle(statementItems(d.questions, rnd), rnd),
          verdict: (s) => '${s.right} of ${s.right + s.wrong} right',
        ),
      );
}

/// Fill the gap: finish a sentence with the missing word.
class GapScreen extends StatelessWidget {
  const GapScreen({super.key});
  static const min = 4, limit = 10;

  @override
  Widget build(BuildContext context) => BrainGate(
        game: 'gap',
        title: 'Fill the gap',
        how: 'Up to $limit sentences from your own questions and explanations, each with one key word hidden. Pick the word that fits.',
        needs: 'This needs at least $min gaps: fill in the blank questions, or explanations that use words from your Glossary (at least 3 terms). Add some, then come back.',
        enough: (d) => gapItems(d.questions, d.glossary, _zero).length >= min,
        builder: (d) => BrainRound(
          game: 'gap',
          title: 'Fill the gap',
          rules: const Rules.count(limit),
          unit: 'right',
          build: (rnd) => shuffle(gapItems(d.questions, d.glossary, rnd), rnd),
          verdict: (s) => '${s.right} of ${s.right + s.wrong} right',
        ),
      );
}

String _pct(double a) => '${(a * 100).round()}%';

/// Weak spot boss: pick a topic as the boss and defeat it with right answers before the hearts run out.
class BossScreen extends StatefulWidget {
  const BossScreen({super.key});

  @override
  State<BossScreen> createState() => _BossScreenState();
}

class _BossScreenState extends State<BossScreen> {
  String? _area;

  @override
  Widget build(BuildContext context) => BrainGate(
        game: 'boss',
        title: 'Weak spot boss',
        how: 'Your weakest topic is the boss, with ${Rules.boss().hp} health. Each right answer hurts it, and three right in a row make every hit after that count double. Each wrong answer costs you a heart; you have ${Rules.boss().hearts}.',
        needs: 'A boss needs at least 4 single-answer questions. Add more in Study, then come back.',
        enough: (d) => bossChoices(d.questions, d.stats).isNotEmpty,
        builder: (d) {
          final options = bossChoices(d.questions, d.stats);
          final area = _area;
          if (area == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Weak spot boss')),
              body: ListView(padding: const EdgeInsets.all(16), children: [
                const Text('Pick the boss to fight.'),
                const SizedBox(height: 8),
                for (final o in options)
                  Card(
                    child: ListTile(
                      key: ValueKey('boss-${o.area}'),
                      title: Text(o.area),
                      subtitle: Text(o.accuracy == null ? 'No results yet, ${o.questions} questions' : 'You get ${_pct(o.accuracy!)} right'),
                      onTap: () => setState(() => _area = o.area),
                    ),
                  ),
              ]),
            );
          }
          bool inArea(Item i) => area == allTopics || i.area == area;
          final pool = [for (final i in choiceItems(d.questions, () => 0.5)) if (inArea(i)) i];
          if (pool.isEmpty) {
            return Scaffold(
              appBar: AppBar(title: const Text('Weak spot boss')),
              body: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('That topic has no questions now.'),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: () => setState(() => _area = null), child: const Text('Choose again')),
                ]),
              ),
            );
          }
          const boss = Rules.boss();
          return BrainRound(
            key: ValueKey('boss-round-$area'),
            game: 'boss',
            title: 'Weak spot boss',
            rules: boss,
            boss: 'Boss: $area',
            unit: 'right',
            build: (rnd) => bossItems(shuffle([for (final i in choiceItems(d.questions, rnd)) if (inArea(i)) i], rnd)),
            verdict: (s) => s.won ? 'You beat $area with ${s.hearts} hearts left' : '$area survived. Try again.',
          );
        },
      );
}

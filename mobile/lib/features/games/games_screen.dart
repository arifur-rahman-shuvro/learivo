import 'package:material_ui/material_ui.dart';

import 'game_settings_screen.dart';
import '../../app/widgets/icon_badge.dart';
import 'brain_games.dart';
import 'cricket_screen.dart';
import 'penalty_screen.dart';
import 'pingpong_screen.dart';
import 'racing_screen.dart';
import 'tictactoe_screen.dart';

/// Games: Brain Gym (built from your own questions) and the Break Room (pure fun). Only games that
/// really play are listed.
class GamesScreen extends StatelessWidget {
  const GamesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Games'), actions: [
        IconButton(
          key: const Key('games-settings'),
          tooltip: 'Game settings',
          icon: const Icon(Icons.tune),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GameSettingsScreen())),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Brain Gym', style: Theme.of(context).textTheme.titleMedium),
        const Text('Quick games built from your own questions. Nothing here changes your practice results or streak.'),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            key: const Key('game-streak'),
            leading: IconBadge(icon: Icons.bolt_outlined),
            title: const Text('Streak run'),
            subtitle: const Text('Keep going until your first wrong answer. Beat your best.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const StreakRunScreen())),
          ),
        ),
        Card(
          child: ListTile(
            key: const Key('game-blitz'),
            leading: IconBadge(icon: Icons.fact_check_outlined),
            title: const Text('True or false blitz'),
            subtitle: const Text('Tap true or false on quick statements.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const BlitzScreen())),
          ),
        ),
        Card(
          child: ListTile(
            key: const Key('game-gap'),
            leading: IconBadge(icon: Icons.edit_note_outlined),
            title: const Text('Fill the gap'),
            subtitle: const Text('Finish the sentence with the missing word.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const GapScreen())),
          ),
        ),
        Card(
          child: ListTile(
            key: const Key('game-boss'),
            leading: IconBadge(icon: Icons.shield_outlined),
            title: const Text('Weak spot boss'),
            subtitle: const Text('Defeat your weakest topic in a short fight.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const BossScreen())),
          ),
        ),
        const SizedBox(height: 16),
        Text('Break Room', style: Theme.of(context).textTheme.titleMedium),
        const Text('Pure fun to rest your head. Nothing here counts as study or touches your streak.'),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            key: const Key('game-tictactoe'),
            leading: IconBadge(icon: Icons.grid_3x3),
            title: const Text('Tic-tac-toe'),
            subtitle: const Text('Three in a row against a bot, or pass the phone to a friend.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const TicTacToeScreen())),
          ),
        ),
        Card(
          child: ListTile(
            key: const Key('game-penalty'),
            leading: IconBadge(icon: Icons.sports_soccer),
            title: const Text('Penalty shootout'),
            subtitle: const Text('Aim, shoot and beat the keeper in five kicks.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const PenaltyScreen())),
          ),
        ),
        Card(
          child: ListTile(
            key: const Key('game-pingpong'),
            leading: IconBadge(icon: Icons.sports_tennis),
            title: const Text('Table tennis'),
            subtitle: const Text('Rally against the computer, a friend, or a ball machine.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const PingPongScreen())),
          ),
        ),
        Card(
          child: ListTile(
            key: const Key('game-cricket'),
            leading: IconBadge(icon: Icons.sports_cricket),
            title: const Text('Mini cricket'),
            subtitle: const Text('One tap. Time it right and hit it big.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const CricketScreen())),
          ),
        ),
        Card(
          child: ListTile(
            key: const Key('game-racing'),
            leading: IconBadge(icon: Icons.directions_car_outlined),
            title: const Text('Mini racing'),
            subtitle: const Text('Drag to steer, dodge the traffic and use nitro. Beat your best.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const RacingScreen())),
          ),
        ),
      ]),
    );
  }
}

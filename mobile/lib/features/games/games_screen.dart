import 'package:material_ui/material_ui.dart';

import 'tictactoe_screen.dart';

/// Break Room: pure fun that never touches the question bank or the study streak.
/// Only games that really play are listed.
class GamesScreen extends StatelessWidget {
  const GamesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Break Room')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Pure fun to rest your head. Nothing here counts as study or touches your streak.'),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            key: const Key('game-tictactoe'),
            leading: const Icon(Icons.grid_3x3),
            title: const Text('Tic-tac-toe'),
            subtitle: const Text('Three in a row against a bot, or pass the phone to a friend.'),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const TicTacToeScreen())),
          ),
        ),
      ]),
    );
  }
}

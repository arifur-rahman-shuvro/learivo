import 'dart:async';
import 'game_settings.dart';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../domain/games/tictactoe.dart';

/// Tic-tac-toe against a bot (easy, medium, hard) or two players on one phone. Nothing is saved.
class TicTacToeScreen extends StatefulWidget {
  const TicTacToeScreen({super.key, this.botDelay = const Duration(milliseconds: 450), this.random});
  final Duration botDelay;
  final Random? random;
  @override
  State<TicTacToeScreen> createState() => _TicTacToeScreenState();
}

class _TicTacToeScreenState extends State<TicTacToeScreen> {
  // Either a bot level name ('easy', 'medium', 'hard') or 'two'.
  String? _mode;
  Board _board = emptyBoard();
  int _round = 0;
  int _you = 0, _other = 0, _draws = 0;
  Timer? _timer;
  late final Random _rnd = widget.random ?? Random();

  // Against a bot the person is X on even rounds and O on odd rounds, so the first move alternates.
  String get _human => _round.isEven ? 'X' : 'O';
  String get _bot => other(_human);
  bool get _botsTurn => _mode != null && _mode != 'two' && !isOver(_board) && turnOf(_board) == _bot;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _afterMove() {
    final w = winnerOf(_board);
    if (isOver(_board)) {
      if (w == null) {
        _draws++;
      } else if (_mode == 'two' ? w.mark == 'X' : w.mark == _human) {
        _you++;
      } else {
        _other++;
      }
      return;
    }
    if (_botsTurn) {
      _timer?.cancel();
      _timer = Timer(widget.botDelay, () {
        if (!mounted || !_botsTurn) return;
        final level = Level.values.byName(_mode!);
        setState(() {
          _board = place(_board, botMove(_board, _bot, level, _rnd.nextDouble), _bot);
          _afterMove();
        });
      });
    }
  }

  void _tap(int i) {
    if (isOver(_board) || _botsTurn || _board[i] != null) return;
    GameFeedback.instance.tap();
    setState(() {
      _board = place(_board, i, turnOf(_board));
      _afterMove();
    });
  }

  void _choose(String m) {
    _timer?.cancel();
    setState(() {
      _mode = m;
      _board = emptyBoard();
      _round = 0;
      _you = _other = _draws = 0;
    });
    _afterMove();
  }

  void _again() {
    setState(() {
      _board = emptyBoard();
      _round++;
    });
    _afterMove();
  }

  String _status() {
    final w = winnerOf(_board);
    if (w != null) return _mode == 'two' ? '${w.mark} wins' : (w.mark == _human ? 'You win' : 'The bot wins');
    if (isOver(_board)) return 'A draw';
    if (_mode == 'two') return "${turnOf(_board)}'s turn";
    return turnOf(_board) == _human ? 'Your turn ($_human)' : 'The bot is thinking';
  }

  static const _modes = [
    ('easy', 'Easy bot', 'Plays anywhere. A good warm-up.'),
    ('medium', 'Medium bot', 'Wins and blocks when it can, otherwise random.'),
    ('hard', 'Hard bot', 'Never loses. Can you make a draw?'),
    ('two', 'Two players', 'Pass the phone and take turns.'),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_mode == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tic-tac-toe')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Three in a row wins. Pick who you play against.'),
          const SizedBox(height: 8),
          for (final m in _modes)
            Card(
              child: ListTile(
                key: Key('ttt-${m.$1}'),
                leading: Text(m.$1 == 'two' ? 'O' : 'X', style: text.headlineSmall),
                title: Text(m.$2),
                subtitle: Text(m.$3),
                onTap: () => _choose(m.$1),
              ),
            ),
        ]),
      );
    }
    final w = winnerOf(_board);
    final over = isOver(_board);
    final scheme = Theme.of(context).colorScheme;
    final names = _mode == 'two'
        ? ('X', 'O')
        : ('You', '${_mode![0].toUpperCase()}${_mode!.substring(1)} bot');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tic-tac-toe'),
        leading: BackButton(onPressed: () {
          _timer?.cancel();
          setState(() => _mode = null);
        }),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Semantics(
          liveRegion: true,
          child: Text(_status(), key: const Key('ttt-status'), textAlign: TextAlign.center, style: text.titleLarge),
        ),
        const SizedBox(height: 16),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: [
                for (var i = 0; i < 9; i++)
                  Semantics(
                    button: true,
                    label: 'Row ${i ~/ 3 + 1}, column ${i % 3 + 1}, ${_board[i] ?? 'empty'}',
                    excludeSemantics: true,
                    child: InkWell(
                      key: Key('ttt-cell-$i'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _tap(i),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            width: 2,
                            color: (w?.line.contains(i) ?? false) ? scheme.primary : scheme.outlineVariant,
                          ),
                          color: (w?.line.contains(i) ?? false) ? scheme.primaryContainer : scheme.surfaceContainerLow,
                        ),
                        child: Center(
                          child: FittedBox(
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                _board[i] ?? '',
                                style: text.displayMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: _board[i] == 'X' ? scheme.primary : scheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          for (final s in [(names.$1, _you), ('Draws', _draws), (names.$2, _other)])
            Expanded(
              child: Column(children: [
                Text('${s.$2}', style: text.headlineSmall),
                Text(s.$1, style: text.bodySmall, textAlign: TextAlign.center),
              ]),
            ),
        ]),
        if (over) ...[
          const SizedBox(height: 16),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            FilledButton(key: const Key('ttt-again'), onPressed: _again, child: const Text('Play again')),
            OutlinedButton(
              onPressed: () => setState(() => _mode = null),
              child: const Text('Change opponent'),
            ),
          ]),
        ],
      ]),
    );
  }
}

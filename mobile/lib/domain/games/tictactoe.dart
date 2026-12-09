/// Tic-tac-toe rules and the bot. A port of the web app's `tictactoe/rules.ts`, checked against it
/// with a fixture of every fifth reachable position.
enum Level { easy, medium, hard }

/// Nine cells, row by row: 0 1 2 / 3 4 5 / 6 7 8. 'X', 'O' or null for empty.
typedef Board = List<String?>;

const lines = [
  [0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6], //
];

Board emptyBoard() => List<String?>.filled(9, null);

String other(String m) => m == 'X' ? 'O' : 'X';

({String mark, List<int> line})? winnerOf(Board b) {
  for (final l in lines) {
    final m = b[l[0]];
    if (m != null && m == b[l[1]] && m == b[l[2]]) return (mark: m, line: l);
  }
  return null;
}

bool isFull(Board b) => b.every((c) => c != null);
bool isOver(Board b) => winnerOf(b) != null || isFull(b);
List<int> freeCells(Board b) => [for (var i = 0; i < 9; i++) if (b[i] == null) i];

/// A new board with the mark placed. A taken cell or a finished game changes nothing.
Board place(Board b, int i, String m) {
  if (i < 0 || i > 8 || b[i] != null || isOver(b)) return b;
  return [...b]..[i] = m;
}

/// X always starts, so with equal marks it is X's move.
String turnOf(Board b) {
  final x = b.where((c) => c == 'X').length;
  final o = b.where((c) => c == 'O').length;
  return x <= o ? 'X' : 'O';
}

int _minimax(Board b, String turn, String bot, int depth) {
  final w = winnerOf(b);
  if (w != null) return w.mark == bot ? 10 - depth : depth - 10;
  if (isFull(b)) return 0;
  int? best;
  for (final i in freeCells(b)) {
    final s = _minimax(place(b, i, turn), other(turn), bot, depth + 1);
    if (best == null || (turn == bot ? s > best : s < best)) best = s;
  }
  return best!;
}

/// Every cell that is as good as any other for [bot] (they all tie when the game is already decided).
List<int> bestMoves(Board b, String bot) {
  int? best;
  var moves = <int>[];
  for (final i in freeCells(b)) {
    final s = _minimax(place(b, i, bot), other(bot), bot, 1);
    if (best == null || s > best) {
      best = s;
      moves = [i];
    } else if (s == best) {
      moves.add(i);
    }
  }
  return moves;
}

int _pick(List<int> cells, double Function() rnd) {
  final i = (rnd() * cells.length).floor();
  return cells[i < cells.length ? i : cells.length - 1];
}

int? _finishing(Board b, String m) {
  for (final i in freeCells(b)) {
    if (winnerOf(place(b, i, m))?.mark == m) return i;
  }
  return null;
}

/// Easy plays anywhere. Medium wins when it can, blocks when it must, otherwise anywhere. Hard
/// never loses. [rnd] (0 up to, not including, 1) is passed in so tests are repeatable.
int botMove(Board b, String bot, Level level, double Function() rnd) {
  final free = freeCells(b);
  if (free.isEmpty) throw StateError('No free cell');
  if (level == Level.easy) return _pick(free, rnd);
  if (level == Level.medium) {
    return _finishing(b, bot) ?? _finishing(b, other(bot)) ?? _pick(free, rnd);
  }
  return _pick(bestMoves(b, bot), rnd);
}

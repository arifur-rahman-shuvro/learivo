/// Penalty shootout rules. A port of the web app's `penalty/rules.ts`, compared with it through a
/// fixture. Every roll of the dice comes from an injected function, so tests can force any outcome.
///
/// The goal is six zones: three columns (left, middle, right) and two rows (top, low).
class Zone {
  const Zone(this.col, this.row);

  /// 0 left, 1 middle, 2 right.
  final int col;

  /// 0 top, 1 low.
  final int row;

  @override
  bool operator ==(Object other) => other is Zone && other.col == col && other.row == row;
  @override
  int get hashCode => col * 2 + row;
}

const zones = [Zone(0, 0), Zone(1, 0), Zone(2, 0), Zone(0, 1), Zone(1, 1), Zone(2, 1)];
const _cols = ['left', 'middle', 'right'];
const _rows = ['Top', 'Low'];

String zoneName(Zone z) => '${_rows[z.row]} ${_cols[z.col]}';

enum Outcome { goal, saved, miss }

enum Side { you, bot }

/// Chance a hard shot goes wide or over (power 1 soft, 2 medium, 3 hard). Soft shots never miss.
const missChance = {1: 0.0, 2: 0.04, 3: 0.15};

/// Chance the keeper saves when he dives to the very zone.
const saveSameZone = {1: 0.95, 2: 0.8, 3: 0.6};

/// Chance of a fingertip save when he dives one zone away.
const saveNextZone = {1: 0.35, 2: 0.2, 3: 0.1};

int distance(Zone a, Zone b) => (a.col - b.col).abs() + (a.row - b.row).abs();

Outcome resolveKick(Zone aim, int power, Zone dive, double Function() rnd) {
  if (rnd() < missChance[power]!) return Outcome.miss;
  final d = distance(aim, dive);
  final save = d == 0 ? saveSameZone[power]! : (d == 1 ? saveNextZone[power]! : 0.0);
  return save > 0 && rnd() < save ? Outcome.saved : Outcome.goal;
}

T _pickFrom<T>(List<T> list, double Function() rnd) {
  final i = (rnd() * list.length).floor();
  return list[i < list.length ? i : list.length - 1];
}

/// The computer keeper dives anywhere, all six zones equally likely.
Zone botDive(double Function() rnd) => _pickFrom(zones, rnd);

/// The computer shooter likes the corners and mixes its power.
({Zone aim, int power}) botShot(double Function() rnd) {
  final corners = [for (final z in zones) if (z.col != 1) z];
  final aim = rnd() < 0.7 ? _pickFrom(corners, rnd) : _pickFrom(zones, rnd);
  final power = _pickFrom([1, 2, 2, 3], rnd);
  return (aim: aim, power: power);
}

class Kick {
  const Kick({required this.shooter, required this.aim, required this.power, required this.dive, required this.outcome});
  final Side shooter;
  final Zone aim, dive;
  final int power;
  final Outcome outcome;
}

const regulation = 5;

/// After this many kicks each, a tie is called a draw so a match always ends.
const maxKicks = 10;

class MatchState {
  const MatchState({
    required this.you,
    required this.bot,
    required this.youTaken,
    required this.botTaken,
    required this.next,
    required this.over,
    required this.winner,
    required this.suddenDeath,
  });
  final int you, bot, youTaken, botTaken;

  /// Who shoots next, or null when the match is over.
  final Side? next;
  final bool over, suddenDeath;

  /// 'you', 'bot', 'draw' or null while the match goes on.
  final String? winner;
}

/// Where the match stands after the kicks so far. You shoot first, then the bot, five each. The match
/// stops early when the one behind can no longer catch up. A tie after five each goes to sudden death,
/// one kick each, until one side is ahead after a full pair (or [maxKicks] each ends it in a draw).
MatchState matchState(List<Kick> kicks) {
  final mine = kicks.where((k) => k.shooter == Side.you).toList();
  final theirs = kicks.where((k) => k.shooter == Side.bot).toList();
  final you = mine.where((k) => k.outcome == Outcome.goal).length;
  final bot = theirs.where((k) => k.outcome == Outcome.goal).length;
  final youTaken = mine.length, botTaken = theirs.length;
  final sudden = youTaken >= regulation && botTaken >= regulation;

  String? winner;
  if (youTaken < regulation || botTaken < regulation) {
    // Regulation: over once one side is out of reach of the other's remaining kicks.
    if (you > bot + (regulation - botTaken)) {
      winner = 'you';
    } else if (bot > you + (regulation - youTaken)) {
      winner = 'bot';
    }
  } else if (youTaken == botTaken && you != bot) {
    winner = you > bot ? 'you' : 'bot';
  } else if (youTaken == botTaken && youTaken >= maxKicks) {
    winner = 'draw';
  }

  return MatchState(
    you: you,
    bot: bot,
    youTaken: youTaken,
    botTaken: botTaken,
    next: winner != null ? null : (youTaken == botTaken ? Side.you : Side.bot),
    over: winner != null,
    winner: winner,
    suddenDeath: sudden,
  );
}

import 'dart:math' as m;

/// Mini cricket rules, timing, shots, fielding and the match state machine: a port of the web
/// `cricket` folder (config, timing, shot, fielding, match, engine). Time goes in through the
/// injected clock (milliseconds) and the dice through [CricketEngine.rnd], so a match can be replayed
/// exactly and compared with the web code.
typedef Rnd = double Function();

class Vec {
  const Vec(this.x, this.y);
  final double x, y;
}

enum Difficulty { easy, medium, hard }

enum DeliveryType { normal, fast, slow, swing }

enum ModeId { quick, six, wickets, chase }

const batsman = Vec(0, 0.26);
const bowler = Vec(0, -0.42);
const keeper = Vec(0, 0.42);
const fieldSpots = [
  Vec(0.42, -0.32),
  Vec(-0.42, -0.32),
  Vec(0.7, 0.05),
  Vec(-0.7, 0.12),
  Vec(0.55, -0.72),
  Vec(-0.55, -0.72),
  Vec(0.5, 0.7),
];

const double timingPerfect = 80, timingGood = 160, timingAverage = 250, timingMiss = 380;
const double sweetMs = 30;

class DifficultyCfg {
  const DifficultyCfg(this.label, this.blurb, this.speedMs, this.windowScale, this.fielders, this.fielderSpeed, this.reaction, this.catching, this.weights);
  final String label, blurb;
  final double speedMs, windowScale, fielderSpeed, reaction, catching;
  final int fielders;
  final Map<DeliveryType, double> weights;
}

const difficulties = {
  Difficulty.easy: DifficultyCfg('Easy', 'Slow balls, wide timing, 5 fielders', 1550, 1.3, 5, 0.4, 0.35, 0.5,
      {DeliveryType.normal: 0.7, DeliveryType.slow: 0.2, DeliveryType.fast: 0.1, DeliveryType.swing: 0}),
  Difficulty.medium: DifficultyCfg('Medium', 'Mixed speeds, normal timing, 6 fielders', 1300, 1, 6, 0.5, 0.25, 0.62,
      {DeliveryType.normal: 0.45, DeliveryType.slow: 0.2, DeliveryType.fast: 0.2, DeliveryType.swing: 0.15}),
  Difficulty.hard: DifficultyCfg('Hard', 'Fast balls and swing, tight timing, 7 fielders', 1050, 0.8, 7, 0.62, 0.15, 0.78,
      {DeliveryType.normal: 0.3, DeliveryType.slow: 0.1, DeliveryType.fast: 0.3, DeliveryType.swing: 0.3}),
};

const speedFactor = {DeliveryType.normal: 1.0, DeliveryType.fast: 0.78, DeliveryType.slow: 1.3, DeliveryType.swing: 1.0};
const double rampMsPerBall = 15, rampFloor = 0.72, minSpeedMs = 560;
const List<double> runUpMs = [700, 600];

class ModeCfg {
  const ModeCfg(this.label, this.blurb, this.wickets, this.balls);
  final String label, blurb;
  final int wickets;
  final double balls; // infinity means until out
}

const modes = {
  ModeId.quick: ModeCfg('Quick Play', 'One wicket. Last as long as you can.', 1, double.infinity),
  ModeId.six: ModeCfg('6-Ball Challenge', 'Six balls, two wickets. Score big.', 2, 6),
  ModeId.wickets: ModeCfg('10-Wicket Challenge', 'Ten wickets, up to 10 overs.', 10, 60),
  ModeId.chase: ModeCfg('Target Chase', 'Reach the target in two overs. Three wickets.', 3, 12),
};
const chaseTarget = {Difficulty.easy: 40, Difficulty.medium: 36, Difficulty.hard: 32};

const double degPerMs = 0.22, maxAngle = 65, aimDeg = 12, swingBiasDeg = 5;
const powerCurve = [
  [0.0, 1.0],
  [30.0, 1.0],
  [80.0, 0.86],
  [160.0, 0.7],
  [250.0, 0.45],
  [380.0, 0.2],
];

const airCarry = [0.2, 1.15], airTime = [0.45, 0.45], groundDist = [0.15, 1.45], rollTimeK = [0.35, 0.5], looseRoll = [0.12, 0.45];
const double fielderRadius = 0.07, airJudge = 0.25, catchPenalty = 0.35, throwSpeed = 2.2, throwBase = 0.3, runBase = 0.3, runTime = 0.8, missBowled = 0.55;
const int maxRuns = 3;
const double holdNormal = 1100, holdBoundary = 1300, holdWicket = 1700;

double _clamp(double v, double lo, double hi) => m.min(hi, m.max(lo, v));
double _dist(Vec a, Vec b) => m.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
Vec _along(Vec o, Vec d, double s) => Vec(o.x + d.x * s, o.y + d.y * s);

// ---------------------------------------------------------------- timing

enum Timing { perfect, good, average, poor, miss }

const timingWord = {Timing.perfect: 'PERFECT', Timing.good: 'GOOD', Timing.average: 'AVERAGE', Timing.poor: 'POOR', Timing.miss: 'MISSED'};

Timing classify(double offsetMs, Difficulty d) {
  final off = offsetMs.abs();
  final s = difficulties[d]!.windowScale;
  if (off <= timingPerfect * s) return Timing.perfect;
  if (off <= timingGood * s) return Timing.good;
  if (off <= timingAverage * s) return Timing.average;
  if (off <= timingMiss * s) return Timing.poor;
  return Timing.miss;
}

double missWindowMs(Difficulty d) => timingMiss * difficulties[d]!.windowScale;

class Delivery {
  const Delivery(this.type, this.delayMs, this.speedMs, this.swing);
  final DeliveryType type;
  final double delayMs, speedMs;
  final int swing;
}

const _order = [DeliveryType.normal, DeliveryType.slow, DeliveryType.fast, DeliveryType.swing];

Delivery newDelivery(int ballIndex, Difficulty d, Rnd rnd) {
  final cfg = difficulties[d]!;
  final roll = rnd();
  var acc = 0.0;
  var type = DeliveryType.normal;
  for (final t in _order) {
    acc += cfg.weights[t]!;
    if (roll < acc) {
      type = t;
      break;
    }
  }
  final delayMs = (runUpMs[0] + rnd() * runUpMs[1]).round().toDouble();
  final dir = rnd() < 0.5 ? -1 : 1;
  final ramped = m.max(cfg.speedMs * rampFloor, cfg.speedMs - ballIndex * rampMsPerBall);
  final speedMs = m.max(minSpeedMs, (ramped * speedFactor[type]!).round().toDouble());
  return Delivery(type, delayMs, speedMs, type == DeliveryType.swing ? dir : 0);
}

// ---------------------------------------------------------------- shot

class Shot {
  const Shot(this.timing, this.offsetMs, this.angle, this.power, this.air);
  final Timing timing;
  final double offsetMs, angle, power;
  final bool air;
}

double powerAt(double ms) {
  final x = ms.abs();
  for (var i = 1; i < powerCurve.length; i++) {
    final x1 = powerCurve[i][0], y1 = powerCurve[i][1];
    if (x <= x1) {
      final x0 = powerCurve[i - 1][0], y0 = powerCurve[i - 1][1];
      return y0 + ((y1 - y0) * (x - x0)) / (x1 - x0);
    }
  }
  return powerCurve.last[1];
}

Shot? makeShot(double offsetMs, double aim, Delivery delivery, Difficulty d, Rnd rnd) {
  final timing = classify(offsetMs, d);
  if (timing == Timing.miss) return null;
  final jitterSize = timing == Timing.poor ? 10 : (timing == Timing.average ? 6 : 3);
  final jitter = (rnd() * 2 - 1) * jitterSize;
  final powerJitter = (rnd() * 2 - 1) * 0.04;
  final scale = difficulties[d]!.windowScale;
  final sweet = offsetMs.abs() <= sweetMs * scale;
  final angle = _clamp(offsetMs * degPerMs + _clamp(aim, -1, 1) * aimDeg + delivery.swing * swingBiasDeg + jitter, -maxAngle, maxAngle);
  return Shot(timing, offsetMs, angle, _clamp(powerAt(offsetMs / scale) + powerJitter, 0.1, 1), sweet || offsetMs > 0 || timing == Timing.poor);
}

// ---------------------------------------------------------------- fielding

class Fielder {
  Fielder(this.id, this.pos, this.speed, this.reaction, this.catching, this.radius);
  final int id;
  final Vec pos;
  final double speed, reaction, catching, radius;
}

List<Fielder> fieldersFor(Difficulty d) {
  final c = difficulties[d]!;
  return [for (var i = 0; i < c.fielders; i++) Fielder(i, fieldSpots[i], c.fielderSpeed, c.reaction, c.catching, fielderRadius)];
}

enum OutcomeKind { dot, runs, four, six, caught, bowled }

class Flight {
  Flight({required this.start, required this.dir, required this.carry, required this.airTime, required this.rollFrom, required this.rollDist, required this.rollT, required this.rollTime, required this.stop, required this.fielder, required this.fielderTime, required this.caught, required this.dropped, required this.duration});
  final Vec start, dir, rollFrom, stop;
  final double carry, airTime, rollDist, rollT, rollTime, fielderTime, duration;
  final int? fielder;
  final bool caught;
  bool dropped;
}

class Outcome {
  Outcome({this.kind = OutcomeKind.dot, this.runs = 0, this.out = false, this.dismissal, required this.timing, this.label = 'Dot ball', this.flight});
  final OutcomeKind kind;
  final int runs;
  final bool out;
  final String? dismissal;
  final Timing timing;
  final String label;
  final Flight? flight;
}

double ropeDist(Vec o, Vec d) {
  final b = o.x * d.x + o.y * d.y;
  return -b + m.sqrt(b * b - (o.x * o.x + o.y * o.y - 1));
}

double rollDistAt(double dist, double t, double at) {
  final u = m.min(1.0, m.max(0.0, at / t));
  return dist * (1 - (1 - u) * (1 - u));
}

double _rollTimeFor(double dist, double t, double s) => t * (1 - m.sqrt(m.max(0.0, 1 - s / dist)));

String runsLabel(int runs) => runs == 0 ? 'Dot ball' : (runs == 1 ? '1 run' : '$runs runs');

Outcome missOutcome(bool swung, Rnd rnd) {
  if (!swung || rnd() < missBowled) {
    return Outcome(kind: OutcomeKind.bowled, out: true, dismissal: 'bowled', timing: Timing.miss, label: 'Bowled!');
  }
  return Outcome(timing: Timing.miss, label: 'Missed. Dot ball');
}

class _Roll {
  _Roll(this.kind, this.runs, this.flight);
  final OutcomeKind kind;
  final int runs;
  final Flight flight;
}

_Roll _rollBall(Vec from, Vec dir, double dist0, double t0, List<Fielder> field, double carry, double airT, Vec start) {
  final T = rollTimeK[0] + rollTimeK[1] * dist0;
  final sRope = ropeDist(from, dir);
  final sMax = m.min(dist0, sRope);
  double? hitS;
  Fielder? hitF;
  double hitTf = 0;
  for (var s = 0.05; s <= sMax && hitF == null; s += 0.01) {
    final p = _along(from, dir, s);
    final tBall = _rollTimeFor(dist0, T, s);
    for (final f in field) {
      final tf = f.reaction + m.max(0.0, _dist(f.pos, p) - f.radius) / f.speed;
      if (tf <= tBall && (hitF == null || s < hitS!)) {
        hitS = s;
        hitF = f;
        hitTf = tf;
      }
    }
  }
  Flight flight({required double rollTime, required Vec stop, required int? fielder, required double fielderTime, required double duration}) => Flight(
      start: start, dir: dir, carry: carry, airTime: airT, rollFrom: from, rollDist: dist0, rollT: T, rollTime: rollTime, stop: stop, fielder: fielder, fielderTime: fielderTime, caught: false, dropped: false, duration: duration);
  if (hitF == null && dist0 >= sRope) {
    final tR = _rollTimeFor(dist0, T, sRope);
    final stop = _along(from, dir, sRope);
    return _Roll(OutcomeKind.four, 4, flight(rollTime: tR, stop: stop, fielder: null, fielderTime: 0, duration: t0 + tR + 0.3));
  }
  Vec stop;
  double tBall, tColl, tf, rollTime;
  int fielder;
  if (hitF != null) {
    stop = _along(from, dir, hitS!);
    tBall = _rollTimeFor(dist0, T, hitS);
    rollTime = tBall;
    tColl = m.max(tBall, hitTf);
    fielder = hitF.id;
    tf = hitTf;
  } else {
    stop = _along(from, dir, dist0);
    rollTime = T;
    var best = field[0];
    var bt = double.infinity;
    for (final f in field) {
      final t = f.reaction + m.max(0.0, _dist(f.pos, stop) - f.radius) / f.speed;
      if (t < bt) {
        bt = t;
        best = f;
      }
    }
    tColl = m.max(T, bt);
    fielder = best.id;
    tf = bt;
  }
  final tThrow = throwBase + _dist(stop, keeper) / throwSpeed;
  final raw = ((t0 + tColl + tThrow - runBase) / runTime).floor();
  final runs = m.min(maxRuns, m.max(0, raw));
  return _Roll(runs == 0 ? OutcomeKind.dot : OutcomeKind.runs, runs, flight(rollTime: rollTime, stop: stop, fielder: fielder, fielderTime: tf, duration: t0 + tColl + 0.3));
}

Outcome _fromRoll(Timing timing, _Roll r) => Outcome(kind: r.kind, runs: r.runs, timing: timing, label: r.kind == OutcomeKind.four ? 'FOUR!' : runsLabel(r.runs), flight: r.flight);

Outcome resolveShot(Shot shot, Difficulty d, Rnd rnd) {
  final field = fieldersFor(d);
  final a = (shot.angle * m.pi) / 180;
  final dir = Vec(m.sin(a), -m.cos(a));
  const o = batsman;
  final sRope = ropeDist(o, dir);

  if (!shot.air) {
    return _fromRoll(shot.timing, _rollBall(o, dir, groundDist[0] + groundDist[1] * shot.power, 0, field, 0, 0, o));
  }
  final carry = airCarry[0] + airCarry[1] * shot.power;
  final airT = airTime[0] + airTime[1] * carry;
  if (carry >= sRope) {
    final stop = _along(o, dir, sRope + 0.25);
    return Outcome(
      kind: OutcomeKind.six,
      runs: 6,
      timing: shot.timing,
      label: 'SIX!',
      flight: Flight(start: o, dir: dir, carry: carry, airTime: airT, rollFrom: stop, rollDist: 0, rollT: 1, rollTime: 0, stop: stop, fielder: null, fielderTime: 0, caught: false, dropped: false, duration: airT + 0.25),
    );
  }
  final l = _along(o, dir, carry);
  Fielder? best;
  var bestT = double.infinity;
  for (final f in field) {
    final tf = f.reaction + airJudge + m.max(0.0, _dist(f.pos, l) - f.radius) / f.speed;
    if (tf <= airT && tf < bestT) {
      best = f;
      bestT = tf;
    }
  }
  if (best != null) {
    final p = best.catching * (1 - catchPenalty * (bestT / airT));
    if (rnd() < p) {
      return Outcome(
        kind: OutcomeKind.caught,
        out: true,
        dismissal: 'caught',
        timing: shot.timing,
        label: 'Caught!',
        flight: Flight(start: o, dir: dir, carry: carry, airTime: airT, rollFrom: l, rollDist: 0, rollT: 1, rollTime: 0, stop: l, fielder: best.id, fielderTime: bestT, caught: true, dropped: false, duration: airT + 0.4),
      );
    }
  }
  final loose = best != null ? 0.12 : looseRoll[0] + looseRoll[1] * shot.power;
  final r = _rollBall(l, dir, loose, airT, field, carry, airT, o);
  r.flight.dropped = best != null;
  final fixed = best != null
      ? Flight(start: r.flight.start, dir: r.flight.dir, carry: r.flight.carry, airTime: r.flight.airTime, rollFrom: r.flight.rollFrom, rollDist: r.flight.rollDist, rollT: r.flight.rollT, rollTime: r.flight.rollTime, stop: r.flight.stop, fielder: best.id, fielderTime: r.flight.fielderTime, caught: false, dropped: true, duration: r.flight.duration)
      : r.flight;
  return _fromRoll(shot.timing, _Roll(r.kind, r.runs, fixed));
}

String describe(Outcome o) {
  if (o.kind == OutcomeKind.bowled) return o.label;
  if (o.timing == Timing.miss) return o.label;
  return '${timingWord[o.timing]}. ${o.out ? 'OUT! ${o.label}' : o.label}';
}

// ---------------------------------------------------------------- match

class Tally {
  const Tally(this.runs, this.balls, this.wickets, this.results);
  const Tally.empty() : this(0, 0, 0, const []);
  final int runs, balls, wickets;
  final List<Outcome> results;
}

Tally applyOutcome(Tally t, Outcome o) => Tally(t.runs + o.runs, t.balls + 1, t.wickets + (o.out ? 1 : 0), [...t.results, o]);

int? targetFor(ModeId mode, Difficulty d) => mode == ModeId.chase ? chaseTarget[d] : null;

bool isOver(Tally t, ModeId mode, [int? target]) {
  final c = modes[mode]!;
  return t.wickets >= c.wickets || t.balls >= c.balls || (target != null && t.runs >= target);
}

bool chaseWon(Tally t, int target) => t.runs >= target;

String chaseVerdict(Tally t, int target) {
  if (chaseWon(t, target)) return 'You won! Target $target reached';
  final short = target - t.runs;
  return 'Lost. $short ${short == 1 ? 'run' : 'runs'} short of $target';
}

String overs(int balls) => '${balls ~/ 6}.${balls % 6}';

const _steps = {
  ModeId.chase: [40, 30, 15],
  ModeId.six: [30, 20, 10],
  ModeId.quick: [25, 15, 6],
  ModeId.wickets: [80, 50, 25],
};

String verdict(int runs, ModeId mode) {
  final s = _steps[mode]!;
  if (runs >= s[0]) return 'Superstar innings';
  if (runs >= s[1]) return 'Match winner';
  if (runs >= s[2]) return 'Solid knock';
  return 'Keep practising your timing';
}

// ---------------------------------------------------------------- engine

enum Phase { ready, bowling, swung, play, result, paused, over }

enum CricketEvent { deliver, swing, hit, four, six, wicket, runs, over }

const double swingMs = 220, missMs = 900;
const double _runUpLen = 0.22, _stumpsY = 0.4;

class BallView {
  double x = 0, y = 0, h = 0;
  bool visible = false;
}

class CricketView {
  CricketView({required this.phase, required this.ball, required this.bowler, required this.released, required this.swing, required this.fielders, required this.stumpsDown, required this.outcome, required this.sincePlay, required this.sinceResult, required this.sinceReady});
  final Phase phase;
  final BallView ball;
  final Vec bowler;
  final bool released;
  final double swing, stumpsDown, sincePlay, sinceResult, sinceReady;
  final List<Vec> fielders;
  final Outcome? outcome;
}

double _lerp(double a, double b, double t) => a + (b - a) * t;
double _clamp01(double v) => m.min(1.0, m.max(0.0, v));

class CricketEngine {
  CricketEngine({required this.mode, required this.difficulty, required this.now, required this.rnd, this.onEvent})
      : target = targetFor(mode, difficulty),
        _field = fieldersFor(difficulty) {
    delivery = newDelivery(0, difficulty, rnd);
  }

  final ModeId mode;
  final Difficulty difficulty;
  final int? target;
  final double Function() now;
  final Rnd rnd;
  final void Function(CricketEvent, Outcome?)? onEvent;
  final List<Fielder> _field;

  Phase phase = Phase.ready;
  Tally tally = const Tally.empty();
  late Delivery delivery;
  Outcome? outcome;
  double? offsetMs;
  int version = 0;

  double _phaseStart = 0, _releaseAt = 0, _arriveAt = 0, _launchAt = 0, _playStart = 0, _playMs = 0, _resultAt = 0, _holdMs = 0, _pauseStart = 0;
  double? _swingAt;
  Phase _pausedFrom = Phase.ready;

  void _event(CricketEvent e) => onEvent?.call(e, outcome);

  void start() {
    tally = const Tally.empty();
    _beginReady(now());
  }

  void _beginReady(double at) {
    delivery = newDelivery(tally.balls, difficulty, rnd);
    phase = Phase.ready;
    _phaseStart = at;
    _swingAt = null;
    outcome = null;
    offsetMs = null;
    version++;
  }

  void update() {
    for (var guard = 0; guard < 8 && _step(); guard++) {}
  }

  bool _step() {
    final t = now();
    switch (phase) {
      case Phase.ready:
        final at = _phaseStart + delivery.delayMs;
        if (t < at) return false;
        _releaseAt = at;
        _arriveAt = at + delivery.speedMs;
        phase = Phase.bowling;
        _event(CricketEvent.deliver);
        version++;
        return true;
      case Phase.bowling:
        if (t < _arriveAt + missWindowMs(difficulty) + 25) return false;
        outcome = missOutcome(false, rnd);
        _launch(_arriveAt + missWindowMs(difficulty) + 25);
        return true;
      case Phase.swung:
        if (t < _launchAt) return false;
        _launch(_launchAt);
        return true;
      case Phase.play:
        if (t < _playStart + _playMs) return false;
        _finishBall(_playStart + _playMs);
        return true;
      case Phase.result:
        if (t < _resultAt + _holdMs) return false;
        _afterResult(_resultAt + _holdMs);
        return true;
      default:
        return false;
    }
  }

  bool swing([double aim = 0]) {
    if (phase != Phase.bowling) return false;
    final t = now();
    final offset = t - _arriveAt;
    final shot = makeShot(offset, aim, delivery, difficulty, rnd);
    offsetMs = offset;
    _swingAt = t;
    outcome = shot != null ? resolveShot(shot, difficulty, rnd) : missOutcome(true, rnd);
    _launchAt = m.max(t, _arriveAt);
    phase = Phase.swung;
    _event(CricketEvent.swing);
    version++;
    update();
    return true;
  }

  void _launch(double at) {
    phase = Phase.play;
    _playStart = at;
    final f = outcome?.flight;
    _playMs = f != null ? f.duration * 1000 : missMs;
    _event(CricketEvent.hit);
    version++;
  }

  void _finishBall(double at) {
    final o = outcome!;
    tally = applyOutcome(tally, o);
    phase = Phase.result;
    _resultAt = at;
    _holdMs = o.out ? holdWicket : (o.runs >= 4 ? holdBoundary : holdNormal);
    _event(o.out ? CricketEvent.wicket : (o.kind == OutcomeKind.six ? CricketEvent.six : (o.kind == OutcomeKind.four ? CricketEvent.four : CricketEvent.runs)));
    version++;
  }

  void _afterResult(double at) {
    if (isOver(tally, mode, target)) {
      phase = Phase.over;
      _event(CricketEvent.over);
      version++;
    } else {
      _beginReady(at);
    }
  }

  void pause() {
    if (phase == Phase.paused || phase == Phase.over) return;
    _pausedFrom = phase;
    _pauseStart = now();
    phase = Phase.paused;
    version++;
  }

  void resume() {
    if (phase != Phase.paused) return;
    final t = now();
    final gap = t - _pauseStart;
    if (_pausedFrom == Phase.bowling || _pausedFrom == Phase.swung) {
      _beginReady(t);
      return;
    }
    _phaseStart += gap;
    _playStart += gap;
    _resultAt += gap;
    _launchAt += gap;
    if (_swingAt != null) _swingAt = _swingAt! + gap;
    phase = _pausedFrom;
    version++;
  }

  CricketView view() {
    final t = phase == Phase.paused ? _pauseStart : now();
    final ph = phase == Phase.paused ? _pausedFrom : phase;
    final d = delivery;
    final o = outcome;
    final ball = BallView();
    var bowlerY = bowler.y;
    var released = false;
    var sincePlay = 0.0;
    if (ph == Phase.ready) {
      final r = _clamp01((t - _phaseStart) / d.delayMs);
      bowlerY = _lerp(bowler.y - _runUpLen, bowler.y, r);
    } else {
      released = true;
    }
    if (ph == Phase.bowling || ph == Phase.swung) {
      final p = _clamp01((t - _releaseAt) / d.speedMs);
      ball.visible = true;
      ball.y = _lerp(bowler.y, batsman.y, p);
      ball.x = d.swing * 0.07 * m.sin(m.pi * p);
      const bounce = 0.65;
      ball.h = p < bounce ? 0.35 * m.sin((m.pi * p) / bounce) : 0.2 * m.sin((m.pi * (p - bounce)) / (1 - bounce));
      final passing = ph == Phase.bowling || (ph == Phase.swung && o?.timing == Timing.miss);
      if (p >= 1 && passing) {
        ball.x = 0;
        ball.h = 0;
        ball.y = _lerp(batsman.y, _stumpsY, _clamp01((t - _arriveAt) / 300));
      }
    }
    final fielders = [for (final f in _field) Vec(f.pos.x, f.pos.y)];
    var stumpsDown = 0.0;
    if (ph == Phase.play || ph == Phase.result || ph == Phase.over) {
      sincePlay = m.max(0.0, t - _playStart);
      final tt = sincePlay / 1000;
      final fl = o?.flight;
      ball.visible = true;
      if (fl != null) {
        if (fl.carry > 0 && tt < fl.airTime) {
          final u = tt / fl.airTime;
          ball.x = fl.start.x + fl.dir.x * fl.carry * u;
          ball.y = fl.start.y + fl.dir.y * fl.carry * u;
          ball.h = 4 * u * (1 - u) * (0.3 + 0.35 * fl.carry);
        } else {
          final s = rollDistAt(fl.rollDist, fl.rollT, m.min(tt - fl.airTime, fl.rollTime));
          ball.x = fl.rollFrom.x + fl.dir.x * s;
          ball.y = fl.rollFrom.y + fl.dir.y * s;
          if (fl.rollDist == 0) {
            ball.x = fl.stop.x;
            ball.y = fl.stop.y;
          }
        }
        if (fl.fielder != null) {
          final base = _field[fl.fielder!].pos;
          final startT = fl.carry > 0 && !fl.caught && !fl.dropped ? fl.airTime : 0.0;
          final tg = fl.caught || fl.dropped ? fl.rollFrom : fl.stop;
          final u = _clamp01((tt - startT) / m.max(0.01, fl.fielderTime));
          final e = 1 - (1 - u) * (1 - u);
          fielders[fl.fielder!] = Vec(_lerp(base.x, tg.x, e), _lerp(base.y, tg.y, e));
        }
      } else {
        final u = _clamp01(tt / 0.3);
        final end = o?.kind == OutcomeKind.bowled ? _stumpsY : keeper.y;
        ball.x = 0;
        ball.y = offsetMs == null ? end : _lerp(batsman.y, end, u);
        if (o?.kind == OutcomeKind.bowled) stumpsDown = _clamp01((sincePlay - 120) / 300);
      }
    }
    final sinceResult = ph == Phase.result || ph == Phase.over ? m.max(0.0, t - _resultAt) : 0.0;
    final sinceReady = ph == Phase.ready ? m.max(0.0, t - _phaseStart) : 0.0;
    final sw = _swingAt == null ? 0.0 : _clamp01((t - _swingAt!) / swingMs);
    return CricketView(phase: phase, ball: ball, bowler: Vec(bowler.x, bowlerY), released: released, swing: sw, fielders: fielders, stumpsDown: stumpsDown, outcome: o, sincePlay: sincePlay, sinceResult: sinceResult, sinceReady: sinceReady);
  }
}

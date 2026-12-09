import 'dart:math' as m;

/// Table tennis rules, physics and computer player: a port of the web `pingpong` folder
/// (config, physics, rules, scoring, ai). The ball is simulated in 3D: x across the table, y along
/// it, z up. Everything is a pure function of its inputs so it can be compared with the web code.
typedef Player = int; // 0 stands at the bottom (large y), 1 at the top
typedef Rnd = double Function();

enum PingMode { ai, local, practice }

enum Level { easy, normal, hard, expert }

enum PracticeSpeed { slow, normal, fast }

const double tableW = 1.525, tableL = 2.74, tableMidY = 1.37;
const double ballR = 0.02;

const double padHalfW = 0.14, padInset = 0.14, padReachUp = 0.55, padReachDown = -0.1;
const double padMaxSpeed = 4.5, padFollow = 22, padBackReach = 0.18, padForwardReach = 1.33;
const double padMaxSpeedD = 6.5, padFollowD = 22;
double paddleY(Player p) => p == 0 ? tableL + padInset : -padInset;

const double physStep = 1 / 120;
const int physMaxSteps = 12;
const double gravity = 2.45, drag = 0.05, restitution = 0.88, bounceFriction = 0.07;
const double sideCurve = 0.55, topDip = 0.4, maxSideAccel = 1.6, maxTopAccel = 1.4;
const double spinDecay = 0.15, bounceSpinKeep = 0.6, bounceTopKick = 0.55, bounceSideKick = 1.5;
const double floorZ = -0.8, maxFlight = 6;

const double speedMin = 2.0, speedMax = 5.2, depthMin = 0.28, depthMax = 1.43;
const double shotBase = 0.22, fromBall = 0.35, fromSwing = 0.5, fromSweep = 0.2;
const double rallyGain = 0.012, rallyCap = 0.4, ballSlow = 2.0, ballFast = 5.2;
const List<double> easeSteps = [0.9, 0.8, 0.7, 0.6, 0.5];
const double noEase = 0.9, angleFromOffset = 0.62, angleFromSpeed = 0.22, sideMargin = 0.07;
const double topPivot = 0.35, topGain = 1.8, flatHeight = 0.22, flatSpin = 0.6;
const double sweepSpin = 1.1, edgeSpin = 0.3, serveTop = 1.0, serveTopMax = 0.7;
const double perfectZone = 0.25, smashPower = 0.82, curveFix = 0.6;
const double vzMin = -0.5, vzMax = 3.2, vzCoarse = 0.12, vzFine = 0.01;

const double tossZ = 0.18, tossRise = 0.3, strikeZ = 0.26, serveSpeed = 2.3;
const double firstDepth = 0.55, secondDepth = 0.7, crossFromPaddle = 0.6, crossFromSpeed = 0.12;

const int countdownFrom = 3;
const double countdownStep = 0.8, serveDelay = 0.9, pointHold = 1.25, setHold = 1.9, restartHold = 0.35, graceTime = 0.9;
const List<int> milestones = [5, 10, 20, 30];

const Map<PracticeSpeed, double> practiceScale = {PracticeSpeed.slow: 0.78, PracticeSpeed.normal: 1, PracticeSpeed.fast: 1.25};

class AiCfg {
  const AiCfg(this.label, this.blurb, this.reaction, this.speed, this.error, this.mistake, this.placement, this.drive, this.wobble, this.push);
  final String label, blurb;
  final double reaction, speed, error, mistake, placement, drive, wobble, push;
}

const Map<Level, AiCfg> levels = {
  Level.easy: AiCfg('Easy', 'Slow to react, often misses', 0.3, 1.5, 0.1, 0.2, 0, 0, 0.1, 0.1),
  Level.normal: AiCfg('Normal', 'A fair rally partner', 0.2, 2.2, 0.055, 0.09, 0.35, 0.04, 0.1, 0.2),
  Level.hard: AiCfg('Hard', 'Quick and aims away from you', 0.13, 2.8, 0.035, 0.05, 0.75, 0.07, 0.08, 0.3),
  Level.expert: AiCfg('Expert', 'Rarely misses, plays the angles', 0.08, 3.2, 0.018, 0.02, 1, 0.1, 0.06, 0.3),
};
const AiCfg machine = AiCfg('Ball machine', 'Returns every ball, gently', 0, 4, 0.02, 0, 0, -0.12, 0.05, 0);

class PingRules {
  const PingRules(this.target, this.winBy, this.bestOf);
  final int target, winBy, bestOf;
}

const PingRules defaultRules = PingRules(11, 2, 3);

// ---------------------------------------------------------------- physics

double clampD(double v, double lo, double hi) => m.min(hi, m.max(lo, v));
double clampX(double x) => clampD(x, 0, tableW);
Player otherP(Player p) => p == 0 ? 1 : 0;
Player halfOf(double y) => y > tableMidY ? 0 : 1;
int forward(Player p) => p == 0 ? -1 : 1;
bool onTable(double x, double y) => x >= 0 && x <= tableW && y >= 0 && y <= tableL;

/// JavaScript's Math.hypot, step for step (V8 scales by the biggest value and sums with compensation),
/// so results agree with the web code to the last digit.
double hypot(List<double> v) {
  var mx = 0.0;
  for (final x in v) {
    mx = m.max(mx, x.abs());
  }
  if (mx == 0) return 0;
  var sum = 0.0, comp = 0.0;
  for (final x in v) {
    final n = x.abs() / mx;
    final summand = n * n - comp;
    final pre = sum + summand;
    comp = (pre - sum) - summand;
    sum = pre;
  }
  return m.sqrt(sum) * mx;
}

class Ball {
  Ball({this.x = tableW / 2, this.y = tableL, this.z = 0.2, this.vx = 0, this.vy = 0, this.vz = 0, this.top = 0, this.side = 0});
  double x, y, z, vx, vy, vz, top, side;
  Ball copy() => Ball(x: x, y: y, z: z, vx: vx, vy: vy, vz: vz, top: top, side: side);
  void set(Ball o) {
    x = o.x;
    y = o.y;
    z = o.z;
    vx = o.vx;
    vy = o.vy;
    vz = o.vz;
    top = o.top;
    side = o.side;
  }

  double get speed => hypot([vx, vy, vz]);
}

class Paddle {
  Paddle([this.maxSpeed = padMaxSpeed]);
  double x = tableW / 2, vx = 0, d = 0, vd = 0, targetD = 0, target = tableW / 2, maxSpeed;
}

class World {
  Ball ball = Ball();
  List<Paddle> paddles = [Paddle(), Paddle()];
}

enum BallEventType { bounce, floor }

class BallEvent {
  const BallEvent.bounce(this.x, this.y, this.side, this.speed) : type = BallEventType.bounce;
  const BallEvent.floor()
      : type = BallEventType.floor,
        x = 0,
        y = 0,
        side = 0,
        speed = 0;
  final BallEventType type;
  final double x, y, speed;
  final Player side;
}

double batY(Player p, Paddle pad) => paddleY(p) + forward(p) * pad.d;

void stepBall(Ball b, double dt, List<BallEvent> ev) {
  final vh = hypot([b.vx, b.vy]);
  final ax = -drag * b.vx + clampD(sideCurve * b.side * b.vy.abs(), -maxSideAccel, maxSideAccel);
  final ay = -drag * b.vy;
  final az = -gravity - drag * b.vz - clampD(topDip * b.top * vh, -maxTopAccel, maxTopAccel);
  b.vx += ax * dt;
  b.vy += ay * dt;
  b.vz += az * dt;
  b.x += b.vx * dt;
  b.y += b.vy * dt;
  b.z += b.vz * dt;
  final decay = m.exp(-spinDecay * dt);
  b.top *= decay;
  b.side *= decay;
  if (b.vz < 0 && b.z - ballR <= 0 && b.z > -0.1 && onTable(b.x, b.y)) {
    b.z = ballR;
    b.vz = -b.vz * restitution;
    final kick = clampD(1 + bounceTopKick * b.top, 0.6, 1.4);
    b.vy *= (1 - bounceFriction) * kick;
    b.vx = b.vx * (1 - bounceFriction) + bounceSideKick * b.side;
    b.vz *= clampD(1 - 0.25 * b.top, 0.8, 1.2);
    b.top *= bounceSpinKeep;
    b.side *= bounceSpinKeep;
    ev.add(BallEvent.bounce(b.x, b.y, halfOf(b.y), b.speed));
  }
  if (b.z < floorZ) ev.add(const BallEvent.floor());
}

void movePaddle(Paddle p, double dt) {
  final want = clampD((clampX(p.target) - p.x) * padFollow, -p.maxSpeed, p.maxSpeed);
  final before = p.x;
  p.x = clampX(p.x + want * dt);
  p.vx = (p.x - before) / dt;
  final targetD = clampD(p.targetD, -padBackReach, padForwardReach);
  final wantD = clampD((targetD - p.d) * padFollowD, -padMaxSpeedD, padMaxSpeedD);
  final beforeD = p.d;
  p.d = clampD(p.d + wantD * dt, -padBackReach, padForwardReach);
  p.vd = (p.d - beforeD) / dt;
}

typedef Bounce = ({double x, double y, Player side});

List<Bounce> flight(Ball from, int count) {
  final b = from.copy();
  final ev = <BallEvent>[];
  final out = <Bounce>[];
  for (var t = 0.0; t < maxFlight; t += physStep) {
    ev.clear();
    stepBall(b, physStep, ev);
    for (final e in ev) {
      if (e.type == BallEventType.bounce) {
        out.add((x: e.x, y: e.y, side: e.side));
      } else {
        return out;
      }
    }
    if (out.length >= count) return out;
  }
  return out;
}

Bounce? nextBounce(Ball b) {
  final f = flight(b, 1);
  return f.isEmpty ? null : f.first;
}

({double x, double z, double t})? arrival(Ball b, Player p, [bool alreadyBounced = false]) {
  final c = b.copy();
  final ev = <BallEvent>[];
  final plane = paddleY(p);
  final dir = p == 0 ? 1 : -1;
  var bounced = alreadyBounced;
  for (var t = 0.0; t < maxFlight; t += physStep) {
    final py = c.y;
    ev.clear();
    stepBall(c, physStep, ev);
    for (final e in ev) {
      if (e.type == BallEventType.bounce && e.side == p) bounced = true;
      if (e.type == BallEventType.floor) return null;
    }
    if (dir * (py - plane) < 0 && dir * (c.y - plane) >= 0) {
      final dy = c.y - py;
      final f = (plane - py) / (dy == 0 ? 1 : dy);
      return bounced ? (x: c.x - (1 - f) * c.vx * physStep, z: c.z, t: t) : null;
    }
  }
  return null;
}

class PlanIn {
  PlanIn({required this.x, required this.y, required this.z, required this.p, required this.speed, required this.aimX, required this.targetY, required this.top, required this.side, required this.bounces, this.firstY});
  final double x, y, z, speed, aimX, targetY, top, side;
  final Player p;
  final int bounces;
  final double? firstY;
}

class Planned {
  Planned(this.vx, this.vy, this.vz, this.landX, this.landY, this.legal);
  final double vx, vy, vz, landX, landY;
  final bool legal;
}

Planned _tryPlan(PlanIn i, double aimX) {
  final dx = aimX - i.x;
  final dy = i.targetY - i.y;
  var n = hypot([dx, dy]);
  if (n == 0) n = 1;
  final vx = (dx / n) * i.speed;
  final vy = (dy / n) * i.speed;
  final otherSide = otherP(i.p);
  var best = Planned(vx, vy, vzMax, i.x, i.y, false);
  var bestErr = double.infinity;
  void tryVz(double vz) {
    final f = flight(Ball(x: i.x, y: i.y, z: i.z, vx: vx, vy: vy, vz: vz, top: i.top, side: i.side), i.bounces);
    if (f.length < i.bounces) return;
    final last = f[i.bounces - 1];
    final first = f[0];
    final sidesOk = i.bounces == 1 ? first.side == otherSide : first.side == i.p && last.side == otherSide && f.length == 2;
    var err = (last.y - i.targetY).abs();
    if (i.bounces == 2 && i.firstY != null) err += 0.4 * (first.y - i.firstY!).abs();
    if (!sidesOk) err += 3;
    if (err < bestErr) {
      bestErr = err;
      best = Planned(vx, vy, vz, last.x, last.y, sidesOk);
    }
  }

  for (var vz = vzMin; vz <= vzMax + 1e-9; vz += vzCoarse) {
    tryVz(vz);
  }
  final centre = best.vz;
  for (var vz = centre - vzCoarse; vz <= centre + vzCoarse + 1e-9; vz += vzFine) {
    tryVz(vz);
  }
  return best;
}

Planned planShot(PlanIn i) {
  final first = _tryPlan(i, i.aimX);
  final err = first.landX - i.aimX;
  final aim2 = clampD(i.aimX - curveFix * err, sideMargin, tableW - sideMargin);
  if (err.abs() < 0.01) return first;
  final second = _tryPlan(i, aim2);
  return second.legal || !first.legal ? second : first;
}

class Hit {
  Hit({required this.player, required this.u, required this.power, required this.perfect, required this.smash, required this.speed, required this.top, required this.side, required this.legal});
  final Player player;
  final double u, power, speed, top, side;
  final bool perfect, smash, legal;
}

Hit returnShot(Ball b, Player p, Paddle paddle, {required int rally, required double scale, double? bonus, double? aimOffset}) {
  final u = clampD((b.x - paddle.x) / padHalfW, -1, 1);
  final vIn = hypot([b.vx, b.vy]);
  final sp = clampD((vIn - ballSlow) / (ballFast - ballSlow), 0, 1);
  final pv = clampD(paddle.vx / padMaxSpeed, -1, 1);
  final swing = clampD(paddle.vd / padMaxSpeedD, -1, 1);
  final power = clampD(
      shotBase + fromBall * sp + fromSwing * m.max(0, swing) + fromSweep * pv.abs() + m.min(rallyCap, rally * rallyGain) + (bonus ?? 0), 0, 1);
  final speed = (speedMin + (speedMax - speedMin) * power) * scale;
  final depth = depthMin + (depthMax - depthMin) * power;
  final targetY = tableMidY + forward(p) * depth;
  const half = tableW / 2;
  final off = clampD((aimOffset ?? u * angleFromOffset) + pv * angleFromSpeed, -1, 1);
  final aimX = clampD(half + off * (half - sideMargin), sideMargin, tableW - sideMargin);
  final flat = b.z > flatHeight ? flatSpin : 1.0;
  final top = clampD((swing - topPivot) * topGain * flat, -1, 1);
  final side = clampD(pv * sweepSpin + u * swing.abs() * edgeSpin, -1, 1);
  final z = clampD(b.z, 0.04, 0.45);
  final y0 = batY(p, paddle);
  Planned shot(double v) => planShot(PlanIn(x: b.x, y: y0, z: z, p: p, speed: v, aimX: aimX, targetY: targetY, top: top, side: side, bounces: 1));
  var plan = shot(speed);
  for (var k = 0; k < easeSteps.length && !plan.legal && power < noEase; k++) {
    final eased = shot(speed * easeSteps[k]);
    if (eased.legal) plan = eased;
  }
  b.y = y0;
  b.z = z;
  b.vx = plan.vx;
  b.vy = plan.vy;
  b.vz = plan.vz;
  b.top = top;
  b.side = side;
  return Hit(
    player: p,
    u: u,
    power: power,
    perfect: u.abs() <= perfectZone,
    smash: power >= smashPower,
    speed: hypot([plan.vx, plan.vy]),
    top: top,
    side: side,
    legal: plan.legal,
  );
}

void toss(Ball b, Player p, double x) {
  b.x = x;
  b.y = paddleY(p);
  b.z = tossZ;
  b.vx = 0;
  b.vy = 0;
  b.vz = m.sqrt(2 * gravity * tossRise);
  b.top = 0;
  b.side = 0;
}

Planned serveShot(Ball b, Player p, Paddle paddle, double scale) {
  const half = tableW / 2;
  final pv = clampD(paddle.vx / padMaxSpeed, -1, 1);
  final cross = clampD(-((paddle.x - half) / half) * crossFromPaddle + pv * crossFromSpeed, -1, 1);
  final aimX = clampD(half + cross * (half - sideMargin), sideMargin, tableW - sideMargin);
  final dir = forward(p);
  final swing = clampD(paddle.vd / padMaxSpeedD, -1, 1);
  final top = clampD((swing - topPivot) * serveTop, -serveTopMax, serveTopMax);
  final y0 = b.y;
  final plan = planShot(PlanIn(
    x: b.x,
    y: y0,
    z: b.z,
    p: p,
    speed: serveSpeed * scale,
    aimX: aimX,
    targetY: tableMidY + dir * secondDepth,
    firstY: p == 0 ? tableL - firstDepth : firstDepth,
    top: top,
    side: clampD(pv * 0.5, -1, 1),
    bounces: 2,
  ));
  b.vx = plan.vx;
  b.vy = plan.vy;
  b.vz = plan.vz;
  b.side = clampD(pv * 0.5, -1, 1);
  b.top = top;
  return plan;
}

double sideOfBat(Player p, double y, Paddle paddle) => -forward(p) * (y - batY(p, paddle));

({double x, double z})? reachedPaddle(double prevRel, Ball b, Player p, Paddle paddle) {
  final rel = sideOfBat(p, b.y, paddle);
  if (!(prevRel < 0 && rel >= 0)) return null;
  final x = b.x, z = b.z;
  if ((x - paddle.x).abs() > padHalfW + ballR) return null;
  if (z < padReachDown || z > padReachUp) return null;
  return (x: x, z: z);
}

// ---------------------------------------------------------------- rally rules

enum Reason { serve, out, ownHalf, doubleBounce, missed }

typedef Verdict = ({Player winner, Reason reason});
enum Stage { idle, toss, serve, rally, done }

class RallyRules {
  Stage stage = Stage.idle;
  Player server = 0;
  Player? hitter;
  bool bounced = false;
  int _serveBounces = 0;

  void begin(Player s) {
    server = s;
    stage = Stage.toss;
    hitter = null;
    bounced = false;
    _serveBounces = 0;
  }

  void hit(Player p) {
    if (stage == Stage.toss && p == server) {
      stage = Stage.serve;
    } else if (stage == Stage.rally) {
      stage = Stage.rally;
    } else {
      return;
    }
    hitter = p;
    bounced = false;
  }

  bool canHit(Player p) => stage == Stage.rally && hitter != null && p != hitter && bounced;

  Verdict _point(Player winner, Reason reason) {
    stage = Stage.done;
    return (winner: winner, reason: reason);
  }

  Verdict? bounce(Player side) {
    final h = hitter;
    if (h == null) return null;
    if (stage == Stage.serve) {
      final receiver = otherP(server);
      if (_serveBounces == 0) {
        if (side != server) return _point(receiver, Reason.serve);
        _serveBounces = 1;
        return null;
      }
      if (side != receiver) return _point(receiver, Reason.serve);
      stage = Stage.rally;
      bounced = true;
      return null;
    }
    if (stage != Stage.rally) return null;
    if (!bounced) {
      if (side == otherP(h)) {
        bounced = true;
        return null;
      }
      return _point(otherP(h), Reason.ownHalf);
    }
    return _point(h, side == otherP(h) ? Reason.doubleBounce : Reason.missed);
  }

  Verdict? floor() {
    final h = hitter;
    if (h == null) return null;
    if (stage == Stage.serve) return _point(otherP(server), Reason.serve);
    if (stage != Stage.rally) return null;
    return bounced ? _point(h, Reason.missed) : _point(otherP(h), Reason.out);
  }
}

// ---------------------------------------------------------------- scoring

class Score {
  const Score({this.p0 = 0, this.p1 = 0, this.s0 = 0, this.s1 = 0, this.setIndex = 0, this.firstServer = 0});
  final int p0, p1, s0, s1, setIndex;
  final Player firstServer;
  int points(Player p) => p == 0 ? p0 : p1;
  int sets(Player p) => p == 0 ? s0 : s1;
}

int setsToWin(PingRules r) => (r.bestOf / 2).ceil();

bool isDeuce(Score s, PingRules r) => s.p0 >= r.target - 1 && s.p1 >= r.target - 1;

Player serverFor(Score s, PingRules r) {
  final n = s.p0 + s.p1;
  final d = 2 * (r.target - 1);
  final swaps = n < d ? n ~/ 2 : d ~/ 2 + (n - d);
  final first = s.setIndex % 2 == 0 ? s.firstServer : otherP(s.firstServer);
  return swaps % 2 == 0 ? first : otherP(first);
}

Player? setWinner(Score s, PingRules r) {
  for (final p in [0, 1]) {
    if (s.points(p) >= r.target && s.points(p) - s.points(otherP(p)) >= r.winBy) return p;
  }
  return null;
}

({Score score, Player? setWon, Player? matchWon}) awardPoint(Score s, PingRules r, Player p) {
  final p0 = s.p0 + (p == 0 ? 1 : 0), p1 = s.p1 + (p == 1 ? 1 : 0);
  final next = Score(p0: p0, p1: p1, s0: s.s0, s1: s.s1, setIndex: s.setIndex, firstServer: s.firstServer);
  final w = setWinner(next, r);
  if (w == null) return (score: next, setWon: null, matchWon: null);
  final s0 = s.s0 + (w == 0 ? 1 : 0), s1 = s.s1 + (w == 1 ? 1 : 0);
  final done = (w == 0 ? s0 : s1) >= setsToWin(r);
  return (
    score: Score(p0: done ? p0 : 0, p1: done ? p1 : 0, s0: s0, s1: s1, setIndex: s.setIndex + 1, firstServer: s.firstServer),
    setWon: w,
    matchWon: done ? w : null,
  );
}

bool isMatchPoint(Score s, PingRules r, Player p) => awardPoint(s, r, p).matchWon == p;
Player? matchPointFor(Score s, PingRules r) => isMatchPoint(s, r, 0) ? 0 : (isMatchPoint(s, r, 1) ? 1 : null);

// ---------------------------------------------------------------- computer player

double _gauss(Rnd rnd) => m.sqrt(-2 * m.log(rnd() + 1e-9)) * m.cos(2 * m.pi * rnd());

class AiContext {
  const AiContext({required this.t, required this.incoming, required this.hitAt, required this.bounced, required this.opponentX, required this.ballId});
  final double t, hitAt, opponentX;
  final bool incoming, bounced;
  final int ballId;
}

class AiPlayer {
  AiPlayer(this.cfg, this.player, this.rnd);
  final AiCfg cfg;
  final Player player;
  final Rnd rnd;
  double _err = 0;
  int _seenBall = -1;
  double? _read;
  int _readAt = -1;

  double get speed => cfg.speed;

  void reset() {
    _err = 0;
    _seenBall = -1;
    _read = null;
    _readAt = -1;
  }

  double bonus() => clampD(cfg.drive + _gauss(rnd) * cfg.wobble, -0.4, 0.5);

  double stroke(double z) {
    final push = z < 0.09 && rnd() < cfg.push;
    final swing = push ? 0.06 : 0.42 + cfg.drive * 2 + _gauss(rnd) * cfg.wobble;
    return clampD(swing, -0.2, 1) * padMaxSpeedD;
  }

  double update(World w, AiContext c) {
    const mid = tableW / 2;
    if (!c.incoming) {
      _read = null;
      return mid;
    }
    if (c.ballId != _seenBall) {
      _seenBall = c.ballId;
      _read = null;
      _err = _gauss(rnd) * cfg.error;
      if (rnd() < cfg.mistake) {
        final sign = rnd() < 0.5 ? -1 : 1;
        _err += sign * (0.22 + rnd() * 0.2);
      }
    }
    if (c.t - c.hitAt < cfg.reaction) return w.paddles[player].target;
    final key = c.bounced ? 1 : 0;
    if (_read == null || _readAt != key) {
      final a = arrival(w.ball, player, c.bounced);
      _readAt = key;
      _read = a?.x;
    }
    if (_read == null) return mid;
    final away = c.opponentX < mid ? 1 : -1;
    final u = cfg.placement * 0.7 * away;
    return clampD(_read! - u * padHalfW + _err, 0, tableW);
  }
}

import 'dart:math' as m;

import 'pingpong_core.dart';

/// The match: a state machine that owns the clock and the dice and knows nothing about the screen.
/// A port of the web `pingpong/game.ts` (the drawing-only parts, such as the bat swoosh and ball
/// trail, are left to the screen).
enum Phase { idle, countdown, serve, toss, rally, point, paused, setComplete, matchComplete, restarting }

enum GameEventType { tick, toss, hit, bounce, milestone, point, setEnd, matchEnd, matchPoint, pause, resume }

class GameEvent {
  const GameEvent(this.type, {this.n = 0, this.player, this.hit, this.rally = 0, this.combo = 0, this.side = 0, this.speed = 0, this.reason});
  final GameEventType type;
  final int n, rally, combo, side;
  final Player? player; // server, winner, or matchPoint player
  final Hit? hit;
  final double speed;
  final Reason? reason;
}

class PlayerStats {
  int points = 0, hits = 0, perfect = 0, smashes = 0, maxCombo = 0;
  double maxSpeed = 0;
}

class Stats {
  final List<PlayerStats> players = [PlayerStats(), PlayerStats()];
  int longestRally = 0, rallies = 0;
  double seconds = 0;
}

class PingGame {
  PingGame({required this.mode, required this.rules, Level? level, PracticeSpeed practiceSpeed = PracticeSpeed.normal, List<Level?>? bots, Rnd? rnd, this.onEvent})
      : rnd = rnd ?? m.Random().nextDouble {
    final lv = bots ?? [null, mode == PingMode.ai ? (level ?? Level.normal) : null];
    _bots = [
      lv[0] != null ? AiPlayer(levels[lv[0]]!, 0, this.rnd) : null,
      lv[1] != null ? AiPlayer(levels[lv[1]]!, 1, this.rnd) : null,
    ];
    if (mode == PingMode.practice) _bots[1] = AiPlayer(machine, 1, this.rnd);
    speedScale = mode == PingMode.practice ? practiceScale[practiceSpeed]! : 1;
    _applyBotSpeeds();
  }

  final PingMode mode;
  final PingRules rules;
  final Rnd rnd;
  final void Function(GameEvent)? onEvent;
  late final List<AiPlayer?> _bots;
  late final double speedScale;

  Phase phase = Phase.idle;
  World world = World();
  final RallyRules judge = RallyRules();
  Score score = const Score();
  Stats stats = Stats();
  Player? winner;
  int rally = 0;
  int version = 0;
  Player? pointWinner;
  Reason? reason;
  ({double x, double y})? marker;
  double phaseT = 0;

  double _clock = 0, _acc = 0, _lastTickN = 0, _grace = 0, _hitAt = 0;
  Phase _pausedFrom = Phase.idle;
  int _hitId = 0;
  ({Player? setWon, Player? matchWon}) _pending = (setWon: null, matchWon: null);
  List<int> _combo = [0, 0];
  final List<BallEvent> _ev = [];

  bool isBot(Player p) => _bots[p] != null;

  void _applyBotSpeeds() {
    for (final p in [0, 1]) {
      world.paddles[p].maxSpeed = _bots[p]?.speed ?? padMaxSpeed;
    }
  }

  void _emit(GameEvent e) => onEvent?.call(e);

  void _go(Phase p) {
    phase = p;
    phaseT = 0;
    version++;
  }

  void start() {
    if (phase != Phase.idle) return;
    _beginCountdown();
  }

  void _beginCountdown() {
    _go(Phase.countdown);
    _emit(const GameEvent(GameEventType.tick, n: countdownFrom));
    _lastTickN = countdownFrom.toDouble();
    _restBall(serverFor(score, rules));
  }

  void restart() {
    if (phase == Phase.restarting) return;
    _go(Phase.restarting);
  }

  void _reset() {
    world = World();
    _applyBotSpeeds();
    score = const Score();
    stats = Stats();
    winner = null;
    rally = 0;
    _combo = [0, 0];
    marker = null;
    pointWinner = null;
    reason = null;
    _pending = (setWon: null, matchWon: null);
    _hitId = 0;
    for (final b in _bots) {
      b?.reset();
    }
    _clock = 0;
    _acc = 0;
  }

  void pause() {
    if (phase == Phase.paused || phase == Phase.idle || phase == Phase.restarting || phase == Phase.matchComplete) return;
    _pausedFrom = phase;
    _go(Phase.paused);
    _emit(const GameEvent(GameEventType.pause));
  }

  void resume() {
    if (phase != Phase.paused) return;
    final back = _pausedFrom;
    _go(back);
    if (back == Phase.rally || back == Phase.toss) _grace = graceTime;
    _emit(const GameEvent(GameEventType.resume));
  }

  void setTarget(Player p, double x) {
    if (_bots[p] != null) return;
    world.paddles[p].target = clampX(x);
  }

  void setDepth(Player p, double d) {
    if (_bots[p] != null) return;
    world.paddles[p].targetD = clampD(d, -padBackReach, padForwardReach);
  }

  bool serve(Player p) {
    if (phase != Phase.serve || judge.server != p || _bots[p] != null) return false;
    _startToss();
    return true;
  }

  void advance(double dt) {
    if (!(dt > 0)) return;
    if (phase == Phase.idle || phase == Phase.paused || phase == Phase.matchComplete) {
      if (phase == Phase.matchComplete) phaseT += m.min(dt, 0.1);
      return;
    }
    _acc += m.min(m.max(dt, 0), physStep * physMaxSteps);
    while (_acc >= physStep) {
      _acc -= physStep;
      _tick(physStep);
      if (phase == Phase.paused || phase == Phase.matchComplete) break;
    }
  }

  void _botTargets() {
    final playing = phase == Phase.rally;
    for (final p in [0, 1]) {
      final bot = _bots[p];
      if (bot == null) continue;
      final o = otherP(p);
      world.paddles[p].target = bot.update(
        world,
        AiContext(t: _clock, incoming: playing && judge.hitter == o, hitAt: _hitAt, bounced: judge.bounced, opponentX: world.paddles[o].x, ballId: _hitId),
      );
    }
  }

  void _tick(double dt) {
    _clock += dt;
    phaseT += dt;
    if (phase == Phase.rally || phase == Phase.toss) stats.seconds += dt;
    _botTargets();
    switch (phase) {
      case Phase.restarting:
        _moveOnly(dt);
        if (phaseT >= restartHold) {
          _reset();
          _beginCountdown();
        }
      case Phase.countdown:
        _moveOnly(dt);
        _restBall(serverFor(score, rules));
        final n = countdownFrom - (phaseT / countdownStep).floor();
        if (n < _lastTickN && n > 0) {
          _lastTickN = n.toDouble();
          _emit(GameEvent(GameEventType.tick, n: n));
        }
        if (phaseT >= countdownFrom * countdownStep) _beginServe();
      case Phase.serve:
        _moveOnly(dt);
        _restBall(judge.server);
        if (_bots[judge.server] != null && phaseT >= serveDelay) _startToss();
      case Phase.toss:
        if (_grace > 0) {
          _grace -= dt;
          _moveOnly(dt);
          break;
        }
        _moveOnly(dt);
        _tossStep(dt);
      case Phase.rally:
        if (_grace > 0) {
          _grace -= dt;
          _moveOnly(dt);
          break;
        }
        _rallyStep(dt);
      case Phase.point:
        _moveOnly(dt);
        if (phaseT >= pointHold) {
          if (_pending.matchWon != null) {
            winner = _pending.matchWon;
            _go(Phase.matchComplete);
            _emit(GameEvent(GameEventType.matchEnd, player: winner));
          } else if (_pending.setWon != null) {
            _go(Phase.setComplete);
            _emit(GameEvent(GameEventType.setEnd, player: _pending.setWon));
          } else {
            _beginServe();
          }
        }
      case Phase.setComplete:
        _moveOnly(dt);
        if (phaseT >= setHold) _beginCountdown();
      default:
        break;
    }
  }

  void _moveOnly(double dt) {
    for (final p in world.paddles) {
      movePaddle(p, dt);
    }
  }

  void _restBall(Player server) {
    final b = world.ball;
    b.x = world.paddles[server].x;
    b.y = paddleY(server);
    b.z = tossZ;
    b.vx = b.vy = b.vz = 0;
    b.top = b.side = 0;
  }

  void _beginServe() {
    final s = serverFor(score, rules);
    judge.begin(s);
    _restBall(s);
    marker = null;
    _go(Phase.serve);
    final mp = mode == PingMode.practice ? null : matchPointFor(score, rules);
    if (mp != null) _emit(GameEvent(GameEventType.matchPoint, player: mp));
  }

  void _startToss() {
    final s = judge.server;
    toss(world.ball, s, world.paddles[s].x);
    rally = 0;
    _combo = [0, 0];
    reason = null;
    pointWinner = null;
    _go(Phase.toss);
    _emit(GameEvent(GameEventType.toss, player: s));
  }

  void _tossStep(double dt) {
    final b = world.ball;
    _ev.clear();
    stepBall(b, dt, _ev);
    if (b.vz < 0 && b.z <= strikeZ) {
      final s = judge.server;
      final paddle = world.paddles[s];
      final plan = serveShot(b, s, paddle, speedScale);
      judge.hit(s);
      _hitId++;
      _hitAt = _clock;
      final hit = Hit(player: s, u: 0, power: 0, perfect: false, smash: false, speed: hypot([plan.vx, plan.vy]), top: 0, side: b.side, legal: plan.legal);
      _afterHit(hit, true);
      _go(Phase.rally);
    }
  }

  void _rallyStep(double dt) {
    final b = world.ball;
    final prevRel = [sideOfBat(0, b.y, world.paddles[0]), sideOfBat(1, b.y, world.paddles[1])];
    _ev.clear();
    movePaddle(world.paddles[0], dt);
    movePaddle(world.paddles[1], dt);
    stepBall(b, dt, _ev);
    for (final e in _ev) {
      Verdict? v;
      if (e.type == BallEventType.bounce) {
        marker = null;
        _emit(GameEvent(GameEventType.bounce, side: e.side, speed: e.speed));
        v = judge.bounce(e.side);
      } else {
        v = judge.floor();
      }
      if (v != null) {
        _resolve(v);
        return;
      }
    }
    for (final p in [0, 1]) {
      if (!judge.canHit(p)) continue;
      final r = reachedPaddle(prevRel[p], b, p, world.paddles[p]);
      if (r == null) continue;
      b.x = r.x;
      b.z = r.z;
      final bot = _bots[p];
      if (bot != null) world.paddles[p].vd = bot.stroke(b.z);
      final bonus = bot?.bonus();
      final before = b.copy();
      var hit = returnShot(b, p, world.paddles[p], rally: rally, scale: speedScale, bonus: bonus);
      if (bot != null && !hit.legal) {
        b.set(before);
        world.paddles[p].vd = 0.4 * padMaxSpeedD;
        hit = returnShot(b, p, world.paddles[p], rally: rally, scale: speedScale, bonus: 0);
      }
      judge.hit(p);
      _hitId++;
      _hitAt = _clock;
      _afterHit(hit, false);
      if (mode == PingMode.practice && p == 1) {
        final nb = nextBounce(b);
        marker = nb == null ? null : (x: nb.x, y: nb.y);
      }
      break;
    }
  }

  void _afterHit(Hit h, bool isServe) {
    rally++;
    final ps = stats.players[h.player];
    ps.hits++;
    if (!isServe && h.perfect) {
      ps.perfect++;
      _combo[h.player]++;
      ps.maxCombo = m.max(ps.maxCombo, _combo[h.player]);
    } else if (!isServe) {
      _combo[h.player] = 0;
    }
    if (h.smash) ps.smashes++;
    ps.maxSpeed = m.max(ps.maxSpeed, h.speed);
    stats.longestRally = m.max(stats.longestRally, rally);
    _emit(GameEvent(GameEventType.hit, hit: h, rally: rally, combo: _combo[h.player]));
    if (milestones.contains(rally)) _emit(GameEvent(GameEventType.milestone, rally: rally));
  }

  void _resolve(Verdict v) {
    stats.rallies++;
    final r = rally;
    reason = v.reason;
    if (mode == PingMode.practice) {
      pointWinner = null;
      _pending = (setWon: null, matchWon: null);
      _go(Phase.point);
      _emit(GameEvent(GameEventType.point, rally: r, reason: v.reason));
      return;
    }
    final res = awardPoint(score, rules, v.winner);
    stats.players[v.winner].points++;
    score = res.score;
    pointWinner = v.winner;
    _pending = (setWon: res.setWon, matchWon: res.matchWon);
    _go(Phase.point);
    _emit(GameEvent(GameEventType.point, player: v.winner, rally: r, reason: v.reason));
  }

  // What the screen needs to know.
  int get count => (phase == Phase.countdown || (phase == Phase.paused && _pausedFrom == Phase.countdown))
      ? m.max(1, countdownFrom - (phaseT / countdownStep).floor())
      : 0;
  Player get server => serverFor(score, rules);
  Phase get shownPhase => phase == Phase.paused ? _pausedFrom : phase;
  Player? get serveWait => shownPhase == Phase.serve && _bots[server] == null ? server : null;
  Player? get matchPoint => mode == PingMode.practice ? null : matchPointFor(score, rules);
  bool get deuce => mode != PingMode.practice && isDeuce(score, rules);
  bool get ballVisible => shownPhase != Phase.idle && shownPhase != Phase.restarting;
  double get ballSpeed => clampD(world.ball.speed / speedMax, 0, 1);
}

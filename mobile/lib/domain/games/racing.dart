import 'dart:math';

/// Mini racing rules and physics, a port of the web `racing/engine.ts`. A road of four lanes (x from
/// 0 to 4). The player's car stays at y = 0; a car's `y` is how far ahead of the player it is.
/// All randomness comes from the injected [Race.rnd], so a run can be replayed exactly.
const int lanes = 4;
const double roadAhead = 10;
const double roadBehind = 2;

const double carHalfW = 0.29;
const double carHalfL = 0.4;
const double carMaxSide = 6.5;
const double carFollow = 14;

const int runLives = 3;
const double baseSpeed = 6;
const double topSpeed = 11;
const double perSpeed = 150;
const double trafficSpeed = 3;
const double nitroBoost = 1.35;
const double nitroDrain = 0.4;
const double nitroGain = 0.4;
const double nearGain = 0.06;
const int nearBonus = 5;
const double nearReach = 0.85;
const double invulnerableFor = 1.6;
const double crashKeep = 0.5;
const double rowSeconds = 0.55;
const double rowMin = 2.6;
const double stepSeconds = 1 / 60;
const double maxFrame = 0.1;

class Traffic {
  Traffic(this.id, this.x, this.y, this.tint);
  final int id;
  double x, y;
  final int tint;
}

class TrafficRow {
  TrafficRow(this.y, this.from, this.to);
  double y;
  final int from, to;
}

class Bolt {
  Bolt(this.id, this.x, this.y);
  final int id;
  double x, y;
}

enum RaceEventType { crash, bolt, near, over }

class RaceEvent {
  const RaceEvent(this.type, [this.livesLeft = 0]);
  final RaceEventType type;
  final int livesLeft;
}

double laneX(int lane) => lane + 0.5;
double _clamp(double v, double lo, double hi) => min(hi, max(lo, v));

class Race {
  Race([double Function()? rnd]) : rnd = rnd ?? Random().nextDouble {
    safeLane = (this.rnd() * lanes).floor();
  }

  final double Function() rnd;
  double x = laneX(1);
  double speed = baseSpeed;
  double distance = 0;
  int bonus = 0;
  int lives = runLives;
  double nitro = 0.5;
  bool over = false;
  List<Traffic> cars = [];
  List<Bolt> bolts = [];
  List<TrafficRow> rows = [];
  double _target = laneX(1);
  bool _wantBoost = false;
  bool boosting = false;
  double _immune = 0;
  int safeLane = 1;
  double _lastRow = roadAhead + 1;
  int _nextId = 1;
  double _spare = 0;

  int get score => (distance * 2).floor() + bonus;
  bool get invulnerable => _immune > 0;

  /// Where the finger wants the car, in road units.
  void steer(double to) => _target = _clamp(to, carHalfW + 0.05, lanes - carHalfW - 0.05);
  void setNitro(bool on) => _wantBoost = on;

  double _cruise() => min(topSpeed, baseSpeed + distance / perSpeed);

  List<RaceEvent> advance(double dt) {
    final out = <RaceEvent>[];
    if (over) return out;
    _spare += _clamp(dt, 0, maxFrame);
    while (_spare >= stepSeconds && !over) {
      _spare -= stepSeconds;
      _tick(stepSeconds, out);
    }
    return out;
  }

  void _tick(double dt, List<RaceEvent> out) {
    final want = _clamp((_target - x) * carFollow, -carMaxSide, carMaxSide);
    x += want * dt;

    boosting = _wantBoost && nitro > 0;
    if (boosting) nitro = max(0, nitro - nitroDrain * dt);
    final goal = _cruise() * (boosting ? nitroBoost : 1);
    speed += (goal - speed) * min(1, dt * 1.6);
    _immune = max(0, _immune - dt);

    distance += speed * dt;
    final closing = speed - trafficSpeed;
    for (final c in cars) {
      c.y -= closing * dt;
    }
    for (final b in bolts) {
      b.y -= speed * dt;
    }
    for (final w in rows) {
      w.y -= closing * dt;
    }

    _lastRow -= closing * dt;
    if (_lastRow <= roadAhead + 1 - max(rowMin, closing * rowSeconds)) _spawnRow();

    for (final b in bolts) {
      if (b.y.abs() < 0.6 && (b.x - x).abs() < 0.5) {
        b.y = -99;
        nitro = min(1, nitro + nitroGain);
        out.add(const RaceEvent(RaceEventType.bolt));
      }
    }
    for (final c in cars) {
      final hit = c.y.abs() < carHalfL * 2 && (c.x - x).abs() < carHalfW * 2;
      if (hit && _immune == 0) {
        lives--;
        _immune = invulnerableFor;
        speed *= crashKeep;
        nitro = max(0, nitro - 0.15);
        out.add(RaceEvent(RaceEventType.crash, lives));
        if (lives <= 0) {
          over = true;
          out.add(const RaceEvent(RaceEventType.over));
          return;
        }
      }
      final prev = c.y + closing * dt;
      if (prev > 0 && c.y <= 0 && !hit && (c.x - x).abs() < nearReach) {
        bonus += nearBonus;
        nitro = min(1, nitro + nearGain);
        out.add(const RaceEvent(RaceEventType.near));
      }
    }
    cars = cars.where((c) => c.y > -roadBehind - 1).toList();
    bolts = bolts.where((b) => b.y > -roadBehind - 1).toList();
    rows = rows.where((w) => w.y > -roadBehind - 1).toList();
  }

  void _spawnRow() {
    final open = safeLane;
    final step = (rnd() * 3).floor() - 1;
    safeLane = (open + step).clamp(0, lanes - 1);
    rows.add(TrafficRow(roadAhead + 1, open, safeLane));
    final most = min(lanes - 1, 1 + (distance / 400).floor());
    final free = {open, safeLane};
    final free2 = <int>[for (var l = 0; l < lanes; l++) if (!free.contains(l)) l];
    var count = min(free2.length, 1 + (rnd() * most).floor());
    while (count-- > 0) {
      final i = (rnd() * free2.length).floor();
      final lane = free2.removeAt(i);
      cars.add(Traffic(_nextId++, laneX(lane), roadAhead + 1, (rnd() * 4).floor()));
    }
    if (rnd() < 0.14) bolts.add(Bolt(_nextId++, laneX(safeLane), roadAhead + 3));
    _lastRow = roadAhead + 1;
  }
}


import 'game_settings.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/games/pingpong_core.dart';
import '../../domain/games/pingpong_game.dart';

/// Table tennis: set up a match, then play it on a top-down table. The rules, physics and computer
/// player are ports of the web game (compared with it in tests); the table, bats and touch controls
/// are drawn and handled natively here. Settings and scores are not saved.
class PingPongScreen extends StatefulWidget {
  const PingPongScreen({super.key, this.random});
  final Rnd? random;
  @override
  State<PingPongScreen> createState() => _PingPongScreenState();
}

class _PingPongScreenState extends State<PingPongScreen> {
  PingMode _mode = PingMode.ai;
  Level _level = Level.normal;
  PracticeSpeed _speed = PracticeSpeed.normal;
  int _target = 11, _bestOf = 3;
  bool _playing = false;

  @override
  Widget build(BuildContext context) {
    if (_playing) {
      return _PlayView(
        key: const Key('pp-play-view'),
        mode: _mode,
        level: _level,
        speed: _speed,
        rules: PingRules(_target, 2, _bestOf),
        random: widget.random,
        onMenu: () => setState(() => _playing = false),
        onExit: () => Navigator.of(context).maybePop(),
      );
    }
    final h = Theme.of(context).textTheme;
    Widget seg<T>(String label, T value, List<(T, String)> options, void Function(T) on, {String? hint, String? key}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: h.titleSmall),
            const SizedBox(height: 4),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final o in options)
                ChoiceChip(
                  key: key == null ? null : Key('$key-${o.$1.toString().split('.').last}'),
                  label: Text(o.$2),
                  selected: value == o.$1,
                  onSelected: (_) => setState(() => on(o.$1)),
                ),
            ]),
            if (hint != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(hint, style: h.bodySmall)),
          ],
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Table tennis')),
      body: SingleChildScrollView(key: const Key('pp-menu'), padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Slide your paddle. Hit the middle. Win by two.', textAlign: TextAlign.center),
        const SizedBox(height: 16),
        seg<PingMode>('Game mode', _mode, const [
          (PingMode.ai, 'Vs computer'),
          (PingMode.local, '2 players'),
          (PingMode.practice, 'Practice'),
        ], (v) => _mode = v, key: 'pp-mode', hint: switch (_mode) {
          PingMode.ai => 'You against the computer.',
          PingMode.local => 'Two people on one phone: bottom half and top half.',
          PingMode.practice => 'No score. A ball machine returns every ball.',
        }),
        const SizedBox(height: 12),
        if (_mode == PingMode.ai) ...[
          seg<Level>('Computer level', _level, [for (final l in Level.values) (l, levels[l]!.label)], (v) => _level = v, key: 'pp-level', hint: levels[_level]!.blurb),
          const SizedBox(height: 12),
        ],
        if (_mode == PingMode.practice) ...[
          seg<PracticeSpeed>('Ball speed', _speed, const [
            (PracticeSpeed.slow, 'Slow'),
            (PracticeSpeed.normal, 'Normal'),
            (PracticeSpeed.fast, 'Fast'),
          ], (v) => _speed = v, key: 'pp-speed'),
          const SizedBox(height: 12),
        ],
        if (_mode != PingMode.practice) ...[
          seg<int>('First to', _target, const [(5, '5'), (7, '7'), (11, '11'), (21, '21')], (v) => _target = v, key: 'pp-target'),
          const SizedBox(height: 12),
          seg<int>('Match', _bestOf, const [(1, 'Single set'), (3, 'Best of 3'), (5, 'Best of 5')], (v) => _bestOf = v, key: 'pp-bestof'),
          const SizedBox(height: 12),
        ],
        FilledButton(key: const Key('pp-play'), onPressed: () => setState(() => _playing = true), child: const Text('Play')),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const Key('pp-help'),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('How to play'),
              content: const SingleChildScrollView(
                child: Text(
                  '• Slide a finger left and right to move your paddle (bottom of the screen). Slide it up toward the middle as you hit for a faster shot.\n'
                  '• Tap to serve, or rest your thumb on the paddle. The ball is tossed and struck as it falls. A serve must bounce on your side, then on your opponent\'s side.\n'
                  '• There is no net. A return must bounce once on your side and then on your opponent\'s side. Let it bounce twice, hit it out, or bounce it on your own side, and your opponent scores.\n'
                  '• Hit with the middle of the paddle for a straight shot, near the edge to angle it. A hard shot can fly long.\n'
                  '• First to 11 wins a game and you must win by two. Serve changes every two points, and every point from 10-10.\n'
                  '• 2 players: the lower half of the screen is player 1 and the upper half is player 2. Each finger keeps its own paddle.',
                ),
              ),
              actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
            ),
          ),
          child: const Text('How to play'),
        ),
      ])),
    );
  }
}

// ---- touches (a port of the web `controls.ts`) ----

class _Touches {
  _Touches(this.split) : sensitivity = GameFeedback.instance.settings.value.sensitivity;
  final bool split;
  final double sensitivity;
  final Map<int, Player> _owner = {};
  final List<int?> _held = [null, null];

  double aim(double nx) => clampX(tableW / 2 + (nx - 0.5) * tableW * sensitivity);
  Player playerAt(double ny) => !split || ny >= 0.5 ? 0 : 1;
  bool holding(Player p) => _held[p] != null;
  double depth(Player player, double ny) {
    final y = ny * tableL;
    final d = player == 0 ? paddleY(0) - y : y - paddleY(1);
    return clampD(d, -padBackReach, padForwardReach);
  }

  ({Player player, double x, double d})? down(int id, double nx, double ny) {
    if (_owner.containsKey(id)) return null;
    final player = playerAt(ny);
    if (_held[player] != null) return null;
    _owner[id] = player;
    _held[player] = id;
    return (player: player, x: aim(nx), d: depth(player, ny));
  }

  ({Player player, double x, double d})? move(int id, double nx, double ny) {
    final player = _owner[id];
    if (player == null) return null;
    return (player: player, x: aim(nx), d: depth(player, ny));
  }

  Player? up(int id) {
    final player = _owner.remove(id);
    if (player == null) return null;
    _held[player] = null;
    return player;
  }
}

// The picture is 360 x 740 with the table drawn from above (as in the web game).
const double _w = 360, _h = 740, _k = 191, _lift = 0.6;
const double _yTop = (_h - tableL * _k) / 2;
Offset _project(double x, double y, [double z = 0]) => Offset(_w / 2 + (x - tableW / 2) * _k, _yTop + y * _k - z * _lift * _k);
({double x, double y}) _unproject(double cx, double cy) => (x: tableW / 2 + (cx - _w / 2) / _k, y: (cy - _yTop) / _k);

const _p0 = Color(0xFFFF6B6B), _p1 = Color(0xFF2EC4B6);

const _reasons = {
  Reason.serve: 'Serve fault',
  Reason.out: 'Out',
  Reason.ownHalf: 'Bounced on own side',
  Reason.doubleBounce: 'Second bounce',
  Reason.missed: 'Missed',
};

class _PlayView extends StatefulWidget {
  const _PlayView({super.key, required this.mode, required this.level, required this.speed, required this.rules, required this.onMenu, required this.onExit, this.random});
  final PingMode mode;
  final Level level;
  final PracticeSpeed speed;
  final PingRules rules;
  final Rnd? random;
  final VoidCallback onMenu, onExit;
  @override
  State<_PlayView> createState() => _PlayViewState();
}

class _PlayViewState extends State<_PlayView> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final PingGame _game = PingGame(mode: widget.mode, rules: widget.rules, level: widget.level, practiceSpeed: widget.speed, rnd: widget.random);
  late final _Touches _touches = _Touches(widget.mode == PingMode.local);
  late final Ticker _ticker = createTicker(_onTick);
  final _frame = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  double _clock = 0;
  int _version = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _game.start();
    _ticker.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _game.pause();
  }

  void _onTick(Duration elapsed) {
    final dt = _last == Duration.zero ? 0.0 : (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _clock += dt;
    _game.advance(dt);
    final w = _game.serveWait;
    if (w != null && _game.phaseT > 0.9 && _touches.holding(w)) _game.serve(w);
    _frame.value++;
    if (_game.version != _version) {
      _version = _game.version;
      GameFeedback.instance.tap();
      setState(() {});
    }
  }

  ({double nx, double ny}) _point(Offset local, Size size) {
    final at = _unproject(local.dx / size.width * _w, local.dy / size.height * _h);
    return (nx: at.x / tableW, ny: at.y / tableL);
  }

  void _down(PointerDownEvent e, Size size) {
    if (_game.phase == Phase.paused) return;
    final p = _point(e.localPosition, size);
    final t = _touches.down(e.pointer, p.nx, p.ny);
    _game.serve(_touches.playerAt(p.ny));
    if (t != null) {
      _game.setTarget(t.player, t.x);
      _game.setDepth(t.player, t.d);
    }
  }

  void _move(PointerMoveEvent e, Size size) {
    final p = _point(e.localPosition, size);
    final t = _touches.move(e.pointer, p.nx, p.ny);
    if (t != null && _game.phase != Phase.paused) {
      _game.setTarget(t.player, t.x);
      _game.setDepth(t.player, t.d);
    }
  }

  void _up(PointerEvent e) {
    final p = _touches.up(e.pointer);
    if (p != null) _game.setDepth(p, 0);
  }

  (String, String) get _names => switch (widget.mode) {
        PingMode.local => ('Player 1', 'Player 2'),
        PingMode.practice => ('You', 'Machine'),
        PingMode.ai => ('You', 'Computer'),
      };

  String get _banner {
    final g = _game;
    final (n0, n1) = _names;
    String who(Player? p) => p == 0 ? n0 : n1;
    final ph = g.phase;
    if (ph == Phase.point && widget.mode == PingMode.practice && g.reason != null) return _reasons[g.reason]!;
    if (ph == Phase.point && g.pointWinner != null) return 'Point: ${who(g.pointWinner)}. ${_reasons[g.reason ?? Reason.missed]}';
    if (ph == Phase.setComplete) return 'Game to ${who(g.pointWinner)}';
    if (g.matchPoint != null && ph != Phase.matchComplete) return 'Match point: ${who(g.matchPoint)}';
    if (g.deuce && ph != Phase.matchComplete) return 'Deuce';
    return '';
  }

  void _again() {
    _game.restart();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final g = _game;
    final (n0, n1) = _names;
    final multi = widget.rules.bestOf > 1 && widget.mode != PingMode.practice;
    final practice = widget.mode == PingMode.practice;
    final h = Theme.of(context).textTheme;
    Widget hud(Player p) => ValueListenableBuilder<int>(
          valueListenable: _frame,
          builder: (_, __, ___) => Row(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(radius: 5, backgroundColor: p == 0 ? _p0 : _p1),
            const SizedBox(width: 6),
            Text(p == 0 ? n0 : n1, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (!practice) ...[
              const SizedBox(width: 8),
              Text('${g.score.points(p)}', key: Key('pp-score-$p'), style: h.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              if (multi) Text('  Games ${g.score.sets(p)}', key: Key('pp-sets-$p'), style: h.bodySmall),
              if (g.server == p) Text('  ● serving', key: Key('pp-serving-$p'), style: h.bodySmall),
            ],
          ]),
        );
    final finished = g.phase == Phase.matchComplete;
    return Scaffold(
      backgroundColor: const Color(0xFF0D1426),
      body: SafeArea(
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                IconButton(
                  key: const Key('pp-pause-button'),
                  tooltip: 'Pause',
                  color: Colors.white,
                  onPressed: g.phase == Phase.paused || finished ? null : g.pause,
                  icon: const Icon(Icons.pause_circle_outline),
                ),
                Flexible(
                  child: practice
                      ? ValueListenableBuilder<int>(
                          valueListenable: _frame,
                          builder: (_, __, ___) => Text('Rally ${g.rally} · Best ${g.stats.longestRally}', key: const Key('pp-rally')),
                        )
                      : FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, spacing: 16, children: [hud(0), hud(1)])),
                ),
                const SizedBox(width: 48),
              ]),
            ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: _w / _h,
                  child: LayoutBuilder(builder: (context, box) {
                    final size = Size(box.maxWidth, box.maxHeight);
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(fit: StackFit.expand, children: [
                        Semantics(
                          label: widget.mode == PingMode.local
                              ? 'Table. Player 1 drags in the lower half, player 2 in the upper half.'
                              : 'Table. Drag left and right to move your paddle.',
                          child: Listener(
                            key: const Key('pp-stage'),
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (e) => _down(e, size),
                            onPointerMove: (e) => _move(e, size),
                            onPointerUp: _up,
                            onPointerCancel: _up,
                            child: ExcludeSemantics(
                              child: ValueListenableBuilder<int>(
                                valueListenable: _frame,
                                builder: (_, __, ___) => CustomPaint(painter: _TablePainter(g, _clock, GameFeedback.instance.settings.value.table)),
                              ),
                            ),
                          ),
                        ),
                        IgnorePointer(
                          child: ValueListenableBuilder<int>(
                            valueListenable: _frame,
                            builder: (_, __, ___) => _hints(h),
                          ),
                        ),
                        if (g.phase == Phase.paused)
                          _overlay('pp-pause', [
                            Text('Paused', style: h.headlineSmall?.copyWith(fontWeight: FontWeight.bold, color: Colors.white)),
                            FilledButton(key: const Key('pp-resume'), onPressed: () {
                              g.resume();
                              setState(() {});
                            }, child: const Text('Resume')),
                            OutlinedButton(key: const Key('pp-restart'), onPressed: _again, child: const Text('Restart')),
                            OutlinedButton(key: const Key('pp-main-menu'), onPressed: widget.onMenu, child: const Text('Main menu')),
                          ]),
                        if (finished)
                          _overlay('pp-result', [
                            Text(
                              widget.mode == PingMode.ai ? (g.winner == 0 ? 'You win!' : 'You lose') : '${g.winner == 0 ? n0 : n1} wins!',
                              key: const Key('pp-winner'),
                              style: h.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: Colors.white),
                            ),
                            Text(
                              '${multi ? 'Games ${g.score.s0} - ${g.score.s1}, last game ' : ''}${g.score.p0} - ${g.score.p1}',
                              key: const Key('pp-final'),
                              style: h.titleMedium?.copyWith(color: Colors.white),
                            ),
                            Text(
                              'Longest rally ${g.stats.longestRally} · Perfect hits ${g.stats.players[0].perfect} / ${g.stats.players[1].perfect} · Smashes ${g.stats.players[0].smashes} / ${g.stats.players[1].smashes}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                            Text('Time ${g.stats.seconds ~/ 60}:${(g.stats.seconds.floor() % 60).toString().padLeft(2, '0')}', style: const TextStyle(color: Colors.white)),
                            FilledButton(key: const Key('pp-rematch'), onPressed: _again, child: const Text('Rematch')),
                            OutlinedButton(key: const Key('pp-main-menu'), onPressed: widget.onMenu, child: const Text('Main menu')),
                            OutlinedButton(onPressed: widget.onExit, child: const Text('Back to Break Room')),
                          ]),
                      ]),
                    );
                  }),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(
                widget.mode == PingMode.local
                    ? 'Player 1 slides in the lower half, player 2 in the upper half.'
                    : practice
                        ? 'No score. Keep the rally going.'
                        : 'Slide left and right. Hit with the middle for a perfect hit.',
                textAlign: TextAlign.center,
                style: h.bodySmall?.copyWith(color: Colors.white70),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _hints(TextTheme h) {
    final g = _game;
    final style = h.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w900);
    final banner = _banner;
    final children = <Widget>[];
    if (g.shownPhase == Phase.countdown && g.count > 0) {
      children.add(Align(alignment: const Alignment(0, 0), child: Text('${g.count}', key: const Key('pp-count'), style: style?.copyWith(fontSize: 64))));
    }
    if (g.serveWait != null && g.phase != Phase.paused) {
      children.add(Align(
        alignment: const Alignment(0, 0.35),
        child: Text(
          widget.mode == PingMode.local ? 'Player ${g.serveWait! + 1}: tap to serve' : 'Tap to serve',
          key: const Key('pp-serve-hint'),
          style: style,
        ),
      ));
    }
    if (banner.isNotEmpty) {
      children.add(Align(
        alignment: const Alignment(0, -0.5),
        child: Semantics(liveRegion: true, child: Text(banner, key: const Key('pp-banner'), textAlign: TextAlign.center, style: style)),
      ));
    }
    if (widget.mode == PingMode.local && g.shownPhase == Phase.countdown) {
      children.add(const Align(
        alignment: Alignment(0, 0.8),
        child: Text('Each player: slide your thumb in your half', style: TextStyle(color: Colors.white)),
      ));
    }
    return Stack(children: children);
  }

  Widget _overlay(String key, List<Widget> children) => Container(
        key: Key(key),
        color: Colors.black54,
        padding: const EdgeInsets.all(16),
        child: Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: children))),
      );
}

class _TablePainter extends CustomPainter {
  _TablePainter(this.g, this.clock, this.table);
  final PingGame g;
  final double clock;
  final TableColour table;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _w, size.height / _h);
    final p = Paint();
    p.color = const Color(0xFF0D1426);
    canvas.drawRect(const Rect.fromLTWH(0, 0, _w, _h), p);
    final a = _project(0, 0), c = _project(tableW, tableL), mid = _project(0, tableMidY);
    p.color = switch (table) { TableColour.blue => const Color(0xFF1B3A8A), TableColour.green => const Color(0xFF1B6B3A), TableColour.red => const Color(0xFF8A1B2B) };
    canvas.drawRect(Rect.fromPoints(a, Offset(c.dx, mid.dy)), p);
    p.color = switch (table) { TableColour.blue => const Color(0xFF1F43A0), TableColour.green => const Color(0xFF1F7A44), TableColour.red => const Color(0xFF9E2236) };
    canvas.drawRect(Rect.fromPoints(Offset(a.dx, mid.dy), c), p);
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRect(Rect.fromPoints(a, c), line);
    line.strokeWidth = 2;
    canvas.drawLine(mid, _project(tableW, tableMidY), line);
    line.strokeWidth = 1;
    line.color = const Color(0x66FFFFFF);
    canvas.drawLine(_project(tableW / 2, 0), _project(tableW / 2, tableL), line);

    final mk = g.marker;
    if (mk != null) {
      final o = _project(mk.x, mk.y);
      final ring = Paint()
        ..color = const Color(0xCCFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawCircle(o, 12, ring);
    }

    // The bats: a blade and a handle, tilted toward the table.
    for (final i in [0, 1]) {
      final pad = g.world.paddles[i];
      final by = batY(i, pad);
      final o = _project(pad.x, by);
      p.color = i == 0 ? _p0 : _p1;
      final w = padHalfW * _k;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: w * 2, height: 16), const Radius.circular(8)), p);
      p.color = const Color(0xFFB07A3F);
      final hy = i == 0 ? 8.0 : -8.0 - 14;
      canvas.drawRect(Rect.fromLTWH(o.dx - 4, o.dy + hy, 8, 14), p);
    }

    if (g.ballVisible) {
      final b = g.world.ball;
      final shadow = _project(b.x, b.y);
      p.color = const Color(0x55000000);
      canvas.drawCircle(shadow.translate(3, 3), 8.8, p);
      final at = _project(b.x, b.y, b.z);
      p.color = const Color(0xFFFFD23F);
      canvas.drawCircle(at, 8.8, p);
    }
  }

  @override
  bool shouldRepaint(covariant _TablePainter old) => true;
}

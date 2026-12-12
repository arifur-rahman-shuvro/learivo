import 'dart:math' as m;

import 'game_settings.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../domain/games/cricket.dart' as c;

/// Mini cricket: one tap to swing. The rules, timing, shots and fielding are a port of the web game
/// (compared with it in tests); the ground is drawn fresh here. Best scores stay on this phone.
class CricketScreen extends ConsumerStatefulWidget {
  const CricketScreen({super.key, this.random});
  final c.Rnd? random;
  @override
  ConsumerState<CricketScreen> createState() => _CricketScreenState();
}

class _CricketScreenState extends ConsumerState<CricketScreen> {
  c.ModeId _mode = c.ModeId.quick;
  c.Difficulty _diff = c.Difficulty.medium;
  bool _playing = false;
  int _matchId = 0;
  int _best = 0;

  String _key(c.ModeId m, c.Difficulty d) => 'cricket-${m.name}-${d.name}';

  @override
  void initState() {
    super.initState();
    _loadBest();
  }

  Future<void> _loadBest() async {
    final b = await ref.read(brainRepositoryProvider).best(_key(_mode, _diff));
    if (mounted) setState(() => _best = b.score);
  }

  @override
  Widget build(BuildContext context) {
    if (_playing) {
      return _Match(
        key: ValueKey(_matchId),
        mode: _mode,
        difficulty: _diff,
        random: widget.random,
        saveKey: _key(_mode, _diff),
        onAgain: () => setState(() => _matchId++),
        onMenu: () {
          setState(() => _playing = false);
          _loadBest();
        },
        onExit: () => Navigator.of(context).maybePop(),
      );
    }
    final h = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Mini cricket')),
      body: SingleChildScrollView(
        key: const Key('cr-menu'),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('One tap. Time it right. Hit it big.', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Text('Game mode', style: h.titleSmall),
          for (final mo in c.ModeId.values)
            Card(
              color: _mode == mo ? Theme.of(context).colorScheme.primaryContainer : null,
              child: ListTile(
                key: Key('cr-mode-${mo.name}'),
                title: Text(c.modes[mo]!.label),
                subtitle: Text(c.modes[mo]!.blurb),
                trailing: _mode == mo ? const Icon(Icons.check_circle) : null,
                onTap: () {
                  setState(() => _mode = mo);
                  _loadBest();
                },
              ),
            ),
          const SizedBox(height: 12),
          Text('Difficulty', style: h.titleSmall),
          Wrap(spacing: 8, children: [
            for (final d in c.Difficulty.values)
              ChoiceChip(
                key: Key('cr-diff-${d.name}'),
                label: Text(c.difficulties[d]!.label),
                selected: _diff == d,
                onSelected: (_) {
                  setState(() => _diff = d);
                  _loadBest();
                },
              ),
          ]),
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(c.difficulties[_diff]!.blurb, style: h.bodySmall)),
          const SizedBox(height: 12),
          Text(_best > 0 ? 'Your best here: $_best' : 'No best score yet', key: const Key('cr-best'), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(key: const Key('cr-play'), onPressed: () => setState(() => _playing = true), child: const Text('Play')),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('cr-help'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('How to play'),
                content: const SingleChildScrollView(
                  child: Text(
                    '• The bowler runs in and bowls by himself. Tap anywhere on the pitch as the ball reaches the dashed ring.\n'
                    '• The closer your timing, the stronger the shot: PERFECT, GOOD, AVERAGE or POOR.\n'
                    '• Dead on the ring goes high and straight for six. A little early is driven along the ground to the left; a little late is lofted to the right.\n'
                    '• Tap to the left or right of the screen to aim the ball a little that way.\n'
                    '• Fielders chase the ball. A high shot that lands near a fielder can be caught. Runs depend on where the ball goes and who stops it.\n'
                    '• Miss the ball and you can be bowled. Do not swing at all and you are bowled.',
                  ),
                ),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
              ),
            ),
            child: const Text('How to play'),
          ),
        ]),
      ),
    );
  }
}

class _Match extends ConsumerStatefulWidget {
  const _Match({super.key, required this.mode, required this.difficulty, required this.saveKey, required this.onAgain, required this.onMenu, required this.onExit, this.random});
  final c.ModeId mode;
  final c.Difficulty difficulty;
  final String saveKey;
  final c.Rnd? random;
  final VoidCallback onAgain, onMenu, onExit;
  @override
  ConsumerState<_Match> createState() => _MatchState();
}

class _MatchState extends ConsumerState<_Match> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker = createTicker(_onTick);
  final _frame = ValueNotifier<int>(0);
  double _ms = 0;
  late final c.CricketEngine _eng = c.CricketEngine(
    mode: widget.mode,
    difficulty: widget.difficulty,
    now: () => _ms,
    rnd: widget.random ?? m.Random().nextDouble,
  );
  int _version = -1;
  bool _saved = false, _newBest = false;
  int _bestNow = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _eng.start();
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
    if (state != AppLifecycleState.resumed) _eng.pause();
  }

  void _onTick(Duration elapsed) {
    _ms = elapsed.inMicroseconds / 1000;
    _eng.update();
    _frame.value++;
    if (_eng.version != _version) {
      _version = _eng.version;
      GameFeedback.instance.point();
      setState(() {});
      if (_eng.phase == c.Phase.over && !_saved) {
        _saved = true;
        _save();
      }
    }
  }

  Future<void> _save() async {
    final r = await ref.read(brainRepositoryProvider).saveRound(widget.saveKey, _eng.tally.runs);
    if (!mounted) return;
    setState(() {
      _newBest = r.record;
      _bestNow = r.best.score;
    });
  }

  void _tap(PointerDownEvent e, double width) {
    final aim = width > 0 ? (e.localPosition.dx / width - 0.5) * 2 : 0.0;
    GameFeedback.instance.tap();
    _eng.swing(aim);
  }

  @override
  Widget build(BuildContext context) {
    final e = _eng;
    final t = e.tally;
    final mo = c.modes[widget.mode]!;
    final h = Theme.of(context).textTheme;
    if (e.phase == c.Phase.over) {
      return Scaffold(
        appBar: AppBar(title: const Text('Innings over')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
              Text('${t.runs} runs', key: const Key('cr-final'), style: h.displaySmall?.copyWith(fontWeight: FontWeight.bold)),
              Text(e.target != null ? c.chaseVerdict(t, e.target!) : c.verdict(t.runs, widget.mode), key: const Key('cr-verdict'), style: h.titleMedium, textAlign: TextAlign.center),
              Text('${t.balls} balls, ${t.wickets} ${t.wickets == 1 ? 'wicket' : 'wickets'} lost'),
              Text(
                '${_newBest ? 'New best score!' : 'Best: ${m.max(_bestNow, t.runs)}'} (${mo.label}, ${c.difficulties[widget.difficulty]!.label})',
                key: const Key('cr-best-final'),
                textAlign: TextAlign.center,
              ),
              FilledButton(key: const Key('cr-again'), onPressed: widget.onAgain, child: const Text('Play again')),
              OutlinedButton(key: const Key('cr-home'), onPressed: widget.onMenu, child: const Text('Home')),
              OutlinedButton(onPressed: widget.onExit, child: const Text('Back to Break Room')),
            ]),
          ),
        ),
      );
    }
    final o = e.outcome;
    final showFeedback = o != null && (e.phase == c.Phase.play || e.phase == c.Phase.result || e.phase == c.Phase.swung);
    final status = switch (e.phase) {
      c.Phase.ready => 'Get ready…',
      c.Phase.bowling => 'Swing now!',
      c.Phase.result when o != null => c.describe(o),
      c.Phase.paused => 'Paused',
      _ => '',
    };
    final off = e.offsetMs;
    final detail = o != null && off != null && o.timing != c.Timing.miss ? '${off.abs().round()} ms ${off < 0 ? 'early' : 'late'}' : '';
    final last = t.results.length > 6 ? t.results.sublist(t.results.length - 6) : t.results;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${t.runs}/${t.wickets}', key: const Key('cr-score'), style: h.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                    Text(mo.label, style: h.bodySmall),
                  ]),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(children: [
                      Text(mo.balls.isInfinite ? 'Balls ${t.balls}' : '${t.balls}/${mo.balls.toInt()} balls', key: const Key('cr-balls'), style: h.titleSmall),
                      Text(
                        e.target != null ? 'Target ${e.target}, need ${m.max(0, e.target! - t.runs)}' : '${c.overs(t.balls)} ov',
                        key: const Key('cr-need'),
                        style: h.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                      Wrap(
                        spacing: 4,
                        children: [
                          for (final r in last)
                            Text(
                              r.out ? 'W' : (r.runs == 0 ? '•' : '${r.runs}'),
                              style: TextStyle(fontWeight: FontWeight.bold, color: r.out ? Colors.red : (r.runs >= 4 ? Colors.green : null)),
                            ),
                        ],
                      ),
                    ]),
                  ),
                  IconButton(key: const Key('cr-pause-button'), tooltip: 'Pause', onPressed: e.phase == c.Phase.paused ? null : e.pause, icon: const Icon(Icons.pause_circle_outline)),
                ]),
              ),
            ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 360 / 560,
                  child: LayoutBuilder(builder: (context, box) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(fit: StackFit.expand, children: [
                        Semantics(
                          button: true,
                          label: 'Swing the bat. Tap anywhere on the pitch as the ball reaches the ring.',
                          child: Listener(
                            key: const Key('cr-stage'),
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (ev) => _tap(ev, box.maxWidth),
                            child: ExcludeSemantics(
                              child: ValueListenableBuilder<int>(
                                valueListenable: _frame,
                                builder: (_, __, ___) => CustomPaint(painter: _GroundPainter(e.view(), _ms)),
                              ),
                            ),
                          ),
                        ),
                        if (showFeedback)
                          IgnorePointer(
                            child: Align(
                              alignment: const Alignment(0, -0.5),
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                Text(c.timingWord[o.timing]!, key: const Key('cr-word'), style: h.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w900)),
                                if (detail.isNotEmpty) Text(detail, key: const Key('cr-detail'), style: const TextStyle(color: Colors.white)),
                                if (e.phase == c.Phase.result)
                                  Text(o.out ? 'OUT! ${o.label}' : o.label, key: const Key('cr-label'), style: h.titleLarge?.copyWith(color: o.out ? Colors.redAccent : Colors.amber, fontWeight: FontWeight.w900)),
                              ]),
                            ),
                          ),
                        if (e.phase == c.Phase.paused)
                          Container(
                            key: const Key('cr-pause'),
                            color: Colors.black54,
                            child: Center(
                              child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
                                Text('Paused', style: h.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
                                FilledButton(key: const Key('cr-resume'), onPressed: () {
                                  e.resume();
                                  setState(() {});
                                }, child: const Text('Resume')),
                                OutlinedButton(key: const Key('cr-restart'), onPressed: widget.onAgain, child: const Text('Restart')),
                                OutlinedButton(key: const Key('cr-home'), onPressed: widget.onMenu, child: const Text('Home')),
                              ]),
                            ),
                          ),
                      ]),
                    );
                  }),
                ),
              ),
            ),
            Semantics(liveRegion: true, child: Text(status, key: const Key('cr-status'), style: h.titleMedium?.copyWith(fontWeight: FontWeight.w600), textAlign: TextAlign.center)),
            Text('Tap as the ball reaches the ring. Tap left or right to aim.', style: h.bodySmall),
          ]),
        ),
      ),
    );
  }
}

const double _cx = 180, _cy = 300, _r = 170;
double _x(double v) => _cx + v * _r;
double _y(double v) => _cy + v * _r;

double _smooth(double t) => t * t * (3 - 2 * t);
double _zoom(c.CricketView v) {
  final k = v.phase == c.Phase.bowling || v.phase == c.Phase.swung
      ? 1.0
      : v.phase == c.Phase.ready
          ? _smooth(m.min(1.0, v.sinceReady / 450))
          : v.phase == c.Phase.play
              ? 1 - _smooth(m.min(1.0, v.sincePlay / 450))
              : 0.0;
  return 1 + 0.9 * k;
}

class _GroundPainter extends CustomPainter {
  _GroundPainter(this.v, this.clock);
  final c.CricketView v;
  final double clock;

  void _person(Canvas canvas, double x, double y, Color body, double r) {
    final p = Paint();
    p.color = const Color(0x38000000);
    canvas.drawOval(Rect.fromCenter(center: Offset(_x(x) + 1.5, _y(y) + 3), width: r * 2.2, height: r * 1.2), p);
    p.color = body;
    canvas.drawCircle(Offset(_x(x), _y(y)), r, p);
    p.color = const Color(0xFFF1C7A0);
    canvas.drawCircle(Offset(_x(x), _y(y) - r * 0.55), r * 0.5, p);
  }

  void _stumps(Canvas canvas, double x, double y, double down) {
    final p = Paint()
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = down > 0 ? const Color(0xFFFFCF5C) : const Color(0xFFF8F3E6);
    for (var i = -1; i <= 1; i++) {
      final fly = down * (6 + 6);
      final ang = down * (i * 0.9 + 0.3);
      final bx = _x(x) + i * 4 + i * fly * 0.6;
      final by = _y(y) + down * 3;
      canvas.drawLine(Offset(bx, by), Offset(bx + m.sin(ang) * 9, by - m.cos(ang) * 9), p);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 360, size.height / 560);
    canvas.save();
    final z = _zoom(v);
    final k = (z - 1) / 0.9;
    final fx = _cx + (_x(0) - _cx) * k;
    final fy = _cy + (_y(-0.02) - _cy) * k;
    canvas.translate(180, 280);
    canvas.scale(z);
    canvas.translate(-fx, -fy);
    final p = Paint();
    p.color = const Color(0xFF1C2540);
    canvas.drawRect(const Rect.fromLTWH(-360, -560, 1080, 1680), p);
    // The grass in mown rings, then the rope.
    for (var i = 5; i >= 1; i--) {
      p.color = i.isEven ? const Color(0xFF2E7D32) : const Color(0xFF388E3C);
      canvas.drawCircle(const Offset(_cx, _cy), _r * i / 5, p);
    }
    final rope = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawCircle(const Offset(_cx, _cy), _r, rope);
    // Pitch and stumps.
    p.color = const Color(0xFFD9B673);
    canvas.drawRect(Rect.fromLTWH(_x(-0.07), _y(-0.52), _r * 0.14, _r * 1.0), p);
    final crease = Paint()
      ..color = const Color(0xCCFFFFFF)
      ..strokeWidth = 1.5;
    for (final yy in [-0.44, 0.3]) {
      canvas.drawLine(Offset(_x(-0.09), _y(yy)), Offset(_x(0.09), _y(yy)), crease);
    }
    _stumps(canvas, 0, -0.5, 0);
    _stumps(canvas, 0, 0.4, v.stumpsDown);
    // The timing ring where the ball meets the bat.
    final coming = v.phase == c.Phase.bowling || v.phase == c.Phase.swung;
    final ring = Paint()
      ..color = coming ? const Color(0xF2FFFFFF) : const Color(0x66FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final double rr = 13 + (coming ? m.sin(clock * 0.012) * 1.5 : 0.0);
    for (var a = 0.0; a < 6.28; a += 0.9) {
      canvas.drawArc(Rect.fromCircle(center: Offset(_x(c.batsman.x), _y(c.batsman.y)), radius: rr), a, 0.5, false, ring);
    }
    _person(canvas, 0, 0.5, const Color(0xFF8A5CF6), 6.5);
    for (final f in v.fielders) {
      _person(canvas, f.x, f.y, const Color(0xFFFFD23F), 6.5);
    }
    _person(canvas, v.bowler.x, v.bowler.y, const Color(0xFFE24A3B), 7);
    if (!v.released) {
      p.color = const Color(0xFFD62828);
      canvas.drawCircle(Offset(_x(v.bowler.x) + 5, _y(v.bowler.y) - 3), 2.6, p);
    }
    // The batter and the bat.
    final bx = c.batsman.x - 0.11, by = c.batsman.y + 0.04;
    _person(canvas, bx, by, const Color(0xFF2F6FE4), 8);
    final ang = -2.4 + v.swing * 2.8;
    final hx = _x(bx) + 5, hy = _y(by) - 2;
    final bat = Paint()
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF8A5A2B)
      ..strokeWidth = 3;
    canvas.drawLine(Offset(hx, hy), Offset(hx + m.cos(ang) * 11, hy + m.sin(ang) * 11), bat);
    bat
      ..color = const Color(0xFFE8C27A)
      ..strokeWidth = 6;
    canvas.drawLine(Offset(hx + m.cos(ang) * 11, hy + m.sin(ang) * 11), Offset(hx + m.cos(ang) * 29, hy + m.sin(ang) * 29), bat);
    // The ball.
    final b = v.ball;
    if (b.visible) {
      final bxp = _x(b.x), gy = _y(b.y);
      final size = 4.2 + 2.2 * ((b.y + 0.42) / 0.68).clamp(0.0, 1.0) + b.h * 3;
      p.color = const Color(0x4D000000);
      canvas.drawOval(Rect.fromCenter(center: Offset(bxp, gy + 2), width: size * 2 * (1 - b.h * 0.3), height: size), p);
      p.color = const Color(0xFFD62828);
      canvas.drawCircle(Offset(bxp, gy - b.h * 42), size, p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GroundPainter old) => true;
}

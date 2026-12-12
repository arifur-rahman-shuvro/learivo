import 'dart:math';

import 'game_settings.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../domain/games/racing.dart';

/// Mini racing: drag to steer across four lanes, hold Nitro to go faster, three crashes end the run.
/// The best score is kept on this phone only.
class RacingScreen extends ConsumerStatefulWidget {
  const RacingScreen({super.key, this.random});
  final double Function()? random;
  @override
  ConsumerState<RacingScreen> createState() => _RacingScreenState();
}

enum _Phase { ready, run, paused, over }

const _tints = [Color(0xFFE9524A), Color(0xFFF2B134), Color(0xFF4AA3E9), Color(0xFF9B6AE6)];

class _RacingScreenState extends ConsumerState<RacingScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late Race _race = Race(widget.random);
  late final Ticker _ticker = createTicker(_onTick);
  _Phase _phase = _Phase.ready;
  Duration _last = Duration.zero;
  double _clock = 0;
  String _flash = '';
  double _flashLeft = 0;
  int _bestScore = 0, _runs = 0;
  bool _record = false;
  double _stageWidth = 360;
  final _frame = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(brainRepositoryProvider).best('racing').then((b) {
      if (mounted) setState(() {
            _bestScore = b.score;
            _runs = b.plays;
          });
    });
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
    if (state != AppLifecycleState.resumed) _pause();
  }

  void _begin() {
    _race = Race(widget.random);
    _clock = 0;
    _flash = '';
    _record = false;
    _go();
  }

  void _go() {
    _last = Duration.zero;
    _ticker.stop();
    setState(() => _phase = _Phase.run);
    _ticker.start();
  }

  void _pause() {
    if (_phase != _Phase.run) return;
    _ticker.stop();
    _race.setNitro(false);
    setState(() => _phase = _Phase.paused);
  }

  void _onTick(Duration elapsed) {
    final dt = _last == Duration.zero ? 0.0 : min(0.1, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    _clock += dt;
    for (final e in _race.advance(dt)) {
      switch (e.type) {
        case RaceEventType.crash:
          GameFeedback.instance.bad();
          _flash = e.livesLeft > 0 ? 'Crash!' : '';
          _flashLeft = 0.9;
        case RaceEventType.near:
          GameFeedback.instance.tap();
          _flash = 'Close call +$nearBonus';
          _flashLeft = 0.9;
        case RaceEventType.bolt:
          GameFeedback.instance.point();
          _flash = 'Nitro!';
          _flashLeft = 0.9;
        case RaceEventType.over:
          break;
      }
    }
    if (_flashLeft > 0) {
      _flashLeft -= dt;
      if (_flashLeft <= 0) {
        _flash = '';
        setState(() {});
      }
    }
    if (_race.over) {
      _ticker.stop();
      setState(() => _phase = _Phase.over);
      _save();
      return;
    }
    _frame.value++;
  }

  Future<void> _save() async {
    final r = await ref.read(brainRepositoryProvider).saveRound('racing', _race.score);
    if (!mounted) return;
    setState(() {
      _bestScore = r.best.score;
      _runs = r.best.plays;
      _record = r.record;
    });
  }

  // The painted road is 300 of 360 wide, centred.
  void _steerTo(double dx) {
    final px = dx / _stageWidth * 360;
    _race.steer((px - 30) / (300 / lanes));
  }

  @override
  Widget build(BuildContext context) {
    final h = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Mini racing')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            ValueListenableBuilder<int>(
              valueListenable: _frame,
              builder: (_, __, ___) => Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Score ${_race.score}', key: const Key('rc-score')))),
                    Semantics(
                      label: '${_race.lives} lives left',
                      child: ExcludeSemantics(
                        child: Text([for (var i = 0; i < runLives; i++) i < _race.lives ? '♥' : '♡'].join(' '), key: const Key('rc-lives')),
                      ),
                    ),
                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Best ${max(_bestScore, _race.score)}', key: const Key('rc-best')))),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 0.5,
                  child: LayoutBuilder(builder: (context, box) {
                    _stageWidth = box.maxWidth;
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(fit: StackFit.expand, children: [
                        Semantics(
                          label: 'Road. Drag left and right to steer.',
                          child: GestureDetector(
                            key: const Key('rc-stage'),
                            behavior: HitTestBehavior.opaque,
                            onPanDown: (d) => _phase == _Phase.run ? _steerTo(d.localPosition.dx) : null,
                            onPanUpdate: (d) => _phase == _Phase.run ? _steerTo(d.localPosition.dx) : null,
                            child: ExcludeSemantics(
                              child: ValueListenableBuilder<int>(
                                valueListenable: _frame,
                                builder: (_, __, ___) => CustomPaint(painter: _RoadPainter(_race, _clock)),
                              ),
                            ),
                          ),
                        ),
                        if (_phase == _Phase.run && _flash.isNotEmpty)
                          Align(
                            alignment: const Alignment(0, -0.6),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(_flash, key: const Key('rc-flash'), style: h.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w900)),
                            ),
                          ),
                        if (_phase == _Phase.run)
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 8,
                            child: ExcludeSemantics(
                              child: ValueListenableBuilder<int>(
                                valueListenable: _frame,
                                builder: (_, __, ___) => LinearProgressIndicator(value: _race.nitro, minHeight: 6, color: const Color(0xFF35D0FF)),
                              ),
                            ),
                          ),
                        if (_phase == _Phase.ready) _overlay('rc-intro', [
                          Text('Mini racing', style: h.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: Colors.white)),
                          const Text(
                            'Drag your finger left and right to steer across 4 lanes. Hold Nitro to go faster and use up the blue bar; pick up bolts and pass cars closely to refill it. Three crashes end the run.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white),
                          ),
                          FilledButton(key: const Key('rc-start'), onPressed: _begin, child: const Text('Start')),
                        ]),
                        if (_phase == _Phase.paused) _overlay('rc-pause', [
                          Text('Paused', style: h.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: Colors.white)),
                          FilledButton(key: const Key('rc-resume'), onPressed: _go, child: const Text('Resume')),
                          OutlinedButton(key: const Key('rc-restart'), onPressed: _begin, child: const Text('Restart')),
                        ]),
                        if (_phase == _Phase.over) _overlay('rc-result', [
                          Text(_record ? 'New best!' : 'Run over', style: h.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: Colors.white)),
                          Text('Score ${_race.score}', key: const Key('rc-final'), style: h.titleMedium?.copyWith(color: Colors.white)),
                          Text('Best $_bestScore · Runs $_runs', key: const Key('rc-stats'), style: const TextStyle(color: Colors.white)),
                          FilledButton(key: const Key('rc-again'), onPressed: _begin, child: const Text('Race again')),
                          OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Back to Break Room')),
                        ]),
                      ]),
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton(key: const Key('rc-pause-button'), onPressed: _phase == _Phase.run ? _pause : null, child: const Text('Pause')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Listener(
                  onPointerDown: (_) => _phase == _Phase.run ? _race.setNitro(true) : null,
                  onPointerUp: (_) => _race.setNitro(false),
                  onPointerCancel: (_) => _race.setNitro(false),
                  child: Semantics(
                    button: true,
                    label: 'Nitro, hold to boost',
                    child: ExcludeSemantics(
                      child: FilledButton(key: const Key('rc-nitro'), onPressed: _phase == _Phase.run ? () {} : null, child: const Text('Nitro')),
                    ),
                  ),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _overlay(String key, List<Widget> children) => Container(
        key: Key(key),
        color: Colors.black54,
        padding: const EdgeInsets.all(16),
        child: Center(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: children),
          ),
        ),
      );
}

/// Draws one frame. The canvas is scaled from the web's 360 x 720 drawing.
class _RoadPainter extends CustomPainter {
  _RoadPainter(this.race, this.clock);
  final Race race;
  final double clock;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 360, sy = size.height / 720;
    canvas.scale(sx, sy);
    const w = 360.0, hh = 720.0, roadPx = 300.0, left = (w - roadPx) / 2;
    const unitX = roadPx / lanes, unitY = hh / (roadAhead + roadBehind);
    double toX(double x) => left + x * unitX;
    double toY(double y) => (roadAhead - y) * unitY;
    final p = Paint();
    p.color = const Color(0xFF1F3B2A);
    canvas.drawRect(const Rect.fromLTWH(0, 0, w, hh), p);
    p.color = const Color(0xFF2B2F3A);
    canvas.drawRect(const Rect.fromLTWH(left, 0, roadPx, hh), p);
    p.color = const Color(0xFFE8E8EE);
    canvas.drawRect(const Rect.fromLTWH(left - 4, 0, 4, hh), p);
    canvas.drawRect(const Rect.fromLTWH(left + roadPx, 0, 4, hh), p);
    p.color = const Color(0x8CFFFFFF);
    const period = 1.6;
    final off = (race.distance % period) * unitY;
    for (var l = 1; l < lanes; l++) {
      for (var y = -period * unitY; y < hh; y += period * unitY) {
        canvas.drawRect(Rect.fromLTWH(left + l * unitX - 2, y + off, 4, unitY * 0.8), p);
      }
    }
    for (final b in race.bolts) {
      final x = toX(b.x), y = toY(b.y);
      p.color = const Color(0xFF35D0FF);
      canvas.drawCircle(Offset(x, y), 15, p);
      p.color = const Color(0xFF0B1B2B);
      final path = Path()
        ..moveTo(x + 3, y - 10)
        ..lineTo(x - 7, y + 2)
        ..lineTo(x - 1, y + 2)
        ..lineTo(x - 4, y + 11)
        ..lineTo(x + 7, y - 2)
        ..lineTo(x + 1, y - 2)
        ..close();
      canvas.drawPath(path, p);
    }
    void car(double x, double y, Color body, double alpha) {
      const cw = 0.62 * unitX, cl = 1.0 * unitY;
      canvas.save();
      canvas.translate(x, y);
      RRect r(double l, double t, double ww, double h, double rad) => RRect.fromRectAndRadius(Rect.fromLTWH(l, t, ww, h), Radius.circular(rad));
      p.color = Color.fromRGBO(0, 0, 0, .35 * alpha);
      canvas.drawRRect(r(-cw / 2 + 3, -cl / 2 + 4, cw, cl, 8), p);
      p.color = body.withValues(alpha: alpha);
      canvas.drawRRect(r(-cw / 2, -cl / 2, cw, cl, 8), p);
      p.color = Color.fromRGBO(20, 28, 46, .85 * alpha);
      canvas.drawRRect(r(-cw / 2 + 5, -cl / 2 + 12, cw - 10, cl * 0.2, 4), p);
      canvas.drawRRect(r(-cw / 2 + 6, cl / 2 - 16, cw - 12, cl * 0.13, 3), p);
      p.color = Color.fromRGBO(255, 255, 255, .18 * alpha);
      canvas.drawRRect(r(-cw / 2 + 6, -cl * 0.08, cw - 12, cl * 0.22, 4), p);
      canvas.restore();
    }

    for (final k in race.cars) {
      car(toX(k.x), toY(k.y), _tints[k.tint % _tints.length], 1);
    }
    final px = toX(race.x), py = toY(0);
    if (race.boosting) {
      p.color = (clock * 30).floor().isOdd ? const Color(0xFFFFB347) : const Color(0xFFFF6B3D);
      final flame = Path()
        ..moveTo(px - 9, py + 30)
        ..lineTo(px, py + 62 + ((clock * 40).floor() % 3) * 4)
        ..lineTo(px + 9, py + 30)
        ..close();
      canvas.drawPath(flame, p);
    }
    final blink = race.invulnerable && (clock * 10).floor().isEven;
    car(px, py, const Color(0xFF2EC4B6), blink ? 0.35 : 1);
  }

  @override
  bool shouldRepaint(covariant _RoadPainter old) => true;
}

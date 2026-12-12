import 'dart:math';

import 'game_settings.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/games/penalty.dart';

/// Penalty shootout: five kicks each. Tap a spot in the goal to shoot (pick the power first), then
/// tap where to dive to save the bot's kicks. Scores are not saved.
class PenaltyScreen extends StatefulWidget {
  const PenaltyScreen({super.key, this.random});
  final Random? random;
  @override
  State<PenaltyScreen> createState() => _PenaltyScreenState();
}

// Where a zone sits on the pitch, in percent of its width and height.
double _zoneX(Zone z) => const [22.0, 50.0, 78.0][z.col];
double _zoneY(Zone z) => const [18.5, 43.5][z.row];

class _PenaltyScreenState extends State<PenaltyScreen> {
  late final Random _rnd = widget.random ?? Random();
  final List<Kick> _kicks = [];
  Kick? _shown; // the kick being shown, until Next is pressed
  int _power = 2;

  static const _powers = [(1, 'Soft'), (2, 'Medium'), (3, 'Hard')];

  MatchState get _m => matchState(_kicks);

  void _play(Zone zone) {
    final m = _m;
    if (_shown != null || m.over || m.next == null) return;
    final Kick kick;
    if (m.next == Side.you) {
      final dive = botDive(_rnd.nextDouble);
      kick = Kick(shooter: Side.you, aim: zone, power: _power, dive: dive, outcome: resolveKick(zone, _power, dive, _rnd.nextDouble));
    } else {
      final s = botShot(_rnd.nextDouble);
      kick = Kick(shooter: Side.bot, aim: s.aim, power: s.power, dive: zone, outcome: resolveKick(s.aim, s.power, zone, _rnd.nextDouble));
    }
    if (kick.outcome == Outcome.goal) {
      GameFeedback.instance.point();
    } else {
      GameFeedback.instance.bad();
    }
    setState(() {
      _kicks.add(kick);
      _shown = kick;
    });
  }

  void _restart() => setState(() {
        _kicks.clear();
        _shown = null;
      });

  static String _say(Kick k) {
    if (k.shooter == Side.you) {
      return switch (k.outcome) {
        Outcome.goal => 'Goal!',
        Outcome.saved => 'Saved by the keeper',
        Outcome.miss => 'Missed, it flew wide or over',
      };
    }
    return switch (k.outcome) {
      Outcome.goal => 'The bot scores',
      Outcome.saved => 'You saved it!',
      Outcome.miss => 'The bot missed',
    };
  }

  // A miss goes wide of the post, or over the bar from the middle.
  static (double, double) _ballTarget(Kick k) {
    if (k.outcome != Outcome.miss) return (_zoneX(k.aim), _zoneY(k.aim));
    if (k.aim.col == 0) return (3, _zoneY(k.aim));
    if (k.aim.col == 2) return (97, _zoneY(k.aim));
    return (50, -6);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final m = _m;
    final shown = _shown;
    final finished = m.over && shown == null;
    final shooting = shown?.shooter ?? m.next;
    final target = shown == null ? (50.0, 88.0) : _ballTarget(shown);
    final keeper = shown == null ? (50.0, 56.0) : (_zoneX(shown.dive), _zoneY(shown.dive) + 12);
    return Scaffold(
      appBar: AppBar(title: const Text('Penalty shootout')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text("Five kicks each. Shoot, then dive to save the bot's kicks."),
        const SizedBox(height: 12),
        _Scoreboard(kicks: _kicks, you: m.you, bot: m.bot, suddenDeath: m.suddenDeath && !m.over),
        const SizedBox(height: 12),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: LayoutBuilder(builder: (context, c) {
                final w = c.maxWidth, h = c.maxHeight;
                Widget at(double x, double y, double size, Widget child, {int ms = 450}) => AnimatedPositioned(
                      duration: Duration(milliseconds: ms),
                      curve: Curves.easeOut,
                      left: w * x / 100 - size / 2,
                      top: h * y / 100 - size / 2,
                      width: size,
                      height: size,
                      child: ExcludeSemantics(child: child),
                    );
                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(children: [
                    Positioned.fill(child: ColoredBox(color: Colors.green.shade700)),
                    // The goal: six tappable zones.
                    Positioned(
                      left: w * 0.06,
                      right: w * 0.06,
                      top: h * 0.04,
                      height: h * 0.5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 4), color: Colors.white24),
                        child: Column(children: [
                          for (var row = 0; row < 2; row++)
                            Expanded(
                              child: Row(children: [
                                for (var col = 0; col < 3; col++)
                                  Expanded(
                                    child: Semantics(
                                      button: true,
                                      enabled: shown == null && !m.over,
                                      label: '${shooting == Side.bot ? 'Dive' : 'Shoot'} ${zoneName(Zone(col, row))}',
                                      excludeSemantics: true,
                                      child: InkWell(
                                        key: Key('pen-zone-$col-$row'),
                                        onTap: () => _play(Zone(col, row)),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(border: Border.all(color: Colors.white38)),
                                          child: const SizedBox.expand(),
                                        ),
                                      ),
                                    ),
                                  ),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                    // Penalty spot.
                    Positioned(left: w * 0.5 - 4, top: h * 0.88 - 4, width: 8, height: 8, child: const DecoratedBox(decoration: BoxDecoration(color: Colors.white70, shape: BoxShape.circle))),
                    at(keeper.$1, keeper.$2, 36, const DecoratedBox(decoration: BoxDecoration(color: Colors.orange, shape: BoxShape.circle), child: Icon(Icons.sports_handball, size: 22, color: Colors.white))),
                    at(target.$1, target.$2, 22, const DecoratedBox(decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.fromBorderSide(BorderSide(width: 2)))), ms: 350),
                  ]),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (shown != null) ...[
          Text(_say(shown), key: const Key('pen-status'), textAlign: TextAlign.center, style: text.titleLarge),
          const SizedBox(height: 8),
          Center(child: FilledButton(key: const Key('pen-next'), onPressed: () => setState(() => _shown = null), child: Text(m.over ? 'See result' : 'Next kick'))),
        ] else if (finished) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Text(
                  m.winner == 'you' ? 'You win ${m.you} to ${m.bot}' : (m.winner == 'bot' ? 'The bot wins ${m.bot} to ${m.you}' : 'A draw, ${m.you} to ${m.bot}'),
                  key: const Key('pen-status'),
                  style: text.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                  FilledButton(key: const Key('pen-again'), onPressed: _restart, child: const Text('Play again')),
                  OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Back to Games')),
                ]),
              ]),
            ),
          ),
        ] else ...[
          Text(
            m.next == Side.you ? 'Your kick: tap a spot in the goal' : "Bot's kick: tap where to dive",
            key: const Key('pen-status'),
            textAlign: TextAlign.center,
            style: text.titleMedium,
          ),
          if (m.next == Side.you) ...[
            const SizedBox(height: 8),
            Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
              for (final p in _powers)
                ChoiceChip(
                  key: Key('pen-power-${p.$1}'),
                  label: Text(p.$2),
                  selected: _power == p.$1,
                  onSelected: (_) => setState(() => _power = p.$1),
                ),
            ]),
            const SizedBox(height: 4),
            Text('Harder shots are harder to save but can fly wide.', textAlign: TextAlign.center, style: text.bodySmall),
          ],
        ],
      ]),
    );
  }
}

class _Scoreboard extends StatelessWidget {
  const _Scoreboard({required this.kicks, required this.you, required this.bot, required this.suddenDeath});
  final List<Kick> kicks;
  final int you, bot;
  final bool suddenDeath;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          for (final side in Side.values)
            Builder(builder: (_) {
              final mine = kicks.where((k) => k.shooter == side).toList();
              final slots = max(regulation, mine.length);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(width: 44, child: Text(side == Side.you ? 'You' : 'Bot', style: const TextStyle(fontWeight: FontWeight.w600))),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Wrap(spacing: 6, runSpacing: 6, children: [
                        for (var i = 0; i < slots; i++)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(width: 2, color: i >= mine.length ? scheme.outlineVariant : (mine[i].outcome == Outcome.goal ? scheme.primary : scheme.error)),
                              color: i < mine.length && mine[i].outcome == Outcome.goal ? scheme.primary : null,
                            ),
                            child: const SizedBox(width: 14, height: 14),
                          ),
                      ]),
                    ),
                  ),
                  Text('${side == Side.you ? you : bot}', key: Key('pen-${side.name}-goals'), style: Theme.of(context).textTheme.headlineSmall),
                ]),
              );
            }),
          if (suddenDeath) const Text('Sudden death', style: TextStyle(fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

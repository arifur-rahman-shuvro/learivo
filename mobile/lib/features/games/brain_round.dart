import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/brain_repository.dart';
import '../../data/providers.dart';
import '../../domain/games/brain.dart';

/// Loads the student's questions, then shows: loading, "not enough yet", a short how-to with Start,
/// and only then the game. [enough] says whether the questions are enough to play.
class BrainGate extends ConsumerStatefulWidget {
  const BrainGate({
    super.key,
    required this.game,
    required this.title,
    required this.how,
    required this.needs,
    required this.enough,
    required this.builder,
  });
  final String game, title, how, needs;
  final bool Function(BrainData) enough;
  final Widget Function(BrainData data) builder;

  @override
  ConsumerState<BrainGate> createState() => _BrainGateState();
}

class _BrainGateState extends ConsumerState<BrainGate> {
  BrainData? _qs;
  Best _best = const Best(0, 0);
  String? _error;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _qs = null;
      _error = null;
    });
    try {
      final repo = ref.read(brainRepositoryProvider);
      final qs = await repo.data();
      final b = await repo.best(widget.game);
      if (mounted) {
        setState(() {
          _qs = qs;
          _best = b;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Something went wrong reading your questions.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final qs = _qs;
    Widget page(Widget body) => Scaffold(appBar: AppBar(title: Text(widget.title)), body: body);
    if (_error != null) {
      return page(Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('Try again')),
          ]),
        ),
      ));
    }
    if (qs == null) return page(const Center(child: CircularProgressIndicator()));
    if (!widget.enough(qs)) {
      return page(Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Not enough to play yet', key: const Key('brain-not-enough'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(widget.needs, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Back to Brain Gym')),
          ]),
        ),
      ));
    }
    if (!_started) {
      return page(ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.how),
              const SizedBox(height: 8),
              Text(
                'Built from your own questions. Nothing here changes your practice results or streak.'
                '${_best.plays > 0 ? ' Best so far: ${_best.score}.' : ''}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              FilledButton(key: const Key('brain-start'), onPressed: () => setState(() => _started = true), child: const Text('Start')),
            ]),
          ),
        ),
      ]));
    }
    return widget.builder(qs);
  }
}

/// One item at a time with instant feedback and the explanation, then Next, then a result.
class BrainRound extends ConsumerStatefulWidget {
  const BrainRound({
    super.key,
    required this.game,
    required this.title,
    required this.rules,
    required this.build,
    required this.unit,
    required this.verdict,
    this.random,
    this.boss,
  });
  final String game, title, unit;

  /// Boss fight only: the boss's name, shown above its health.
  final String? boss;
  final Rules rules;

  /// Called for a new round (and again on Play again, so the questions reshuffle).
  final List<Item> Function(double Function() rnd) build;
  final String Function(RunState) verdict;
  final Random? random;

  @override
  ConsumerState<BrainRound> createState() => _BrainRoundState();
}

class _BrainRoundState extends ConsumerState<BrainRound> {
  late final Random _rnd = widget.random ?? Random();
  late RunState _s = startRun(widget.build(_rnd.nextDouble), widget.rules);
  Best _best = const Best(0, 0);
  bool _record = false, _showResult = false, _saved = false;

  @override
  void initState() {
    super.initState();
    ref.read(brainRepositoryProvider).best(widget.game).then((b) {
      if (mounted) setState(() => _best = b);
    });
  }

  Future<void> _pick(int i) async {
    setState(() => _s = pickAnswer(_s, i, widget.rules));
    if (_s.over && !_saved) {
      _saved = true;
      final r = await ref.read(brainRepositoryProvider).saveRound(widget.game, runScore(_s, widget.rules));
      if (mounted) {
        setState(() {
          _best = r.best;
          _record = r.record;
        });
      }
    }
  }

  void _again() {
    setState(() {
      _s = startRun(widget.build(_rnd.nextDouble), widget.rules);
      _saved = false;
      _record = false;
      _showResult = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final rules = widget.rules;
    final s = _s;
    final item = currentItem(s);
    final n = totalItems(s, rules);
    final finished = s.over && (_showResult || item == null);
    final ok = item != null && s.picked != null && s.picked == item.correct;

    final Widget hud = rules.kind == 'streak'
        ? Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            Text('Streak ${s.streak}', key: const Key('brain-streak')),
            Text('Best ${s.best > _best.score ? s.best : _best.score}', key: const Key('brain-best')),
          ])
        : rules.kind == 'boss'
            ? Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                Semantics(
                  label: '${s.hearts} hearts left',
                  excludeSemantics: true,
                  child: Text([for (var i = 0; i < rules.hearts; i++) i < s.hearts ? '♥' : '♡'].join(' ')),
                ),
                Text('Streak ${s.streak}'),
              ])
            : Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                Text('Question ${(s.index + 1) < n ? s.index + 1 : n} / $n', key: const Key('brain-count')),
                Text('Right ${s.right}', key: const Key('brain-right')),
              ]);

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (rules.kind == 'boss')
          Card(
            key: const Key('brain-boss'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.boss ?? 'Boss', style: text.titleSmall),
                const SizedBox(height: 6),
                Semantics(
                  label: 'Boss health',
                  value: '${s.hp} of ${rules.hp}',
                  excludeSemantics: true,
                  child: LinearProgressIndicator(value: s.hp / rules.hp, minHeight: 8),
                ),
                const SizedBox(height: 4),
                Text('${s.hp} of ${rules.hp} health left', key: const Key('brain-hp'), style: text.bodySmall),
              ]),
            ),
          ),
        Card(child: Padding(padding: const EdgeInsets.all(12), child: hud)),
        const SizedBox(height: 12),
        if (!finished && item != null)
          Card(
            key: const Key('brain-card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.area, style: text.bodySmall),
                if (item.note != null && item.noteAbove) Padding(padding: const EdgeInsets.only(top: 4), child: Text(item.note!, style: text.bodySmall)),
                const SizedBox(height: 8),
                Text(item.prompt, key: const Key('brain-prompt'), style: text.titleMedium),
                if (item.note != null && !item.noteAbove) Padding(padding: const EdgeInsets.only(top: 4), child: Text(item.note!, style: text.bodySmall)),
                const SizedBox(height: 12),
                for (var i = 0; i < item.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _OptionButton(
                      key: Key('brain-option-$i'),
                      text: item.options[i],
                      state: s.picked == null
                          ? null
                          : i == item.correct
                              ? true
                              : (i == s.picked ? false : null),
                      onTap: s.picked == null ? () => _pick(i) : null,
                    ),
                  ),
                if (s.picked != null) ...[
                  const SizedBox(height: 4),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      ok ? 'Right!' : 'Not quite. The answer is: ${item.options[item.correct]}',
                      key: const Key('brain-verdict'),
                      style: text.titleSmall,
                    ),
                  ),
                  if (item.explanation.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(item.explanation)),
                  const SizedBox(height: 8),
                  FilledButton(
                    key: const Key('brain-next'),
                    onPressed: () => s.over ? setState(() => _showResult = true) : setState(() => _s = advanceRun(_s)),
                    child: Text(s.over ? 'See result' : 'Next'),
                  ),
                ],
              ]),
            ),
          ),
        if (finished)
          Card(
            key: const Key('brain-result'),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                Text(
                  s.won && rules.kind == 'boss' ? 'Boss defeated!' : (_record ? 'New best!' : 'Round over'),
                  key: const Key('brain-headline'),
                  style: text.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(widget.verdict(s), style: text.titleMedium, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text('${s.right} right, ${s.wrong} wrong · Best ${_best.score} ${widget.unit} · Played ${_best.plays}',
                    style: text.bodySmall, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                  FilledButton(key: const Key('brain-again'), onPressed: _again, child: const Text('Play again')),
                  OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Back to Brain Gym')),
                ]),
              ]),
            ),
          ),
        if (!finished && item == null) Text('Nothing to answer.', style: TextStyle(color: scheme.error)),
      ]),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({super.key, required this.text, required this.state, required this.onTap});
  final String text;

  /// true = the right answer (shown after answering), false = your wrong choice, null = neither.
  final bool? state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = state == true ? scheme.primaryContainer : (state == false ? scheme.errorContainer : null);
    return Semantics(
      button: true,
      label: '$text${state == true ? ' (correct)' : ''}${state == false ? ' (your answer, wrong)' : ''}',
      excludeSemantics: true,
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            backgroundColor: color,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
          child: Text(text, textAlign: TextAlign.left),
        ),
      ),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../domain/ai/ai_client.dart';
import '../../domain/ai/ai_generate.dart';
import '../../domain/ai/ai_providers.dart';
import '../../domain/prompt_builder.dart';
import 'ai_connection_screen.dart';
import 'transfer_screen.dart';

/// Builds a ready-to-paste prompt for an AI chat (ChatGPT, Claude, any), the same text the web makes.
/// The AI's answer comes back through Import.
class PromptMakerScreen extends ConsumerStatefulWidget {
  const PromptMakerScreen({super.key});
  @override
  ConsumerState<PromptMakerScreen> createState() => _PromptMakerScreenState();
}

class _PromptMakerScreenState extends ConsumerState<PromptMakerScreen> {
  PromptSpec _spec = const PromptSpec();
  final _c = <String, TextEditingController>{};
  String? _message;
  bool _writing = false;
  String? _progress;
  String? _aiError;
  AiCancel? _cancel;

  TextEditingController _ctl(String key) => _c.putIfAbsent(key, () => TextEditingController());

  @override
  void dispose() {
    _cancel?.cancel();
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(String key, String label, PromptSpec Function(PromptSpec, String) set, {int lines = 1, String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          key: Key('pm-$key'),
          controller: _ctl(key),
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 4,
          decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder()),
          onChanged: (v) => setState(() {
            _spec = set(_spec, v);
            _message = null;
          }),
        ),
      );

  Widget _label(String t) => Padding(padding: const EdgeInsets.only(top: 8, bottom: 6), child: Text(t, style: Theme.of(context).textTheme.titleSmall));

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _message = '$what copied. Paste it into your AI chat.');
  }

  /// Writes the questions with the student's own AI key, then hands them to Import to check before saving.
  Future<void> _write() async {
    if (_spec.mode == 'convert' && _spec.material.trim().isEmpty) {
      setState(() => _aiError = 'Paste the text to copy into "Notes or text to base the questions on" (under More details).');
      return;
    }
    var cfg = (await ref.read(aiKeyStoreProvider).load()).active;
    if (cfg == null) {
      if (!mounted) return;
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const AiConnectionScreen()));
      cfg = (await ref.read(aiKeyStoreProvider).load()).active;
      if (cfg == null || !mounted) return;
    }
    final cancel = AiCancel();
    setState(() {
      _cancel = cancel;
      _writing = true;
      _aiError = null;
      _message = null;
      _progress = 'Asking ${providerOf(cfg!.provider).label}...';
    });
    try {
      final out = await generateMany(cfg!, _spec, ref.read(aiSendProvider),
          opts: AskOptions(
            cancel: cancel,
            onWait: (sec, why) {
              if (!mounted) return;
              setState(() => _progress = why == 'network'
                  ? 'Connection dropped. Trying again in $sec seconds...'
                  : why == 'limit'
                      ? 'The AI says slow down. Trying again in $sec seconds...'
                      : 'The AI is busy. Trying again in $sec seconds...');
            },
          ),
          onProgress: (p) {
            if (!mounted) return;
            setState(() => _progress = p.phase == 'plan'
                ? 'The AI is planning what to cover...'
                : 'Writing batch ${p.batch} of ${p.batches}. ${p.have} question${p.have == 1 ? '' : 's'} so far...');
          });
      if (!mounted) return;
      setState(() {
        _writing = false;
        _progress = null;
        _message = out.stoppedBecause == null
            ? null
            : 'Got ${out.asked} of ${out.wanted} questions. It stopped because: ${out.stoppedBecause}';
      });
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => TransferScreen(initialText: out.text, initialNote: _message)));
    } on AiError catch (e) {
      if (!mounted) return;
      setState(() {
        _writing = false;
        _progress = null;
        _aiError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _writing = false;
        _progress = null;
        _aiError = 'Something went wrong. Try again.';
      });
    } finally {
      _cancel = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final create = _spec.mode == 'create';
    final prompt = buildPrompt(_spec);
    return Scaffold(
      appBar: AppBar(title: const Text('Make AI questions')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Fill in what you need. With your own AI key the questions are written here and shown for checking before they are saved. Or copy the prompt, paste it into any AI chat, and bring the answer back with Import.'),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          key: const Key('pm-mode'),
          segments: const [
            ButtonSegment(value: 'create', label: Text('Write new')),
            ButtonSegment(value: 'convert', label: Text('Copy from photos or text')),
          ],
          selected: {_spec.mode},
          onSelectionChanged: (s) => setState(() => _spec = _spec.copyWith(mode: s.first)),
        ),
        const SizedBox(height: 12),
        _field('subject', 'Subject', (s, v) => s.copyWith(subject: v), hint: 'Anatomy'),
        _field('chapter', 'Chapter (optional)', (s, v) => s.copyWith(chapter: v)),
        _field('topic', 'Topic (optional)', (s, v) => s.copyWith(topic: v)),
        _field('exam', 'Exam name (optional)', (s, v) => s.copyWith(examName: v), hint: 'MBBS second professional'),
        _field('level', 'Level (optional)', (s, v) => s.copyWith(level: v)),
        _field('tags', 'Tags (optional, separated by commas)', (s, v) => s.copyWith(tags: v)),
        if (create) ...[
          _label('How many questions'),
          SwitchListTile(
            key: const Key('pm-auto'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Let the AI decide'),
            subtitle: const Text('It plans the topic, then writes in batches'),
            value: _spec.autoCount,
            onChanged: (v) => setState(() => _spec = _spec.copyWith(autoCount: v)),
          ),
          if (_spec.autoCount)
            Wrap(spacing: 8, children: [
              for (final l in coverageLevels)
                ChoiceChip(
                  key: Key('pm-coverage-${l.id}'),
                  label: Text(l.label),
                  tooltip: l.hint,
                  selected: _spec.coverage == l.id,
                  onSelected: (_) => setState(() => _spec = _spec.copyWith(coverage: l.id)),
                ),
            ])
          else
            Row(children: [
              IconButton(
                key: const Key('pm-minus'),
                tooltip: 'Fewer',
                onPressed: _spec.count > 1 ? () => setState(() => _spec = _spec.copyWith(count: _spec.count - 5 < 1 ? 1 : _spec.count - 5)) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text('${_spec.count}', key: const Key('pm-count'), style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                key: const Key('pm-plus'),
                tooltip: 'More',
                onPressed: _spec.count < 200 ? () => setState(() => _spec = _spec.copyWith(count: _spec.count + 5 > 200 ? 200 : _spec.count + 5)) : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ]),
        ],
        _label('Question types (none chosen means a mix)'),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final t in promptTypes)
            FilterChip(
              key: Key('pm-type-${t.id}'),
              label: Text(t.label),
              selected: _spec.types.contains(t.id),
              onSelected: (on) => setState(() {
                final next = [..._spec.types];
                on ? next.add(t.id) : next.remove(t.id);
                _spec = _spec.copyWith(types: next);
              }),
            ),
        ]),
        _label('Difficulty'),
        DropdownButton<int?>(
          isExpanded: true,
          key: const Key('pm-difficulty'),
          value: _spec.difficulty,
          items: [
            const DropdownMenuItem(value: null, child: Text('Mixed')),
            for (var i = 1; i <= 5; i++) DropdownMenuItem(value: i, child: Text('$i of 5')),
          ],
          onChanged: (v) => setState(() => _spec = _spec.copyWith(difficulty: v, clearDifficulty: v == null)),
        ),
        _label('Options per question'),
        DropdownButton<int?>(
          isExpanded: true,
          key: const Key('pm-options'),
          value: _spec.optionCount,
          items: [
            const DropdownMenuItem(value: null, child: Text('The AI chooses (2 to 5)')),
            for (var i = 2; i <= 5; i++) DropdownMenuItem(value: i, child: Text('$i')),
          ],
          onChanged: (v) => setState(() => _spec = _spec.copyWith(optionCount: v, clearOptionCount: v == null)),
        ),
        if (create) ...[
          _label('Style'),
          SegmentedButton<String>(
            key: const Key('pm-style'),
            segments: const [
              ButtonSegment(value: 'exam', label: Text('Like the exam')),
              ButtonSegment(value: 'recall', label: Text('Direct')),
              ButtonSegment(value: 'scenario', label: Text('Cases')),
            ],
            selected: {_spec.style},
            onSelectionChanged: (s) => setState(() => _spec = _spec.copyWith(style: s.first)),
          ),
        ],
        _label('Explanations'),
        SegmentedButton<String>(
          key: const Key('pm-explanation'),
          segments: const [
            ButtonSegment(value: 'none', label: Text('None')),
            ButtonSegment(value: 'short', label: Text('Short')),
            ButtonSegment(value: 'detailed', label: Text('Detailed')),
          ],
          selected: {_spec.explanation},
          onSelectionChanged: (s) => setState(() => _spec = _spec.copyWith(explanation: s.first)),
        ),
        const SizedBox(height: 12),
        ExpansionTile(
          key: const Key('pm-more'),
          tilePadding: EdgeInsets.zero,
          title: const Text('More details'),
          children: [
            _field('qlang', 'Language of the questions', (s, v) => s.copyWith(questionLanguage: v)),
            _field('elang', 'Language of the explanations', (s, v) => s.copyWith(explanationLanguage: v)),
            _field('institution', 'Institution', (s, v) => s.copyWith(institution: v)),
            _field('year', 'Exam year', (s, v) => s.copyWith(examYear: v)),
            _field('source', 'Source', (s, v) => s.copyWith(source: v)),
            _field('extra', 'Anything else the AI should follow', (s, v) => s.copyWith(extra: v), lines: 2),
            _field('material', 'Notes or text to base the questions on (up to $materialMax characters)', (s, v) => s.copyWith(material: v), lines: 4),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('pm-ai-write'),
          onPressed: _writing ? null : _write,
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Write with my AI'),
        ),
        if (_writing)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 12),
              Expanded(child: Text(_progress ?? '', key: const Key('pm-ai-progress'))),
              TextButton(key: const Key('pm-ai-stop'), onPressed: () => _cancel?.cancel(), child: const Text('Stop')),
            ]),
          ),
        if (_aiError != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(_aiError!, key: const Key('pm-ai-error'), style: TextStyle(color: Theme.of(context).colorScheme.error))),
        TextButton.icon(
          key: const Key('pm-ai-connect'),
          onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const AiConnectionScreen())),
          icon: const Icon(Icons.key),
          label: const Text('AI key settings'),
        ),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          key: const Key('pm-copy'),
          onPressed: () => _copy(prompt, 'Prompt'),
          icon: const Icon(Icons.copy),
          label: const Text('Copy prompt'),
        ),
        if (create && _spec.autoCount)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              key: const Key('pm-copy-plan'),
              onPressed: () => _copy(buildPlanPrompt(_spec), 'Plan prompt'),
              icon: const Icon(Icons.list_alt),
              label: const Text('Copy plan-only prompt'),
            ),
          ),
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_message!, key: const Key('pm-message'))),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('pm-import'),
          onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const TransferScreen())),
          icon: const Icon(Icons.file_download_outlined),
          label: const Text('Import the AI\'s answer'),
        ),
        ExpansionTile(
          key: const Key('pm-preview'),
          tilePadding: EdgeInsets.zero,
          title: const Text('See the prompt'),
          children: [SelectableText(prompt, key: const Key('pm-prompt'), style: Theme.of(context).textTheme.bodySmall)],
        ),
      ]),
    );
  }
}

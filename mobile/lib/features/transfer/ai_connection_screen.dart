import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/ai_settings.dart';
import '../../data/providers.dart';
import '../../domain/ai/ai_client.dart';
import '../../domain/ai/ai_providers.dart';

/// What to do next, for each kind of failure (the same advice as the web).
const aiAdvice = {
  'key': 'Open the key page below, make a new key and paste all of it. A key that was deleted or copied in part will not work.',
  'credit': "Add credit on the provider's billing page, then test again.",
  'limit': "You have hit the provider's limit. Wait a few minutes, or use another provider.",
  'model': 'Pick a model from the list in the Model box, or clear the box to use the default.',
  'network': 'Check that your internet works. Some school or office networks block AI sites.',
  'blocked': 'The provider refused the test. Try again, or use another provider.',
  'other': 'Try again in a minute. If it keeps failing, use another provider.',
};

/// Connects the student's own AI account. The key stays on this phone.
class AiConnectionScreen extends ConsumerStatefulWidget {
  const AiConnectionScreen({super.key});
  @override
  ConsumerState<AiConnectionScreen> createState() => _AiConnectionScreenState();
}

class _AiConnectionScreenState extends ConsumerState<AiConnectionScreen> {
  AiSettings _s = AiSettings.empty;
  bool _loaded = false;
  bool _show = false;
  bool _busy = false;
  String? _ok;
  AiError? _bad;
  final _key = TextEditingController();
  final _model = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await ref.read(aiKeyStoreProvider).load();
    if (!mounted) return;
    setState(() {
      _s = s;
      _loaded = true;
      _fill();
    });
  }

  void _fill() {
    _key.text = _s.keys[_s.provider] ?? '';
    _model.text = _s.models[_s.provider] ?? '';
  }

  @override
  void dispose() {
    _key.dispose();
    _model.dispose();
    super.dispose();
  }

  void _pick(String id) => setState(() {
        _s = _s.withProvider(id);
        _ok = null;
        _bad = null;
        _fill();
      });

  Future<void> _test() async {
    final info = providerOf(_s.provider);
    final key = _key.text.trim();
    if (key.isEmpty) {
      setState(() {
        _ok = null;
        _bad = const AiError('key', 'Paste your key first.');
      });
      return;
    }
    setState(() {
      _busy = true;
      _ok = null;
      _bad = null;
    });
    try {
      final model = _model.text.trim().isEmpty ? info.defaultModel : _model.text.trim();
      await askAi(AiConfig(provider: _s.provider, key: key, model: model), 'Reply with the single word OK.', ref.read(aiSendProvider),
          const AskOptions(maxTokens: 64, timeout: Duration(seconds: 30)));
      final next = _s.save(_s.provider, key, _model.text);
      await ref.read(aiKeyStoreProvider).save(next);
      if (!mounted) return;
      setState(() {
        _s = next;
        _ok = 'Connected. ${info.label} answered, and the key is saved on this phone.';
      });
    } on AiError catch (e) {
      if (mounted) setState(() => _bad = e);
    } catch (_) {
      if (mounted) setState(() => _bad = const AiError('other', 'Something went wrong. Try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final next = _s.removeKey(_s.provider);
    await ref.read(aiKeyStoreProvider).save(next);
    if (!mounted) return;
    setState(() {
      _s = next;
      _key.clear();
      _ok = null;
      _bad = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = providerOf(_s.provider);
    final text = Theme.of(context).textTheme;
    final saved = (_s.keys[_s.provider] ?? '').isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Connect your AI')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Use your own AI account to write questions here. Your key stays on this phone. It is not sent to Learivo or saved in your account. '
                  'Any cost or limit is between you and the AI company.'),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final p in aiProviders)
                  ChoiceChip(key: Key('ai-provider-${p.id}'), label: Text(p.label), selected: _s.provider == p.id, onSelected: (_) => _pick(p.id)),
              ]),
              const SizedBox(height: 8),
              Text(info.cost, key: const Key('ai-cost'), style: text.bodySmall),
              const SizedBox(height: 12),
              TextField(
                key: const Key('ai-key'),
                controller: _key,
                obscureText: !_show,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (_) => setState(() {
                  _ok = null;
                  _bad = null;
                }),
                decoration: InputDecoration(
                  labelText: 'Key',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    key: const Key('ai-key-show'),
                    tooltip: _show ? 'Hide key' : 'Show key',
                    icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: SelectableText('Make a key at ${info.keyUrl}', key: const Key('ai-key-url'), style: text.bodySmall)),
                IconButton(
                  key: const Key('ai-copy-url'),
                  tooltip: 'Copy the key page address',
                  icon: const Icon(Icons.copy),
                  onPressed: () => Clipboard.setData(ClipboardData(text: info.keyUrl)),
                ),
              ]),
              const SizedBox(height: 8),
              TextField(
                key: const Key('ai-model'),
                controller: _model,
                autocorrect: false,
                decoration: InputDecoration(labelText: 'Model', hintText: info.defaultModel, border: const OutlineInputBorder()),
              ),
              Wrap(spacing: 8, children: [
                for (final m in info.models)
                  ActionChip(key: Key('ai-model-$m'), label: Text(m), onPressed: () => setState(() => _model.text = m)),
              ]),
              const SizedBox(height: 4),
              Text('Leave it as it is unless the test says the model is not found. Providers rename their models now and then.', style: text.bodySmall),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('ai-test'),
                onPressed: _busy ? null : _test,
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Test and save'),
              ),
              if (saved)
                TextButton(key: const Key('ai-remove'), onPressed: _remove, child: const Text('Remove key from this phone')),
              if (_ok != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_ok!, key: const Key('ai-ok'))),
              if (_bad != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_bad!.message, key: const Key('ai-bad'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    const SizedBox(height: 4),
                    Text(aiAdvice[_bad!.kind] ?? aiAdvice['other']!, key: const Key('ai-advice')),
                  ]),
                ),
            ]),
    );
  }
}

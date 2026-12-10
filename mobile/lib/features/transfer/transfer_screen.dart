import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/file_gateway.dart';
import '../../data/providers.dart';
import '../../domain/import_export.dart';
import '../../domain/prompt_builder.dart';
import '../../sync/sync_controller.dart';

/// Import questions from pasted JSON or CSV (the web app's formats) and copy the bank out.
class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key, this.initialText, this.initialNote});

  /// Questions to check straight away (written by the student's AI).
  final String? initialText;
  final String? initialNote;
  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _text = TextEditingController();
  String _format = 'json';
  bool _skipCopies = true;
  bool _skipSimilar = true;
  ImportReport? _report;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final t = widget.initialText;
    if (t != null && t.isNotEmpty) {
      _text.text = t;
      _format = 'json';
      _message = widget.initialNote ?? 'Written by your AI. Check the questions, then import.';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _check();
      });
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// JSON starts with [ or { (or a code block); anything else is read as CSV.
  String _guess(String s) {
    final t = s.trimLeft().replaceFirst('﻿', '');
    return t.startsWith('[') || t.startsWith('{') || t.startsWith('```') ? 'json' : (t.contains('\n') && t.contains(',') ? 'csv' : 'json');
  }

  /// Text to send back to the AI chat so it corrects only the rejected questions.
  Future<void> _copyFixRequest() async {
    final errors = _report?.errors ?? const [];
    if (errors.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: buildFixPrompt([for (final e in errors) (row: e.row, message: e.message)])));
    if (mounted) setState(() => _message = 'Fix request copied. Paste it into the same AI chat, then import the corrected questions.');
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text ?? '';
    if (t.isEmpty) {
      setState(() => _message = 'The clipboard is empty. Copy the questions first.');
      return;
    }
    setState(() {
      _text.text = t;
      _format = _guess(t);
      _report = null;
      _message = null;
    });
  }

  Future<void> _pickFile() async {
    try {
      final f = await ref.read(fileGatewayProvider).pickText();
      if (f == null || !mounted) return;
      final lower = f.name.toLowerCase();
      setState(() {
        _text.text = f.text;
        _format = lower.endsWith('.csv') ? 'csv' : lower.endsWith('.json') ? 'json' : _guess(f.text);
        _report = null;
        _message = 'Loaded ${f.name}. Check the questions next.';
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'The file could not be opened. Try another file.');
    }
  }

  Future<void> _share(String format) async {
    final qs = await ref.read(importExportRepositoryProvider).exportable();
    if (qs.isEmpty) {
      setState(() => _message = 'There are no questions to export.');
      return;
    }
    try {
      final json = format == 'json';
      await ref.read(fileGatewayProvider).shareText(
          json ? 'learivo-questions.json' : 'learivo-questions.csv', json ? 'application/json' : 'text/csv', json ? exportJson(qs) : exportCsv(qs));
    } catch (_) {
      if (mounted) setState(() => _message = 'Sharing did not work. Use Copy instead.');
    }
  }

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final hashes = await ref.read(importExportRepositoryProvider).existingHashes();
    final r = analyzeImport(_text.text, _format, hashes, await ref.read(importExportRepositoryProvider).existingForSimilarity());
    if (!mounted) return;
    setState(() {
      _report = r;
      _busy = false;
    });
  }

  Future<void> _import() async {
    final r = _report!;
    final rows = [
      for (final x in r.rows)
        if (!(_skipCopies && x.duplicate != null) && !(_skipSimilar && x.similar != null)) x.input
    ];
    if (rows.isEmpty) return;
    setState(() => _busy = true);
    final n = await ref.read(importExportRepositoryProvider).importQuestions(rows);
    ref.read(syncControllerProvider.notifier).kick();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _report = null;
      _text.clear();
      _message = 'Imported $n question${n == 1 ? '' : 's'}.';
    });
  }

  Future<void> _copy(String format) async {
    final qs = await ref.read(importExportRepositoryProvider).exportable();
    if (qs.isEmpty) {
      setState(() => _message = 'There are no questions to export.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: format == 'json' ? exportJson(qs) : exportCsv(qs)));
    if (!mounted) return;
    setState(() => _message = 'Copied ${qs.length} question${qs.length == 1 ? '' : 's'} as ${format.toUpperCase()}. Paste it into a note or a file.');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = _report;
    final copies = r == null || !r.ok ? 0 : r.rows.where((x) => x.duplicate != null).length;
    final similar = r == null || !r.ok ? const <ImportRow>[] : [for (final x in r.rows) if (x.duplicate == null && x.similar != null) x];
    final ready = r == null || !r.ok
        ? 0
        : r.rows.where((x) => !(_skipCopies && x.duplicate != null) && !(_skipSimilar && x.duplicate == null && x.similar != null)).length;
    final unkept = r != null && r.ok && r.rows.any((x) => x.input.hasUnkeptFields);
    return Scaffold(
      appBar: AppBar(title: const Text('Import and export')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Import questions', style: text.titleMedium),
        const SizedBox(height: 4),
        const Text('Choose a JSON or CSV file, or paste the text, in the same format as the web app. Questions from an AI chat work too.'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(onPressed: _pickFile, icon: const Icon(Icons.folder_open), label: const Text('Choose file')),
          OutlinedButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste), label: const Text('Paste')),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'json', label: Text('JSON')), ButtonSegment(value: 'csv', label: Text('CSV'))],
            selected: {_format},
            onSelectionChanged: (v) => setState(() {
              _format = v.first;
              _report = null;
            }),
          ),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _text,
          minLines: 5,
          maxLines: 10,
          onChanged: (_) => setState(() => _report = null),
          decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Paste the questions here'),
        ),
        const SizedBox(height: 8),
        FilledButton(onPressed: _busy || _text.text.trim().isEmpty ? null : _check, child: const Text('Check the questions')),
        if (r != null && !r.ok)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text(r.message!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        if (r != null && r.ok) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r.total} found: ${r.rows.length} valid, ${r.errors.map((e) => e.row).toSet().length} with problems', style: text.titleSmall),
                if (r.notice != null) Text(r.notice!),
                if (copies > 0) Text('$copies already in your bank or repeated in this file.'),
                if (unkept) const Text('Institution and exam name/year are not kept by this version of the app.'),
                if (copies > 0)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Skip copies'),
                    value: _skipCopies,
                    onChanged: (v) => setState(() => _skipCopies = v),
                  ),
                if (similar.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('${similar.length} look${similar.length == 1 ? 's' : ''} like a question you already have, or an earlier one in this file, in slightly different words.',
                      key: const Key('similar-summary')),
                  for (final x in similar.take(5))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Row ${x.row}: ${x.similar!.why} Resembles: \u201c${x.similar!.stem.length > 100 ? '${x.similar!.stem.substring(0, 100)}...' : x.similar!.stem}\u201d',
                          style: text.bodySmall),
                    ),
                  if (similar.length > 5) Text('... and ${similar.length - 5} more.', style: text.bodySmall),
                  SwitchListTile(
                    key: const Key('skip-similar'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Skip near copies'),
                    value: _skipSimilar,
                    onChanged: (v) => setState(() => _skipSimilar = v),
                  ),
                ],
                if (r.errors.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Problems (these questions are not imported):', style: text.titleSmall),
                  for (final e in r.errors.take(20)) Text('Row ${e.row}, ${e.field}: ${e.message}'),
                  if (r.errors.length > 20) Text('... and ${r.errors.length - 20} more.'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('copy-fix-request'),
                    onPressed: _copyFixRequest,
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy a fix request for the AI'),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const ValueKey('do-import'),
            onPressed: _busy || ready == 0 ? null : _import,
            child: Text(ready == 0 ? 'Nothing to import' : 'Import $ready question${ready == 1 ? '' : 's'}'),
          ),
        ],
        const Divider(height: 32),
        Text('Export your bank', style: text.titleMedium),
        const SizedBox(height: 4),
        const Text('Copies your active questions with their subjects and tags. Paste into a note, an email or a file.'),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => _copy('json'), child: const Text('Copy as JSON'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: () => _copy('csv'), child: const Text('Copy as CSV'))),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: FilledButton.tonalIcon(onPressed: () => _share('json'), icon: const Icon(Icons.share), label: const Text('Share JSON file'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.tonalIcon(onPressed: () => _share('csv'), icon: const Icon(Icons.share), label: const Text('Share CSV file'))),
        ]),
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_message!)),
      ]),
    );
  }
}

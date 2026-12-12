import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/backup_repository.dart';
import '../../data/file_gateway.dart';
import '../../data/providers.dart';
import '../../domain/backup.dart';
import '../../domain/backup_seal.dart';
import '../../sync/sync_controller.dart';

/// Backup and restore, in the website's own file format. A passphrase is optional and never stored.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});
  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  final _pass = TextEditingController();
  final _restorePass = TextEditingController();
  bool _busy = false;
  String? _message;
  String? _error;

  Backup? _pending;
  bool _checked = false;
  ({int newQuestions, int existing, int invalid})? _preview;
  String? _sealedText;
  RestoreResult? _result;

  @override
  void dispose() {
    _pass.dispose();
    _restorePass.dispose();
    super.dispose();
  }

  void _fail(String m) => setState(() {
        _busy = false;
        _error = m;
        _message = null;
      });

  Future<void> _save() async {
    final pass = _pass.text;
    if (pass.isNotEmpty && pass.length < minPassphrase) {
      _fail('Use at least $minPassphrase characters for the passphrase, or leave it empty.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
      _result = null;
    });
    try {
      final backup = await ref.read(backupRepositoryProvider).build();
      var text = backup.toFileText();
      if (pass.isNotEmpty) text = await seal(text, pass);
      final day = DateTime.now().toIso8601String().substring(0, 10);
      final name = pass.isEmpty ? 'learivo-backup-$day.json' : 'learivo-backup-$day-protected.json';
      await ref.read(fileGatewayProvider).shareText(name, 'application/json', text);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = 'Backup ready: ${backup.questions.length} questions, ${backup.notes.length} notes, ${backup.cards.length} revision cards, ${backup.attempts.length} sessions.'
            '${pass.isEmpty ? ' This file is not protected: keep it somewhere private.' : ' Keep the passphrase safe: it cannot be recovered.'}';
      });
    } catch (e) {
      _fail('Could not make the backup. $e');
    }
  }

  Future<void> _choose() async {
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
      _result = null;
      _pending = null;
      _preview = null;
      _sealedText = null;
    });
    try {
      final f = await ref.read(fileGatewayProvider).pickText();
      if (f == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      if (isSealed(f.text)) {
        setState(() {
          _busy = false;
          _sealedText = f.text;
          _restorePass.clear();
        });
        return;
      }
      await _open(f.text);
    } on FormatException catch (e) {
      _fail(e.message);
    } catch (e) {
      _fail('Could not read that file. $e');
    }
  }

  Future<void> _unlock() async {
    final sealed = _sealedText;
    if (sealed == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final text = await unseal(sealed, _restorePass.text);
      if (mounted) setState(() => _sealedText = null);
      await _open(text);
    } on WrongPassphrase catch (e) {
      _fail(e.toString());
    } catch (e) {
      _fail('Could not open that file. $e');
    }
  }

  Future<void> _open(String text) async {
    final integrity = checkIntegrity(text);
    if (integrity is IntegrityDamaged) {
      _fail('This backup failed its check. ${integrity.reason} Nothing was restored.');
      return;
    }
    final parsed = parseBackup(text);
    if (parsed.backup == null) {
      _fail(parsed.error ?? 'This file is not a Learivo backup.');
      return;
    }
    final preview = await ref.read(backupRepositoryProvider).preview(parsed.backup!);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pending = parsed.backup;
      _checked = integrity is IntegrityOk;
      _preview = preview;
    });
  }

  Future<void> _restore() async {
    final b = _pending;
    if (b == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await ref.read(backupRepositoryProvider).restore(b);
    ref.read(syncControllerProvider.notifier).kick();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pending = null;
      _preview = null;
      _result = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final err = Theme.of(context).colorScheme.error;
    final p = _pending, pv = _preview, r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Backup and restore')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Save your questions, notes, flashcards, revision cards, exams and finished sessions to one file. The same file works on the website.', style: text.bodyMedium),
        const SizedBox(height: 16),
        Text('Save a backup', style: text.titleMedium),
        const SizedBox(height: 8),
        TextField(
          key: const Key('backup-pass'),
          controller: _pass,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Passphrase (optional)', helperText: 'Protects the file. If you forget it, nobody can open the backup.', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(key: const Key('backup-save'), onPressed: _busy ? null : _save, icon: const Icon(Icons.ios_share), label: const Text('Save backup file')),
        const SizedBox(height: 24),
        Text('Restore from a file', style: text.titleMedium),
        const SizedBox(height: 4),
        Text('Adds what is missing. Nothing on this phone is changed or deleted, so it is safe to restore twice.', style: text.bodySmall),
        const SizedBox(height: 8),
        OutlinedButton.icon(key: const Key('backup-choose'), onPressed: _busy ? null : _choose, icon: const Icon(Icons.folder_open), label: const Text('Choose a backup file')),
        if (_sealedText != null) ...[
          const SizedBox(height: 12),
          TextField(
            key: const Key('restore-pass'),
            controller: _restorePass,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Passphrase for this file', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          FilledButton(key: const Key('backup-unlock'), onPressed: _busy ? null : _unlock, child: const Text('Open file')),
        ],
        if (p != null && pv != null) ...[
          const SizedBox(height: 12),
          Card(
            key: const Key('backup-preview'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_checked ? 'File check passed.' : 'This is an older file, so it has no check to run.', style: text.labelLarge),
                const SizedBox(height: 4),
                Text('Questions: ${pv.newQuestions} new, ${pv.existing} already here${pv.invalid > 0 ? ', ${pv.invalid} unusable' : ''}.\n'
                    'Notes ${p.notes.length}, bookmarks ${p.bookmarks.length}, flashcards ${p.flashcards.length}, glossary ${p.glossary.length}, revision cards ${p.cards.length}, saved exams ${p.exams.length}, finished sessions ${p.attempts.length}, collections ${p.collections.length}.'),
                const SizedBox(height: 8),
                FilledButton(key: const Key('backup-restore'), onPressed: _busy ? null : _restore, child: const Text('Restore')),
              ]),
            ),
          ),
        ],
        if (_busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!, key: const Key('backup-message'))),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, key: const Key('backup-error'), style: text.bodyMedium?.copyWith(color: err))),
        if (r != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              r.failure != null
                  ? 'Restore stopped: ${r.failure}. What was added before that stays.'
                  : r.total == 0
                      ? 'Nothing to add: everything in this file is already here.'
                      : 'Restored ${r.questions} questions, ${r.notes} notes, ${r.bookmarks} bookmarks, ${r.flashcards} flashcards, ${r.glossary} glossary terms, ${r.cards} revision cards, ${r.exams} exams, ${r.attempts} sessions, ${r.collections} collections.',
              key: const Key('backup-result'),
            ),
          ),
        const SizedBox(height: 24),
        Text('Limits: a file larger than 10 MB cannot be opened. The Home layout from the website is kept in the file but not used on the phone yet.', style: text.bodySmall),
      ]),
    );
  }
}

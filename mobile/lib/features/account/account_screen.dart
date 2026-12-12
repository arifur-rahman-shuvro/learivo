import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/ai_settings.dart';
import '../../app/routes.dart';
import '../../data/providers.dart';
import 'appearance_section.dart';
import 'background_sync_tile.dart';
import '../../platform/home_widget.dart';
import '../../platform/local_wipe.dart';
import '../auth/auth_repository.dart';

/// Who is signed in, sign out, and permanent account deletion.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authRepositoryProvider);
    final reminders = ref.read(reminderServiceProvider);
    final coach = ref.read(coachServiceProvider);
    final keys = ref.read(aiKeyStoreProvider);
    final widget = ref.read(homeWidgetProvider);
    final bg = ref.read(backgroundTasksProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('Your data stays on this phone and in your account. Sign in again to continue.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(key: const Key('confirm-signout'), onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true) return;
    await forgetAiKeys(keys);
    await widget.clear();
    await bg.cancel();
    await auth.signOut();
    await reminders.clearAlerts();
    await coach.clearAll();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(authRepositoryProvider).currentEmail;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Signed in as', style: text.labelLarge),
        Text(email ?? 'Unknown', key: const Key('account-email'), style: text.titleMedium),
        const SizedBox(height: 16),
        const AppearanceSection(),
        const SizedBox(height: 16),
        ListTile(
          key: const Key('coach-tile'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.notifications_active_outlined),
          title: const Text('Study coach'),
          subtitle: const Text('Short nudges at the time you choose'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openRoute<void>(context, Routes.coach),
        ),
        ListTile(
          key: const Key('backup-tile'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.save_alt_outlined),
          title: const Text('Backup and restore'),
          subtitle: const Text('Save everything to a file, or bring a file back'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openRoute<void>(context, Routes.backup),
        ),
        const BackgroundSyncTile(),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          key: const Key('signout'),
          onPressed: () => _signOut(context, ref),
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
        if (ref.watch(authRepositoryProvider).hasPassword) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('change-password'),
          onPressed: () => showDialog<void>(context: context, builder: (_) => const ChangePasswordDialog()),
          icon: const Icon(Icons.lock_reset),
          label: const Text('Change password'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('change-email'),
          onPressed: () => showDialog<void>(context: context, builder: (_) => const ChangeEmailDialog()),
          icon: const Icon(Icons.alternate_email),
          label: const Text('Change email'),
        ),
        ] else ...[
          const SizedBox(height: 12),
          const Text('You signed in with Google, so there is no password to change here. Your email is managed by your Google account.', key: Key('google-note')),
        ],
        const SizedBox(height: 32),
        Text('Delete account', style: text.titleMedium?.copyWith(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 4),
        const Text(
          'Permanently deletes your account with all your questions, practice history, notes and flashcards from the server, '
          'and clears this phone. Make a backup first if you may want them later. This cannot be undone.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('delete-account'),
          style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
          onPressed: () => showDialog<void>(context: context, builder: (_) => const DeleteAccountDialog()),
          icon: const Icon(Icons.delete_forever_outlined),
          label: const Text('Delete account'),
        ),
      ]),
    );
  }
}

/// Needs the password and the word DELETE. On success the app returns to the sign-in screen by itself.
class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key});
  @override
  ConsumerState<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _password = TextEditingController(), _typed = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _typed.dispose();
    super.dispose();
  }

  bool get _needsPassword => ref.read(authRepositoryProvider).hasPassword;
  bool get _ready => _typed.text == 'DELETE' && (!_needsPassword || _password.text.isNotEmpty) && !_busy;

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authRepositoryProvider);
    final uid = auth.currentUserId;
    final wipe = ref.read(localWipeProvider);
    final reminders = ref.read(reminderServiceProvider);
    final coach = ref.read(coachServiceProvider);
    final keys = ref.read(aiKeyStoreProvider);
    final widget = ref.read(homeWidgetProvider);
    final bg = ref.read(backgroundTasksProvider);
    final r = await auth.deleteAccount(_password.text);
    if (!r.isOk) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = r.error;
        });
      }
      return;
    }
    // The account is gone and the app is moving to the sign-in screen. Give the closing database a
    // moment, then clear this phone. This does not use the screen, so it is fine if it is gone.
    await reminders.clearAlerts();
    await coach.clearAll();
    await forgetAiKeys(keys);
    await widget.clear();
    await bg.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (uid != null) await wipe.wipe(uid);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete your account?'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Everything in this account is removed from our servers for good, and this phone is cleared too.'),
          const SizedBox(height: 12),
          if (_needsPassword)
          TextField(
            key: const Key('delete-password'),
            controller: _password,
            obscureText: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Your password'),
          ),
          TextField(
            key: const Key('delete-typed'),
            controller: _typed,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Type DELETE to confirm'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, key: const Key('delete-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-delete'),
          style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: _ready ? _delete : null,
          child: Text(_busy ? 'Deleting…' : 'Delete my account'),
        ),
      ],
    );
  }
}

/// Asks for the current password and a new one (8 or more characters, typed twice).
class ChangePasswordDialog extends ConsumerStatefulWidget {
  const ChangePasswordDialog({super.key});
  @override
  ConsumerState<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<ChangePasswordDialog> {
  final _current = TextEditingController(), _next = TextEditingController(), _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_next.text.length < 8) {
      setState(() => _error = 'Use at least 8 characters.');
      return;
    }
    if (_next.text != _again.text) {
      setState(() => _error = 'The two new passwords do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await ref.read(authRepositoryProvider).changePassword(_current.text, _next.text);
    if (!mounted) return;
    if (r.isOk) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed.')));
      return;
    }
    setState(() {
      _busy = false;
      _error = r.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change password'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            key: const Key('cp-current'),
            controller: _current,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Current password'),
          ),
          TextField(
            key: const Key('cp-new'),
            controller: _next,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New password (8 or more characters)'),
          ),
          TextField(
            key: const Key('cp-again'),
            controller: _again,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New password again'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, key: const Key('cp-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(key: const Key('cp-save'), onPressed: _busy ? null : _save, child: const Text('Save')),
      ],
    );
  }
}

/// Needs the password and the new address. The email only changes after the link sent there is tapped.
class ChangeEmailDialog extends ConsumerStatefulWidget {
  const ChangeEmailDialog({super.key});
  @override
  ConsumerState<ChangeEmailDialog> createState() => _ChangeEmailDialogState();
}

class _ChangeEmailDialogState extends ConsumerState<ChangeEmailDialog> {
  final _password = TextEditingController(), _email = TextEditingController();
  bool _busy = false;
  String? _error, _done;

  @override
  void dispose() {
    _password.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final next = _email.text.trim();
    if (!next.contains('@') || next.startsWith('@') || next.endsWith('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await ref.read(authRepositoryProvider).changeEmail(_password.text, next);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = r.error;
      _done = r.isOk ? r.message : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change email'),
      content: SingleChildScrollView(
        child: _done != null
            ? Text(_done!, key: const Key('ce-done'))
            : Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  key: const Key('ce-email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'New email'),
                ),
                TextField(
                  key: const Key('ce-password'),
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Your password'),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!, key: const Key('ce-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
              ]),
      ),
      actions: _done != null
          ? [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))]
          : [
              TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
              FilledButton(key: const Key('ce-save'), onPressed: _busy ? null : _save, child: const Text('Send link')),
            ],
    );
  }
}

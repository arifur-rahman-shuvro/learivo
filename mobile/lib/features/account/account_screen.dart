import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../platform/local_wipe.dart';
import '../auth/auth_repository.dart';

/// Who is signed in, sign out, and permanent account deletion.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authRepositoryProvider);
    final reminders = ref.read(reminderServiceProvider);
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
    await auth.signOut();
    await reminders.clearAlerts();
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
        const SizedBox(height: 24),
        FilledButton.tonalIcon(
          key: const Key('signout'),
          onPressed: () => _signOut(context, ref),
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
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

  bool get _ready => _typed.text == 'DELETE' && _password.text.isNotEmpty && !_busy;

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authRepositoryProvider);
    final uid = auth.currentUserId;
    final wipe = ref.read(localWipeProvider);
    final reminders = ref.read(reminderServiceProvider);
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

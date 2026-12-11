import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/page_glow.dart';
import '../../app/theme.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_repository.dart';

enum _Mode { signIn, signUp }

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Mode _mode = _Mode.signIn;
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<AuthResult> Function(AuthRepository r) action) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final result = await action(ref.read(authRepositoryProvider));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.error;
      _info = result.message;
    });
  }

  void _submit() {
    final email = _email.text;
    final pw = _password.text;
    if (!email.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (pw.length < 8) {
      setState(() => _error = 'Use a password with at least 8 characters.');
      return;
    }
    _run((r) => _mode == _Mode.signIn ? r.signIn(email, pw) : r.signUp(email, pw));
  }

  void _forgot() {
    if (!_email.text.contains('@')) {
      setState(() => _error = 'Enter your email first, then tap Forgot password.');
      return;
    }
    _run((r) => r.resetPassword(_email.text));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final signIn = _mode == _Mode.signIn;
    return Scaffold(
      body: Stack(children: [
        const Positioned.fill(child: PageGlow()),
        SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(context.tokens.radiusCard)),
                      child: Icon(Icons.school_rounded, color: scheme.onPrimary, size: 30),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Learivo', style: text.displaySmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(signIn ? 'Sign in to your question bank.' : 'Create your account.', style: text.bodyLarge),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!, style: TextStyle(color: scheme.error)),
                    ),
                  if (_info != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_info!, style: TextStyle(color: scheme.primary)),
                    ),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(signIn ? 'Sign in' : 'Create account'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('google-signin'),
                    onPressed: _busy ? null : () => _run((r) => r.signInWithGoogle()),
                    icon: const Icon(Icons.login),
                    label: const Text('Continue with Google'),
                  ),
                  const SizedBox(height: 8),
                  if (signIn) TextButton(onPressed: _busy ? null : _forgot, child: const Text('Forgot password')),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _mode = signIn ? _Mode.signUp : _Mode.signIn;
                              _error = null;
                              _info = null;
                            }),
                    child: Text(signIn ? 'New here? Create an account' : 'Have an account? Sign in'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ]),
    );
  }
}

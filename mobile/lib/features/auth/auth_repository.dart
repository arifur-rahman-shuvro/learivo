import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/config.dart';

/// Result of an auth action: null error means success.
class AuthResult {
  const AuthResult.ok({this.message}) : error = null;
  const AuthResult.fail(this.error) : message = null;
  final String? error;
  final String? message;
  bool get isOk => error == null;
}

abstract class AuthRepository {
  /// Emits the signed-in user id (or null), starting with the current value.
  Stream<String?> userChanges();
  String? get currentUserId;
  String? get currentEmail;
  /// False for accounts made only through Google: they have no password, so password steps do not apply.
  bool get hasPassword;
  Future<AuthResult> signIn(String email, String password);
  Future<AuthResult> signUp(String email, String password);
  Future<AuthResult> resetPassword(String email);
  Future<void> signOut();

  /// Opens the phone's browser for Google sign-in. The session arrives later through the app link
  /// (app.learivo://auth-callback), which signs the student in; this only reports whether the browser opened.
  Future<AuthResult> signInWithGoogle();

  /// Permanently deletes the account and everything stored under it on the server. Asks for the
  /// password again, so someone holding an unlocked phone cannot do it by accident.
  Future<AuthResult> deleteAccount(String password);

  /// Checks the current password again, then sets the new one (same steps as the web app).
  Future<AuthResult> changePassword(String current, String next);

  /// Checks the password again, then asks the server to send a confirmation link to the new address.
  Future<AuthResult> changeEmail(String password, String newEmail);
}

class SupabaseAuthRepository implements AuthRepository {
  sb.GoTrueClient get _auth => sb.Supabase.instance.client.auth;

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  bool get hasPassword {
    final ids = _auth.currentUser?.identities;
    return ids == null || ids.isEmpty || ids.any((i) => i.provider == 'email');
  }

  @override
  Stream<String?> userChanges() async* {
    yield _auth.currentUser?.id;
    await for (final s in _auth.onAuthStateChange) {
      yield s.session?.user.id;
    }
  }

  @override
  Future<AuthResult> signIn(String email, String password) async {
    try {
      await _auth.signInWithPassword(email: email.trim(), password: password);
      return const AuthResult.ok();
    } on sb.AuthException catch (e) {
      return AuthResult.fail(e.message);
    } catch (_) {
      return const AuthResult.fail('Could not reach the server. Check your connection and try again.');
    }
  }

  @override
  Future<AuthResult> signUp(String email, String password) async {
    try {
      final res = await _auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: AppConfig.authRedirect,
      );
      if (res.session == null) {
        return const AuthResult.ok(message: 'Check your email to confirm your account, then sign in.');
      }
      return const AuthResult.ok();
    } on sb.AuthException catch (e) {
      return AuthResult.fail(e.message);
    } catch (_) {
      return const AuthResult.fail('Could not reach the server. Check your connection and try again.');
    }
  }

  @override
  Future<AuthResult> resetPassword(String email) async {
    try {
      await _auth.resetPasswordForEmail(email.trim(), redirectTo: AppConfig.authRedirect);
      return const AuthResult.ok(message: 'If that email has an account, a reset link is on its way.');
    } on sb.AuthException catch (e) {
      return AuthResult.fail(e.message);
    } catch (_) {
      return const AuthResult.fail('Could not reach the server. Check your connection and try again.');
    }
  }

  @override
  Future<AuthResult> signInWithGoogle() async {
    try {
      final opened = await _auth.signInWithOAuth(sb.OAuthProvider.google, redirectTo: AppConfig.authRedirect);
      if (!opened) return const AuthResult.fail('Could not open the browser. Try again.');
      return const AuthResult.ok(message: 'Finish signing in with Google in your browser, then come back to Learivo.');
    } on sb.AuthException catch (e) {
      return AuthResult.fail(e.message);
    } catch (_) {
      return const AuthResult.fail('Could not start Google sign-in. Check your connection and try again.');
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<AuthResult> deleteAccount(String password) async {
    final email = _auth.currentUser?.email;
    if (email == null) return const AuthResult.fail('Your session has ended. Sign in again.');
    const offline = AuthResult.fail('Could not reach the server. Check your connection and try again.');
    // Google-only accounts have no password; the signed-in session and the typed word DELETE are the check.
    if (hasPassword) {
      try {
        await _auth.signInWithPassword(email: email, password: password);
      } on sb.AuthException catch (e) {
        return AuthResult.fail(e.message.toLowerCase().contains('invalid login') ? 'That password is not correct.' : e.message);
      } catch (_) {
        return offline;
      }
    }
    try {
      await sb.Supabase.instance.client.rpc('delete_my_account');
    } on sb.PostgrestException catch (e) {
      return AuthResult.fail(e.message);
    } catch (_) {
      return offline;
    }
    try {
      await _auth.signOut(scope: sb.SignOutScope.local);
    } catch (_) {}
    return const AuthResult.ok();
  }

  @override
  Future<AuthResult> changePassword(String current, String next) async {
    final email = _auth.currentUser?.email;
    if (email == null) return const AuthResult.fail('Your session has ended. Sign in again.');
    const offline = AuthResult.fail('Could not reach the server. Check your connection and try again.');
    try {
      await _auth.signInWithPassword(email: email, password: current);
    } on sb.AuthException catch (e) {
      return AuthResult.fail(e.message.toLowerCase().contains('invalid login') ? 'Your current password is incorrect.' : e.message);
    } catch (_) {
      return offline;
    }
    try {
      await _auth.updateUser(sb.UserAttributes(password: next));
      return const AuthResult.ok(message: 'Password changed.');
    } on sb.AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('different') || m.contains('same')) {
        return const AuthResult.fail('Choose a password you have not used on this account.');
      }
      return AuthResult.fail(e.message);
    } catch (_) {
      return offline;
    }
  }

  @override
  Future<AuthResult> changeEmail(String password, String newEmail) async {
    final email = _auth.currentUser?.email;
    if (email == null) return const AuthResult.fail('Your session has ended. Sign in again.');
    final next = newEmail.trim();
    if (next.toLowerCase() == email.toLowerCase()) return const AuthResult.fail('That is already your email.');
    const offline = AuthResult.fail('Could not reach the server. Check your connection and try again.');
    try {
      await _auth.signInWithPassword(email: email, password: password);
    } on sb.AuthException catch (e) {
      return AuthResult.fail(e.message.toLowerCase().contains('invalid login') ? 'That password is not correct.' : e.message);
    } catch (_) {
      return offline;
    }
    try {
      await _auth.updateUser(sb.UserAttributes(email: next), emailRedirectTo: AppConfig.authRedirect);
      return const AuthResult.ok(message: 'Check your new email for a confirmation link. Your email changes after you tap it.');
    } on sb.AuthException catch (e) {
      return AuthResult.fail(emailChangeMessage(e.message));
    } catch (_) {
      return offline;
    }
  }
}

/// Same wording as the web app.
String emailChangeMessage(String raw) {
  final m = raw.toLowerCase();
  if (m.contains('rate limit') || m.contains('too many') || m.contains('seconds')) {
    return 'Too many requests. Wait a few minutes and try again.';
  }
  if (m.contains('invalid') && m.contains('email')) return 'Enter a valid email address.';
  if (m.contains('already') || m.contains('registered') || m.contains('exists')) {
    return 'That email cannot be used. Try a different address.';
  }
  return raw;
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => SupabaseAuthRepository());

/// Current user id; null when signed out.
final userIdProvider = StreamProvider<String?>((ref) => ref.watch(authRepositoryProvider).userChanges());

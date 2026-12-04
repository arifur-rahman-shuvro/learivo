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
  Future<AuthResult> signIn(String email, String password);
  Future<AuthResult> signUp(String email, String password);
  Future<AuthResult> resetPassword(String email);
  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  sb.GoTrueClient get _auth => sb.Supabase.instance.client.auth;

  @override
  String? get currentUserId => _auth.currentUser?.id;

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
  Future<void> signOut() => _auth.signOut();
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => SupabaseAuthRepository());

/// Current user id; null when signed out.
final userIdProvider = StreamProvider<String?>((ref) => ref.watch(authRepositoryProvider).userChanges());

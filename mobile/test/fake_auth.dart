import 'dart:async';

import 'package:learivo/features/auth/auth_repository.dart';

class FakeAuth implements AuthRepository {
  FakeAuth({this.user});
  String? user;
  final _c = StreamController<String?>.broadcast();
  final calls = <String>[];

  String? email = 'student@example.com';
  bool googleOnly = false;
  @override
  bool get hasPassword => !googleOnly;
  String deletePassword = 'right-password';
  String currentPassword = 'right-password';
  @override
  String? get currentUserId => user;
  @override
  String? get currentEmail => user == null ? null : email;
  @override
  Stream<String?> userChanges() async* {
    yield user;
    yield* _c.stream;
  }

  @override
  Future<AuthResult> signIn(String email, String password) async {
    calls.add('signIn:$email');
    if (password == 'wrong-password') return const AuthResult.fail('Invalid login credentials');
    user = 'u1';
    _c.add(user);
    return const AuthResult.ok();
  }

  @override
  Future<AuthResult> signUp(String email, String password) async {
    calls.add('signUp:$email');
    return const AuthResult.ok(message: 'Check your email to confirm your account, then sign in.');
  }

  @override
  Future<AuthResult> resetPassword(String email) async {
    calls.add('reset:$email');
    return const AuthResult.ok(message: 'If that email has an account, a reset link is on its way.');
  }

  @override
  Future<AuthResult> signInWithGoogle() async {
    calls.add('google');
    return const AuthResult.ok(message: 'Finish signing in with Google in your browser, then come back to Learivo.');
  }

  @override
  Future<void> signOut() async {
    user = null;
    _c.add(null);
  }

  @override
  Future<AuthResult> deleteAccount(String password) async {
    calls.add('delete');
    if (hasPassword && password != deletePassword) return const AuthResult.fail('That password is not correct.');
    user = null;
    _c.add(null);
    return const AuthResult.ok();
  }

  @override
  Future<AuthResult> changePassword(String current, String next) async {
    calls.add('change:$next');
    if (current != currentPassword) return const AuthResult.fail('Your current password is incorrect.');
    currentPassword = next;
    return const AuthResult.ok(message: 'Password changed.');
  }

  @override
  Future<AuthResult> changeEmail(String password, String newEmail) async {
    calls.add('email:$newEmail');
    if (newEmail.trim().toLowerCase() == email!.toLowerCase()) return const AuthResult.fail('That is already your email.');
    if (password != currentPassword) return const AuthResult.fail('That password is not correct.');
    return const AuthResult.ok(message: 'Check your new email for a confirmation link. Your email changes after you tap it.');
  }
}

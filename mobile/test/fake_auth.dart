import 'dart:async';

import 'package:learivo/features/auth/auth_repository.dart';

class FakeAuth implements AuthRepository {
  FakeAuth({String? user}) : _user = user;
  String? _user;
  final _c = StreamController<String?>.broadcast();
  final calls = <String>[];

  @override
  String? get currentUserId => _user;
  @override
  Stream<String?> userChanges() async* {
    yield _user;
    yield* _c.stream;
  }

  @override
  Future<AuthResult> signIn(String email, String password) async {
    calls.add('signIn:$email');
    if (password == 'wrong-password') return const AuthResult.fail('Invalid login credentials');
    _user = 'u1';
    _c.add(_user);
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
  Future<void> signOut() async {
    _user = null;
    _c.add(null);
  }
}

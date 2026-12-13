import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/error/result.dart';
import '../domain/session.dart';

class AuthController extends Notifier<Session?> {
  @override
  Session? build() => ref.watch(authRepositoryProvider).session;

  Future<Result<Session>> signInWithPassword(String email, String password) async {
    final result = await ref.read(signInProvider).withPassword(email: email, password: password);
    if (result case Success<Session>(:final value)) state = value;
    return result;
  }

  Future<Result<Session>> signInWithToken(String token) async {
    final result = await ref.read(signInProvider).withToken(token);
    if (result case Success<Session>(:final value)) state = value;
    return result;
  }

  Future<Result<Session>> register(String email, String password) async {
    final result = await ref.read(signInProvider).register(email: email, password: password);
    if (result case Success<Session>(:final value)) state = value;
    return result;
  }

  void signOut() {
    ref.read(authRepositoryProvider).logout();
    state = null;
  }
}

final authControllerProvider = NotifierProvider<AuthController, Session?>(AuthController.new);

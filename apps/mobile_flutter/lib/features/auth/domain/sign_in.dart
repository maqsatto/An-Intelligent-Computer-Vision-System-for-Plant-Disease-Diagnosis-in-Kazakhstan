import '../../../core/error/result.dart';
import 'auth_repository.dart';
import 'session.dart';

/// One entry point for both credential and development-token sign-in.
class SignIn {
  const SignIn(this._repository);

  final AuthRepository _repository;

  Future<Result<Session>> withPassword({required String email, required String password}) =>
      _repository.login(email: email, password: password);

  Future<Result<Session>> register({
    required String email,
    required String password,
    String? displayName,
  }) =>
      _repository.register(email: email, password: password, displayName: displayName);

  Future<Result<Session>> withToken(String token) => _repository.loginWithToken(token);
}

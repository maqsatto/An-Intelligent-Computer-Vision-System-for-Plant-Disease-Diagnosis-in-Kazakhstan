import '../../../core/error/result.dart';
import 'session.dart';

abstract interface class AuthRepository {
  Session? get session;

  Future<Result<Session>> login({required String email, required String password});

  Future<Result<Session>> register({
    required String email,
    required String password,
    String? displayName,
  });

  Future<Result<Session>> loginWithToken(String token);

  void logout();
}

import '../../../core/http/api_client.dart';
import '../../../core/error/result.dart';
import '../domain/auth_repository.dart';
import '../domain/session.dart';

/// Mutable token shared with [ApiClient]; the token stays in memory only.
class TokenHolder {
  String? value;
}

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._api, this._tokens);

  final ApiClient _api;
  final TokenHolder _tokens;
  Session? _session;

  @override
  Session? get session => _session;

  @override
  Future<Result<Session>> login({required String email, required String password}) async {
    final result = await guardResult(() async {
      final json = await _api.postJson('/v1/auth/login', {'email': email, 'password': password});
      return Session.fromTokenJson(json);
    });
    return _remember(result);
  }

  @override
  Future<Result<Session>> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final result = await guardResult(() async {
      final json = await _api.postJson('/v1/auth/register', {
        'email': email,
        'password': password,
        'display_name': displayName,
      });
      return Session.fromTokenJson(json);
    });
    return _remember(result);
  }

  @override
  Future<Result<Session>> loginWithToken(String token) async {
    final previous = _tokens.value;
    _tokens.value = token.trim();
    final result = await guardResult(() async {
      final me = await _api.get('/v1/me');
      return Session(
        token: token.trim(),
        expiresIn: 0,
        account: Account.fromJson(me),
      );
    });
    if (result.failureOrNull != null) _tokens.value = previous;
    return _remember(result);
  }

  @override
  void logout() {
    _tokens.value = null;
    _session = null;
  }

  Result<Session> _remember(Result<Session> result) {
    if (result case Success<Session>(:final value)) {
      _session = value;
      _tokens.value = value.token;
    }
    return result;
  }
}

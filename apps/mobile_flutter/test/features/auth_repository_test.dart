import 'dart:convert';

import 'package:agrovision/core/error/failure.dart';
import 'package:agrovision/core/http/api_client.dart';
import 'package:agrovision/features/auth/data/auth_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonRes(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  test('login stores the bearer and returns the account', () async {
    final holder = TokenHolder();
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/auth/login');
      return jsonRes({
        'access_token': 'token-1',
        'expires_in': 3600,
        'account': {'id': 'acc-1', 'display_name': 'Мақсат'},
      });
    });
    final repo = AuthRepositoryImpl(
      ApiClient(origin: 'http://test', client: client, tokenProvider: () => holder.value),
      holder,
    );

    final result = await repo.login(email: 'a@b.kz', password: 'secret123');
    expect(result.valueOrNull?.account.displayName, 'Мақсат');
    expect(holder.value, 'token-1');
    expect(repo.session?.token, 'token-1');
  });

  test('invalid credentials become UnauthorizedFailure', () async {
    final holder = TokenHolder();
    final client = MockClient(
      (request) async => jsonRes({'code': 'invalid_credentials', 'message': 'Неверный пароль'}, 401),
    );
    final repo = AuthRepositoryImpl(
      ApiClient(origin: 'http://test', client: client, tokenProvider: () => holder.value),
      holder,
    );

    final result = await repo.login(email: 'a@b.kz', password: 'bad');
    expect(result.failureOrNull, isA<UnauthorizedFailure>());
    expect(holder.value, isNull);
  });

  test('registration stores the bearer and returns the account', () async {
    final holder = TokenHolder();
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/auth/register');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['email'], 'new@example.kz');
      expect(body['display_name'], isNull);
      return jsonRes({
        'access_token': 'token-2',
        'expires_in': 3600,
        'account': {'id': 'acc-3', 'display_name': null},
      });
    });
    final repo = AuthRepositoryImpl(
      ApiClient(origin: 'http://test', client: client, tokenProvider: () => holder.value),
      holder,
    );

    final result = await repo.register(email: 'new@example.kz', password: 'password123');
    expect(result.valueOrNull?.account.id, 'acc-3');
    expect(holder.value, 'token-2');
  });

  test('development token is validated through /v1/me and kept', () async {
    final holder = TokenHolder();
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/me');
      expect(request.headers['Authorization'], 'Bearer demo-token');
      return jsonRes({'id': 'acc-2', 'display_name': null});
    });
    final repo = AuthRepositoryImpl(
      ApiClient(origin: 'http://test', client: client, tokenProvider: () => holder.value),
      holder,
    );

    final result = await repo.loginWithToken('demo-token');
    expect(result.valueOrNull?.account.id, 'acc-2');
    expect(holder.value, 'demo-token');
  });

  test('a rejected development token is rolled back', () async {
    final holder = TokenHolder()..value = 'previous';
    final client = MockClient(
      (request) async => jsonRes({'code': 'unauthorized', 'message': 'Токен истёк'}, 401),
    );
    final repo = AuthRepositoryImpl(
      ApiClient(origin: 'http://test', client: client, tokenProvider: () => holder.value),
      holder,
    );

    final result = await repo.loginWithToken('expired');
    expect(result.failureOrNull, isA<UnauthorizedFailure>());
    expect(holder.value, 'previous');
  });
}

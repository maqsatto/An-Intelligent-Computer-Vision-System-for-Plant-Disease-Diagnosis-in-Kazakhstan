// ignore_for_file: prefer_initializing_formals
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../error/failure.dart';
import '../error/result.dart';

/// HTTP failure with the server's error envelope decoded.
class ApiException implements Exception {
  const ApiException(this.status, this.code, this.message, {this.retryAfter});

  final int status;
  final String code;
  final String message;
  final Duration? retryAfter;

  Failure toFailure() => switch (status) {
        401 || 403 => UnauthorizedFailure(message),
        429 => RateLimitedFailure(message, retryAfter: retryAfter),
        _ => ServerFailure(status, code, message),
      };

  @override
  String toString() => '$status $code: $message';
}

/// Thin transport. Knows HTTP and JSON only; no domain types.
class ApiClient {
  ApiClient({
    required String origin,
    String? Function()? tokenProvider,
    http.Client? client,
    Duration timeout = const Duration(seconds: 30),
  })  : origin = origin.replaceAll(RegExp(r'/+$'), ''),
        _tokenProvider = tokenProvider,
        _client = client ?? http.Client(),
        _timeout = timeout;

  final String origin;
  final String? Function()? _tokenProvider;
  final http.Client _client;
  final Duration _timeout;

  Map<String, String> _headers({Map<String, String>? extra, bool json = false}) => {
        if (json) 'Content-Type': 'application/json',
        if (_tokenProvider?.call() case final token?) 'Authorization': 'Bearer $token',
        ...?extra,
      };

  Future<Map<String, dynamic>> get(String path) => _send(
        _client.get(Uri.parse('$origin$path'), headers: _headers()),
      );

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body, {
    Map<String, String>? headers,
  }) =>
      _send(
        _client.post(
          Uri.parse('$origin$path'),
          headers: _headers(extra: headers, json: true),
          body: jsonEncode(body),
        ),
      );

  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required List<int> fileBytes,
    required String filename,
    Map<String, String> fields = const {},
    Map<String, String>? headers,
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse('$origin$path'))
      ..headers.addAll(_headers(extra: headers))
      ..fields.addAll(fields)
      ..files.add(http.MultipartFile.fromBytes('file', fileBytes, filename: filename));
    try {
      final streamed = await _client.send(request).timeout(_timeout);
      return await _send(http.Response.fromStream(streamed));
    } on TimeoutException {
      throw const TimeoutFailure();
    } on http.ClientException {
      throw const NetworkFailure();
    } on SocketException {
      throw const NetworkFailure();
    }
  }

  Future<void> delete(String path) async {
    await _send(_client.delete(Uri.parse('$origin$path'), headers: _headers()));
  }

  Future<Map<String, dynamic>> _send(Future<http.Response> responseFuture) async {
    final http.Response response;
    try {
      response = await responseFuture.timeout(_timeout);
    } on TimeoutException {
      throw const TimeoutFailure();
    } on SocketException {
      throw const NetworkFailure();
    } on http.ClientException {
      throw const NetworkFailure();
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.bodyBytes.isEmpty) return const {};
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) return decoded;
      throw const FormatException('unexpected json');
    }

    var code = 'http_error';
    var message = 'Сервис временно недоступен.';
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is Map<String, dynamic>) {
        code = body['code'] as String? ?? code;
        message = body['message'] as String? ?? message;
      }
    } on FormatException {
      // keep the generic message
    }
    throw ApiException(response.statusCode, code, message, retryAfter: _retryAfter(response));
  }

  static Duration? _retryAfter(http.Response response) {
    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    return seconds == null ? null : Duration(seconds: seconds);
  }
}

/// Run a data-layer call and convert every transport/format problem into a [Failure].
Future<Result<T>> guardResult<T>(Future<T> Function() run) async {
  try {
    return Success(await run());
  } on Failure catch (failure) {
    return FailureResult(failure);
  } on ApiException catch (error) {
    return FailureResult(error.toFailure());
  } on FormatException {
    return const FailureResult(ValidationFailure('Сервер вернул неожиданный ответ.'));
  } on Exception {
    return const FailureResult(UnknownFailure());
  }
}

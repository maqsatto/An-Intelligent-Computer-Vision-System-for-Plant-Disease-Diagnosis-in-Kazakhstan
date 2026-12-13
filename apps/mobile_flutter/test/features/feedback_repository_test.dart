import 'dart:convert';

import 'package:agrovision/core/error/failure.dart';
import 'package:agrovision/core/http/api_client.dart';
import 'package:agrovision/features/diagnosis/data/server/server_feedback_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonRes(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  test('feedback sends helpful, suspected_error and note', () async {
    late Map<String, dynamic> body;
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/v1/assessments/a-1/feedback');
      expect(request.headers['Authorization'], 'Bearer token-1');
      body = jsonDecode(request.body) as Map<String, dynamic>;
      return jsonRes({
        'id': 'f-1',
        'assessment_id': 'a-1',
        'helpful': false,
        'suspected_error': true,
        'note': 'не тот лист',
        'created_at': '2026-12-13T09:00:00+00:00',
      });
    });
    final repo = ServerFeedbackRepository(
      ApiClient(origin: 'http://test', client: client, tokenProvider: () => 'token-1'),
    );

    final result = await repo.submit(
      assessmentId: 'a-1',
      helpful: false,
      suspectedError: true,
      note: 'не тот лист',
    );
    expect(result.isSuccess, isTrue);
    expect(body, {'helpful': false, 'suspected_error': true, 'note': 'не тот лист'});
  });

  test('an expired session is a failure with a readable reason', () async {
    final client = MockClient(
      (request) async => jsonRes({'code': 'unauthorized', 'message': 'Нужно войти'}, 401),
    );
    final repo = ServerFeedbackRepository(ApiClient(origin: 'http://test', client: client));

    final result = await repo.submit(assessmentId: 'a-1', helpful: true);
    expect(result.failureOrNull, isA<UnauthorizedFailure>());
  });
}

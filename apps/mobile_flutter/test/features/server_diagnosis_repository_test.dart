import 'dart:convert';
import 'dart:typed_data';

import 'package:agrovision/core/error/failure.dart';
import 'package:agrovision/core/http/api_client.dart';
import 'package:agrovision/features/catalog/domain/catalog_repository.dart';
import 'package:agrovision/features/diagnosis/data/server/server_diagnosis_repository.dart';
import 'package:agrovision/features/diagnosis/domain/diagnosis.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeConditions implements ConditionCatalog {
  @override
  Future<ConditionInfo?> info(String key) async => const ConditionInfo(name: 'Фитофтороз');
}

http.Response jsonRes(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> completedAssessment() => {
      'id': 'a-1',
      'status': 'completed',
      'model': {'version': 'test-kz'},
      'result': {
        'model_status': 'confident',
        'outcome': 'predicted',
        'candidates': [
          {
            'class_id': 'potato__late_blight',
            'crop_id': 'potato',
            'condition_id': 'late_blight',
            'score': 0.91,
          },
        ],
        'quality': {
          'status': 'warning',
          'flags': ['dark'],
        },
        'attention_image': null,
      },
    };

void main() {
  late List<String> paths;
  late int observations;
  late bool failNextPoll;

  ServerDiagnosisRepository repository({int status = 200}) {
    paths = [];
    observations = 0;
    failNextPoll = false;
    final client = MockClient((request) async {
      paths.add('${request.method} ${request.url.path}');
      final path = request.url.path;
      if (path == '/v1/observations') {
        observations++;
        return jsonRes({'id': 'o-1'});
      }
      if (path == '/v1/observations/o-1/photos') {
        return jsonRes({'id': 'p-1'});
      }
      if (path == '/v1/assessments') {
        expect(request.headers['Idempotency-Key'], isNotEmpty);
        return jsonRes({'id': 'a-1', 'status': 'queued'});
      }
      if (path == '/v1/assessments/a-1') {
        if (failNextPoll) {
          failNextPoll = false;
          return jsonRes({'code': 'busy', 'message': 'busy'}, 500);
        }
        return jsonRes(completedAssessment());
      }
      return jsonRes({'code': 'not_found', 'message': 'no route'}, 404);
    });
    return ServerDiagnosisRepository(
      ApiClient(origin: 'http://test', client: client),
      _FakeConditions(),
      sleep: (_) async {},
    );
  }

  final photo = LeafPhoto(bytes: Uint8List.fromList(List.filled(32, 7)));

  test('runs observation, photo, assessment, poll', () async {
    final repo = repository();
    final result = await repo.diagnose(photo: photo, cropId: 'potato');
    final diagnosis = result.valueOrNull;
    expect(diagnosis, isNotNull, reason: '${result.failureOrNull}');
    expect(diagnosis!.status, DiagnosisStatus.confident);
    expect(diagnosis.best!.conditionId, 'late_blight');
    expect(diagnosis.best!.probability, closeTo(0.91, 0.0001));
    expect(diagnosis.qualityFlags, ['dark']);
    expect(diagnosis.assessmentId, 'a-1');
    expect(paths, [
      'POST /v1/observations',
      'POST /v1/observations/o-1/photos',
      'POST /v1/assessments',
      'GET /v1/assessments/a-1',
    ]);
  });

  test('retry reuses observation and photo ids', () async {
    final repo = repository();
    failNextPoll = true;
    final first = await repo.diagnose(photo: photo, cropId: 'potato');
    expect(first.valueOrNull, isNull);
    expect(first.failureOrNull, isA<ServerFailure>());

    final second = await repo.diagnose(photo: photo, cropId: 'potato');
    expect(second.valueOrNull, isNotNull);
    expect(observations, 1, reason: 'a lost response must not duplicate the observation');
    expect(paths.where((p) => p == 'POST /v1/observations/o-1/photos').length, 1);
  });

  test('401 becomes UnauthorizedFailure', () async {
    final client = MockClient((request) async => http.Response(
          jsonEncode({'code': 'unauthorized', 'message': 'Нужно войти'}),
          401,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ));
    final repo = ServerDiagnosisRepository(
      ApiClient(origin: 'http://test', client: client),
      _FakeConditions(),
      sleep: (_) async {},
    );
    final result = await repo.diagnose(photo: photo, cropId: 'potato');
    expect(result.failureOrNull, isA<UnauthorizedFailure>());
  });

  test('unknown crop is passed through as auto only when empty', () async {
    final repo = repository();
    final result = await repo.diagnose(photo: photo);
    expect(result.valueOrNull, isNotNull);
    expect(paths.first, 'POST /v1/observations');
  });

  test('queued retry reuses the stored client ids', () async {
    String? observationBody;
    String? idempotencyKey;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/v1/observations') {
        observationBody = request.body;
        return jsonRes({'id': 'o-9'});
      }
      if (path == '/v1/observations/o-9/photos') return jsonRes({'id': 'p-9'});
      if (path == '/v1/assessments') {
        idempotencyKey = request.headers['Idempotency-Key'];
        return jsonRes({'id': 'a-9', 'status': 'queued'});
      }
      if (path == '/v1/assessments/a-9') return jsonRes(completedAssessment());
      return jsonRes({'code': 'not_found', 'message': 'no route'}, 404);
    });
    final repo = ServerDiagnosisRepository(
      ApiClient(origin: 'http://test', client: client),
      _FakeConditions(),
      sleep: (_) async {},
    );

    final result = await repo.diagnose(
      photo: photo,
      cropId: 'potato',
      ids: const ClientIds(
        observationId: 'obs-fixed',
        photoId: 'photo-fixed',
        idempotencyKey: 'key-fixed',
      ),
    );

    expect(result.valueOrNull, isNotNull);
    final body = jsonDecode(observationBody!) as Map<String, dynamic>;
    expect(body['client_observation_id'], 'obs-fixed');
    expect(idempotencyKey, 'key-fixed');
  });
}

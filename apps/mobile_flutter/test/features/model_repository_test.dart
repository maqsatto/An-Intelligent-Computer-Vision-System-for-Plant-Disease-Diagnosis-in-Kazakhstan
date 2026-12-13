import 'dart:convert';

import 'package:agrovision/core/error/failure.dart';
import 'package:agrovision/core/http/api_client.dart';
import 'package:agrovision/features/model/data/server_model_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonRes(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  test('maps the model card', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/model');
      return jsonRes({
        'name': 'KZ ensemble',
        'version': 'kz-v2',
        'architecture': 'convnext+swin+vit',
        'trained_on': 'PlantVillage + PlantWild + PlantDoc',
        'metrics': {
          'test': {'acc': 0.99},
        },
        'benchmark': [
          {'run': 'w2_convnext', 'field_acc': 0.754},
        ],
        'thresholds': {'confident': 0.9},
        'limitations': ['нет фото из Казахстана'],
        'can_explain': true,
        'crops': [
          {
            'id': 'potato',
            'name': 'Картофель',
            'conditions': [
              {
                'label': 'potato__late_blight',
                'crop': 'potato',
                'crop_name': 'Картофель',
                'condition': 'late_blight',
                'condition_name': 'Фитофтороз',
                'healthy': false,
              },
            ],
          },
        ],
      });
    });
    final repo = ServerModelRepository(ApiClient(origin: 'http://test', client: client));

    final model = (await repo.load()).valueOrNull;
    expect(model, isNotNull);
    expect(model!.version, 'kz-v2');
    expect(model.canExplain, isTrue);
    expect(model.thresholds['confident'], 0.9);
    expect(model.limitations.single, contains('Казахстан'));
    expect(model.benchmarkFieldAccuracy(model.benchmark.single), 0.754);
    expect(model.crops.single.conditions.single.conditionName, 'Фитофтороз');
  });

  test('a missing bundle is reported, not hidden', () async {
    final client = MockClient(
      (request) async => jsonRes({'code': 'model_unavailable', 'message': 'KZ-модель не настроена'}, 503),
    );
    final repo = ServerModelRepository(ApiClient(origin: 'http://test', client: client));

    final result = await repo.load();
    expect(result.failureOrNull, isA<ServerFailure>());
    expect(result.failureOrNull?.message, contains('не настроена'));
  });
}

import 'dart:convert';

import 'package:agrovision/core/error/failure.dart';
import 'package:agrovision/core/http/api_client.dart';
import 'package:agrovision/features/weather/data/server_weather_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonRes(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

const _payload = {
  'source': 'open-meteo',
  'fetched_at': '2026-12-13T09:00:00+00:00',
  'location': {'lat': 43.2, 'lon': 77.0, 'precision': 0.1},
  'facts': {
    't_mean_48h': 18.4,
    'rh_mean_48h': 72.1,
    'wet_hours_48h': 6,
    'rain_next_24h_mm': 0.4,
    'wind_max_next_24h_ms': 3.8,
  },
  'risks': {
    'late_blight': {
      'level': 'medium',
      'temperature_ok': true,
      'humidity_ok': false,
      'why': 'cool and wet',
      'source': 'TODO',
    },
  },
  'spray_ok': true,
  'rules_version': 1,
  'experimental': true,
};

void main() {
  test('maps the risk response', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/risk');
      expect(request.url.queryParameters['crop'], 'potato');
      return jsonRes(_payload);
    });
    final repo = ServerWeatherRepository(ApiClient(origin: 'http://test', client: client));

    final risk = (await repo.risk(lat: 43.24, lon: 76.95, cropId: 'potato')).valueOrNull;
    expect(risk, isNotNull);
    expect(risk!.facts.temperatureMean, 18.4);
    expect(risk.facts.wetHours, 6);
    expect(risk.risks['late_blight']!.level, 'medium');
    expect(risk.sprayOk, isTrue);
    expect(risk.point.lat, 43.2);
  });

  test('an outage is a failure, not fake weather', () async {
    final client = MockClient(
      (request) async => jsonRes({'code': 'weather_unavailable', 'message': 'Погодный сервис недоступен'}, 503),
    );
    final repo = ServerWeatherRepository(ApiClient(origin: 'http://test', client: client));

    final result = await repo.risk(lat: 43.2, lon: 76.9, cropId: 'potato');
    expect(result.failureOrNull, isA<ServerFailure>());
  });
}

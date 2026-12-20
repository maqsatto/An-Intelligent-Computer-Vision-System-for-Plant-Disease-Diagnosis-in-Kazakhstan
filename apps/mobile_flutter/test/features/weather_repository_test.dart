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
  'history': {
    'days': 7,
    'rain_7d_mm': 12.4,
    'rain_14d_mm': 20.1,
    'wet_days_7d': 4,
    'wet_hours_7d': 31,
    'mean_t_7d': 17.2,
  },
  'forecast': [
    {
      'date': '2026-12-13',
      't_mean': 18.4,
      'rh_mean': 72.1,
      'wet_hours': 6,
      'rain_mm': 1.2,
      'risks': {'late_blight': 'high'},
    },
    {
      'date': '2026-12-14',
      't_mean': 16.0,
      'rh_mean': 65.0,
      'wet_hours': 2,
      'rain_mm': 0.0,
      'risks': {'late_blight': 'medium'},
    },
    {
      'date': '2026-12-15',
      't_mean': 22.0,
      'rh_mean': 50.0,
      'wet_hours': 0,
      'rain_mm': 0.0,
      'risks': {'late_blight': 'low'},
    },
  ],
  'risks': {
    'late_blight': {
      'level': 'high',
      'current_level': 'medium',
      'season_pressure': 0.71,
      'favorable_days_7d': 5,
      'days_with_data_7d': 7,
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
    expect(risk.risks['late_blight']!.level, 'high');
    expect(risk.risks['late_blight']!.currentLevel, 'medium');
    expect(risk.risks['late_blight']!.favorableDays7d, 5);
    expect(risk.history?.rain7d, 12.4);
    expect(risk.history?.wetDays7d, 4);
    expect(risk.forecast.map((day) => day.risks['late_blight']).toList(), ['high', 'medium', 'low']);
    expect(risk.forecast.first.date, '2026-12-13');
    expect(risk.forecast[2].rainMm, 0.0);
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

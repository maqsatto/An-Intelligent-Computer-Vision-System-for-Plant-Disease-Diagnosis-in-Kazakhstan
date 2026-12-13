import '../../../core/error/result.dart';
import '../../../core/http/api_client.dart';
import '../domain/weather_risk.dart';

class ServerWeatherRepository implements WeatherRepository {
  ServerWeatherRepository(this._api);

  final ApiClient _api;

  @override
  Future<Result<WeatherRisk>> risk({
    required double lat,
    required double lon,
    required String cropId,
  }) =>
      guardResult(() async {
        final json = await _api.get('/v1/risk?lat=$lat&lon=$lon&crop=${Uri.encodeQueryComponent(cropId)}');
        final facts = json['facts'] as Map<String, dynamic>? ?? const {};
        final location = json['location'] as Map<String, dynamic>? ?? const {};
        return WeatherRisk(
          source: json['source'] as String? ?? 'open-meteo',
          fetchedAt: DateTime.tryParse(json['fetched_at'] as String? ?? '') ?? DateTime.now(),
          point: GeoPoint(
            (location['lat'] as num?)?.toDouble() ?? lat,
            (location['lon'] as num?)?.toDouble() ?? lon,
          ),
          facts: WeatherFacts(
            temperatureMean: (facts['t_mean_48h'] as num?)?.toDouble(),
            humidityMean: (facts['rh_mean_48h'] as num?)?.toDouble(),
            wetHours: (facts['wet_hours_48h'] as num?)?.toInt() ?? 0,
            rainNext24h: (facts['rain_next_24h_mm'] as num?)?.toDouble(),
            windMaxNext24h: (facts['wind_max_next_24h_ms'] as num?)?.toDouble(),
          ),
          risks: {
            for (final entry in (json['risks'] as Map<String, dynamic>? ?? const {}).entries)
              entry.key: ConditionRisk(
                level: (entry.value as Map<String, dynamic>)['level'] as String? ?? 'low',
                temperatureOk: (entry.value as Map<String, dynamic>)['temperature_ok'] as bool? ?? false,
                humidityOk: (entry.value as Map<String, dynamic>)['humidity_ok'] as bool? ?? false,
                why: (entry.value as Map<String, dynamic>)['why'] as String?,
                source: (entry.value as Map<String, dynamic>)['source'] as String?,
              ),
          },
          sprayOk: json['spray_ok'] as bool? ?? false,
          experimental: json['experimental'] as bool? ?? true,
        );
      });
}

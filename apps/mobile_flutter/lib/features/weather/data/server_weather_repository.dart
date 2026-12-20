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
        final history = json['history'] as Map<String, dynamic>?;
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
          history: history == null
              ? null
              : WeatherHistory(
                  days: (history['days'] as num?)?.toInt() ?? 0,
                  rain7d: (history['rain_7d_mm'] as num?)?.toDouble() ?? 0,
                  rain14d: (history['rain_14d_mm'] as num?)?.toDouble() ?? 0,
                  wetDays7d: (history['wet_days_7d'] as num?)?.toInt() ?? 0,
                  wetHours7d: (history['wet_hours_7d'] as num?)?.toInt() ?? 0,
                  meanTemperature7d: (history['mean_t_7d'] as num?)?.toDouble(),
                ),
          forecast: [
            for (final day in (json['forecast'] as List? ?? []).cast<Map<String, dynamic>>())
              WeatherForecastDay(
                date: day['date'] as String? ?? '',
                temperatureMean: (day['t_mean'] as num?)?.toDouble(),
                humidityMean: (day['rh_mean'] as num?)?.toDouble(),
                wetHours: (day['wet_hours'] as num?)?.toInt() ?? 0,
                rainMm: (day['rain_mm'] as num?)?.toDouble() ?? 0,
                risks: {
                  for (final entry in (day['risks'] as Map<String, dynamic>? ?? const {}).entries)
                    entry.key: entry.value as String? ?? 'low',
                },
              ),
          ],
          risks: {
            for (final entry in (json['risks'] as Map<String, dynamic>? ?? const {}).entries)
              entry.key: ConditionRisk(
                level: (entry.value as Map<String, dynamic>)['level'] as String? ?? 'low',
                currentLevel: (entry.value as Map<String, dynamic>)['current_level'] as String?,
                seasonPressure:
                    ((entry.value as Map<String, dynamic>)['season_pressure'] as num?)?.toDouble(),
                favorableDays7d:
                    ((entry.value as Map<String, dynamic>)['favorable_days_7d'] as num?)?.toInt(),
                daysWithData7d:
                    ((entry.value as Map<String, dynamic>)['days_with_data_7d'] as num?)?.toInt(),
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

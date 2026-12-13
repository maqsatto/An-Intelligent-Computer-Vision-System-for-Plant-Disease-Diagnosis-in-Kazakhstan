import '../../../core/error/result.dart';

class GeoPoint {
  const GeoPoint(this.lat, this.lon);

  final double lat;
  final double lon;
}

class WeatherFacts {
  const WeatherFacts({
    this.temperatureMean,
    this.humidityMean,
    this.wetHours = 0,
    this.rainNext24h,
    this.windMaxNext24h,
  });

  final double? temperatureMean;
  final double? humidityMean;
  final int wetHours;
  final double? rainNext24h;
  final double? windMaxNext24h;
}

class ConditionRisk {
  const ConditionRisk({
    required this.level,
    required this.temperatureOk,
    required this.humidityOk,
    this.why,
    this.source,
  });

  /// `low`, `medium` or `high`.
  final String level;
  final bool temperatureOk;
  final bool humidityOk;
  final String? why;
  final String? source;

  String get label => switch (level) {
        'high' => 'высокий',
        'medium' => 'умеренный',
        'low' => 'низкий',
        _ => level,
      };
}

class WeatherRisk {
  const WeatherRisk({
    required this.source,
    required this.fetchedAt,
    required this.point,
    required this.facts,
    required this.risks,
    required this.sprayOk,
    required this.experimental,
  });

  final String source;
  final DateTime fetchedAt;
  final GeoPoint point;
  final WeatherFacts facts;
  final Map<String, ConditionRisk> risks;
  final bool sprayOk;
  final bool experimental;
}

abstract interface class WeatherRepository {
  Future<Result<WeatherRisk>> risk({required double lat, required double lon, required String cropId});
}

abstract interface class LocationService {
  /// Returns null when permission is denied or no fix is available; never throws.
  Future<GeoPoint?> current();
}

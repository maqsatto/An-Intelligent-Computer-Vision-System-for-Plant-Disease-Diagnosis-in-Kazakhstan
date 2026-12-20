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
    this.currentLevel,
    this.seasonPressure,
    this.favorableDays7d,
    this.daysWithData7d,
    this.why,
    this.source,
  });

  /// `low`, `medium` or `high` — combined current + season.
  final String level;
  final String? currentLevel;
  final double? seasonPressure;
  final int? favorableDays7d;
  final int? daysWithData7d;
  final bool temperatureOk;
  final bool humidityOk;
  final String? why;
  final String? source;

  String get label => _levelLabel(level);
  String get currentLabel => currentLevel == null ? label : _levelLabel(currentLevel!);

  static String _levelLabel(String value) => switch (value) {
        'high' => 'высокий',
        'medium' => 'умеренный',
        'low' => 'низкий',
        _ => value,
      };
}

class WeatherHistory {
  const WeatherHistory({
    required this.days,
    required this.rain7d,
    required this.rain14d,
    required this.wetDays7d,
    required this.wetHours7d,
    this.meanTemperature7d,
  });

  final int days;
  final double rain7d;
  final double rain14d;
  final int wetDays7d;
  final int wetHours7d;
  final double? meanTemperature7d;
}

class WeatherForecastDay {
  const WeatherForecastDay({
    required this.date,
    required this.temperatureMean,
    required this.humidityMean,
    required this.wetHours,
    required this.rainMm,
    required this.risks,
  });

  final String date;
  final double? temperatureMean;
  final double? humidityMean;
  final int wetHours;
  final double rainMm;
  final Map<String, String> risks;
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
    this.history,
    this.forecast = const [],
  });

  final String source;
  final DateTime fetchedAt;
  final GeoPoint point;
  final WeatherFacts facts;
  final WeatherHistory? history;
  final List<WeatherForecastDay> forecast;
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

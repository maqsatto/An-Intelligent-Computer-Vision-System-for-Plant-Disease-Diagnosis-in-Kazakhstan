import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../diagnosis/domain/diagnosis.dart';
import '../domain/settings_repository.dart';

/// Small JSON file in the app support directory; survives restarts, no secrets.
class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl(this._file, this._mode, this._apiOrigin, this._weatherPoint);

  final File _file;
  DiagnosisMode _mode;
  String? _apiOrigin;
  ({double lat, double lon})? _weatherPoint;

  static Future<SettingsRepositoryImpl> open() async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/settings.json');
    var mode = DiagnosisMode.server;
    String? apiOrigin;
    ({double lat, double lon})? weatherPoint;
    try {
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map) {
          if (json['mode'] == 'onDevice') mode = DiagnosisMode.onDevice;
          final origin = json['api_origin'];
          if (origin is String && origin.isNotEmpty) apiOrigin = origin;
          final lat = json['weather_lat'];
          final lon = json['weather_lon'];
          if (lat is num && lon is num) weatherPoint = (lat: lat.toDouble(), lon: lon.toDouble());
        }
      }
    } on Exception {
      // a broken settings file falls back to the defaults
    }
    return SettingsRepositoryImpl(file, mode, apiOrigin, weatherPoint);
  }

  @override
  DiagnosisMode get initialMode => _mode;

  @override
  String? get initialApiOrigin => _apiOrigin;

  @override
  ({double lat, double lon})? get weatherPoint => _weatherPoint;

  Future<void> _save() async {
    try {
      await _file.writeAsString(jsonEncode({
        'mode': _mode.name,
        if (_apiOrigin != null) 'api_origin': _apiOrigin,
        if (_weatherPoint != null) 'weather_lat': _weatherPoint!.lat,
        if (_weatherPoint != null) 'weather_lon': _weatherPoint!.lon,
      }));
    } on Exception {
      // settings are a convenience; failing to persist must not block diagnosis
    }
  }

  @override
  Future<void> saveMode(DiagnosisMode mode) async {
    _mode = mode;
    await _save();
  }

  @override
  Future<void> saveApiOrigin(String origin) async {
    _apiOrigin = origin;
    await _save();
  }

  @override
  Future<void> saveWeatherPoint(double lat, double lon) async {
    _weatherPoint = (lat: lat, lon: lon);
    await _save();
  }
}

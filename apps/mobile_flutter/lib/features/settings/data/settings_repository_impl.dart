import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../diagnosis/domain/diagnosis.dart';
import '../domain/settings_repository.dart';

/// Small JSON file in the app support directory; survives restarts, no secrets.
class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl(this._file, this._mode, this._apiOrigin);

  final File _file;
  DiagnosisMode _mode;
  String? _apiOrigin;

  static Future<SettingsRepositoryImpl> open() async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/settings.json');
    var mode = DiagnosisMode.server;
    String? apiOrigin;
    try {
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map) {
          if (json['mode'] == 'onDevice') mode = DiagnosisMode.onDevice;
          final origin = json['api_origin'];
          if (origin is String && origin.isNotEmpty) apiOrigin = origin;
        }
      }
    } on Exception {
      // a broken settings file falls back to the defaults
    }
    return SettingsRepositoryImpl(file, mode, apiOrigin);
  }

  @override
  DiagnosisMode get initialMode => _mode;

  @override
  String? get initialApiOrigin => _apiOrigin;

  Future<void> _save() async {
    try {
      await _file.writeAsString(jsonEncode({
        'mode': _mode.name,
        if (_apiOrigin != null) 'api_origin': _apiOrigin,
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
}

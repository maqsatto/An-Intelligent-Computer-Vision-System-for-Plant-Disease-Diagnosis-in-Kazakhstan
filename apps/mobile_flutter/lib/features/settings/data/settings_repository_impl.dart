import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../diagnosis/domain/diagnosis.dart';
import '../domain/settings_repository.dart';

/// Small JSON file in the app support directory; survives restarts, no secrets.
class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl(this._file, this._mode);

  final File _file;
  DiagnosisMode _mode;

  static Future<SettingsRepositoryImpl> open() async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/settings.json');
    var mode = DiagnosisMode.server;
    try {
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map && json['mode'] == 'onDevice') mode = DiagnosisMode.onDevice;
      }
    } on Exception {
      // a broken settings file falls back to the server mode
    }
    return SettingsRepositoryImpl(file, mode);
  }

  @override
  DiagnosisMode get initialMode => _mode;

  @override
  Future<void> saveMode(DiagnosisMode mode) async {
    _mode = mode;
    try {
      await _file.writeAsString(jsonEncode({'mode': mode.name}));
    } on Exception {
      // settings are a convenience; failing to persist must not block diagnosis
    }
  }
}

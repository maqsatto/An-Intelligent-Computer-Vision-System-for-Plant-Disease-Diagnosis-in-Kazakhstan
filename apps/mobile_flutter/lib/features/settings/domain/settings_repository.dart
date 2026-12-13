import '../../diagnosis/domain/diagnosis.dart';

abstract interface class SettingsRepository {
  DiagnosisMode get initialMode;

  String? get initialApiOrigin;

  Future<void> saveMode(DiagnosisMode mode);

  Future<void> saveApiOrigin(String origin);
}

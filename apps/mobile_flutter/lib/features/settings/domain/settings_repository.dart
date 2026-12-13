import '../../diagnosis/domain/diagnosis.dart';

abstract interface class SettingsRepository {
  DiagnosisMode get initialMode;

  Future<void> saveMode(DiagnosisMode mode);
}

import '../../diagnosis/domain/diagnosis.dart';

abstract interface class SettingsRepository {
  DiagnosisMode get initialMode;

  String? get initialApiOrigin;

  /// Optional coordinates entered by hand when GPS is unavailable.
  ({double lat, double lon})? get weatherPoint;

  Future<void> saveMode(DiagnosisMode mode);

  Future<void> saveApiOrigin(String origin);

  Future<void> saveWeatherPoint(double lat, double lon);
}

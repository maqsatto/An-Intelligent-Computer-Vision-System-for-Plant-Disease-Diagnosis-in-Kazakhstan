import 'package:agrovision/features/diagnosis/data/ondevice/ondevice_diagnosis_repository.dart';
import 'package:agrovision/features/diagnosis/domain/diagnosis.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('high confidence is confident', () {
    expect(localStatus(0.91), DiagnosisStatus.confident);
    expect(localStatus(0.6), DiagnosisStatus.confident);
  });

  test('a low score is uncertain, never unrecognized', () {
    expect(localStatus(0.59), DiagnosisStatus.uncertain);
    expect(localStatus(0.0), DiagnosisStatus.uncertain);
    expect(localStatus(0.0), isNot(DiagnosisStatus.unrecognized));
  });
}

import '../../../core/error/result.dart';
import 'diagnosis.dart';

/// Chooses the source explicitly; there is no silent fallback between modes.
class DiagnoseLeaf {
  const DiagnoseLeaf({required this.server, required this.onDevice});

  final DiagnosisRepository server;
  final DiagnosisRepository onDevice;

  Future<Result<Diagnosis>> call({
    required LeafPhoto photo,
    required DiagnosisMode mode,
    String? cropId,
    ClientIds? ids,
  }) =>
      (mode == DiagnosisMode.server ? server : onDevice).diagnose(photo: photo, cropId: cropId, ids: ids);
}

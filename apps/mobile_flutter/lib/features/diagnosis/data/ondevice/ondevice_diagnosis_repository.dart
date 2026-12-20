// ignore_for_file: prefer_initializing_formals
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/http/api_client.dart';
import '../../../catalog/domain/catalog_repository.dart';
import '../../../catalog/domain/crop.dart';
import '../../domain/diagnosis.dart';
import 'tflite_classifier.dart';

/// On-device mode. It has no reject class, so it must never claim "not a plant";
/// a low score becomes `uncertain` and a request to retake the photo.
class OnDeviceDiagnosisRepository implements DiagnosisRepository {
  OnDeviceDiagnosisRepository(
    this._catalog,
    this._conditions, {
    TfliteClassifier classifier = const TfliteClassifier(),
  }) : _classifier = classifier;

  final CatalogRepository _catalog;
  final ConditionCatalog _conditions;
  final TfliteClassifier _classifier;

  /// Mirrors `confidence_threshold` in `assets/data/crops.json`.
  static const double confidenceThreshold = 0.6;

  @override
  Future<Result<Diagnosis>> diagnose({required LeafPhoto photo, String? cropId, ClientIds? ids}) {
    return guardResult(() async {
      if (cropId == null || cropId.isEmpty || cropId == 'auto') {
        throw const ValidationFailure(
          'В локальном режиме выберите культуру: для каждой культуры своя модель.',
        );
      }
      final started = DateTime.now();
      final crops = (await _catalog.load(bundled: true)).valueOrNull ?? const <Crop>[];
      final matches = crops.where((item) => item.id == cropId);
      if (matches.isEmpty) {
        throw ModelMissingFailure(cropId);
      }
      final crop = matches.first;

      final List<TflitePrediction> predictions;
      try {
        predictions = await _classifier.classify(bytes: photo.bytes, crop: crop);
      } on ModelMissing {
        throw ModelMissingFailure(cropId);
      } on FormatException {
        throw const ValidationFailure('Не удалось прочитать изображение. Выберите другое фото.');
      }

      final byClass = {for (final cls in crop.classes) cls.classId: cls};
      final candidates = [
        for (final prediction in predictions)
          Candidate(
            classId: prediction.classId,
            cropId: crop.id,
            conditionId: byClass[prediction.classId]?.conditionId ?? prediction.classId,
            probability: prediction.probability,
          ),
      ];
      final best = candidates.isEmpty ? null : candidates.first;
      final info = best == null ? null : await _info(best.classId);

      return Diagnosis(
        status: localStatus(best?.probability ?? 0),
        candidates: candidates,
        qualityFlags: const [],
        advice: info,
        provenance: Provenance(
          mode: DiagnosisMode.onDevice,
          modelName: 'plantvillage-mobilenetv3-${crop.id}',
          modelVersion: 'local-6-crops',
          latencyMs: DateTime.now().difference(started).inMilliseconds,
        ),
      );
    });
  }

  Future<ConditionInfo?> _info(String classId) async {
    try {
      return await _conditions.info(classId);
    } on Exception {
      return null;
    }
  }
}

/// Local models have no reject class: a low score is `uncertain`, never `unrecognized`.
DiagnosisStatus localStatus(double topProbability) =>
    topProbability >= OnDeviceDiagnosisRepository.confidenceThreshold
        ? DiagnosisStatus.confident
        : DiagnosisStatus.uncertain;

// ignore_for_file: prefer_initializing_formals
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/http/api_client.dart';
import '../../../../core/util/client_id.dart';
import '../../../catalog/domain/catalog_repository.dart';
import '../../domain/diagnosis.dart';

class _Draft {
  _Draft({required this.photoHash, required this.cropId, ClientIds? ids})
      : clientObservationId = ids?.observationId ?? newClientId(),
        clientPhotoId = ids?.photoId ?? newClientId(),
        idempotencyKey = ids?.idempotencyKey ?? newClientId();

  final String clientObservationId;
  final String clientPhotoId;
  final String idempotencyKey;
  final String photoHash;
  final String cropId;
  String? observationId;
  String? photoId;
  String? assessmentId;
}

/// Server pipeline: observation -> photo -> assessment -> poll. Ids are reused on
/// retry so a lost response never creates a duplicate observation.
class ServerDiagnosisRepository implements DiagnosisRepository {
  ServerDiagnosisRepository(
    this._api,
    this._conditions, {
    Future<void> Function(Duration) sleep = _defaultSleep,
  }) : _sleep = sleep;

  final ApiClient _api;
  final ConditionCatalog _conditions;
  final Future<void> Function(Duration) _sleep;
  _Draft? _draft;

  static Future<void> _defaultSleep(Duration duration) => Future<void>.delayed(duration);

  @override
  Future<Result<Diagnosis>> diagnose({required LeafPhoto photo, String? cropId, ClientIds? ids}) {
    return guardResult(() async {
      final started = DateTime.now();
      final resolvedCrop = (cropId == null || cropId.isEmpty) ? 'auto' : cropId;
      final draft = _draftFor(photo, resolvedCrop, ids);

      draft.observationId ??= await _createObservation(draft, resolvedCrop);
      draft.photoId ??= await _uploadPhoto(draft, photo);
      draft.assessmentId ??= await _createAssessment(draft);

      final result = await _poll(draft.assessmentId!);
      final mapped = await _map(result, resolvedCrop, started);
      _draft = null;
      return mapped;
    });
  }

  _Draft _draftFor(LeafPhoto photo, String cropId, ClientIds? ids) {
    final hash = _hash(photo.bytes);
    if (ids != null) {
      return _draft = _Draft(photoHash: hash, cropId: cropId, ids: ids);
    }
    final current = _draft;
    if (current != null && current.photoHash == hash && current.cropId == cropId) return current;
    return _draft = _Draft(photoHash: hash, cropId: cropId);
  }

  static String _hash(Uint8List bytes) {
    var hash = 0x811c9dc5;
    for (final byte in bytes) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return '$hash:${bytes.length}';
  }

  Future<String> _createObservation(_Draft draft, String cropId) async {
    final json = await _api.postJson('/v1/observations', {
      'client_observation_id': draft.clientObservationId,
      'crop_id': cropId,
      'organ': 'leaf',
      'captured_at': DateTime.now().toUtc().toIso8601String(),
      'notes': null,
      'field_season_id': null,
    });
    return json['id'] as String;
  }

  Future<String> _uploadPhoto(_Draft draft, LeafPhoto photo) async {
    final json = await _api.postMultipart(
      '/v1/observations/${draft.observationId}/photos',
      fileBytes: photo.bytes,
      filename: photo.filename,
      fields: {'client_photo_id': draft.clientPhotoId, 'purpose': 'primary'},
    );
    return json['id'] as String;
  }

  Future<String> _createAssessment(_Draft draft) async {
    final json = await _api.postJson(
      '/v1/assessments',
      {'observation_id': draft.observationId, 'primary_photo_id': draft.photoId},
      headers: {'Idempotency-Key': draft.idempotencyKey},
    );
    return json['id'] as String;
  }

  Future<Map<String, dynamic>> _poll(String assessmentId) async {
    var attempts = 0;
    while (true) {
      final json = await _api.get('/v1/assessments/$assessmentId');
      final status = json['status'] as String?;
      if (status == 'completed') return json;
      if (status == 'failed') {
        final error = json['error'] as Map<String, dynamic>?;
        throw ServerFailure(
          503,
          error?['code'] as String? ?? 'assessment_failed',
          error?['message'] as String? ?? 'Обработка не удалась.',
        );
      }
      attempts++;
      if (attempts >= 30) {
        throw const TimeoutFailure(
          'Обработка продолжается на сервере. Вернитесь к истории позже.',
        );
      }
      final millis = (1500 * math.pow(1.4, attempts - 1)).round().clamp(1500, 10000);
      await _sleep(Duration(milliseconds: millis));
    }
  }

  Future<Diagnosis> _map(
    Map<String, dynamic> assessment,
    String cropId,
    DateTime started,
  ) async {
    final result = assessment['result'] as Map<String, dynamic>?;
    if (result == null) throw const ValidationFailure('Сервер не вернул результат.');
    final rawCandidates = (result['candidates'] as List? ?? []).cast<Map<String, dynamic>>();
    final rawPrediction = result['prediction'] as Map<String, dynamic>?;
    final candidates = <Candidate>[
      for (final item in rawCandidates)
        Candidate(
          classId: item['class_id'] as String? ?? '',
          cropId: item['crop_id'] as String? ?? '',
          conditionId: item['condition_id'] as String? ?? '',
          probability: (item['score'] as num?)?.toDouble() ?? 0,
        ),
    ];
    if (candidates.isEmpty && rawPrediction != null) {
      candidates.add(Candidate(
        classId: rawPrediction['class_id'] as String? ?? '',
        cropId: rawPrediction['crop_id'] as String? ?? '',
        conditionId: rawPrediction['condition_id'] as String? ?? '',
        probability: (rawPrediction['score'] as num?)?.toDouble() ?? 0,
      ));
    }

    final mismatch = result['crop_mismatch'] as Map<String, dynamic>?;
    final quality = (result['quality'] as Map<String, dynamic>?)?['flags'] as List? ?? [];
    final best = candidates.isEmpty ? null : candidates.first;
    final info = best == null ? null : await _conditions.info(best.conditionId);

    return Diagnosis(
      status: _status(result),
      candidates: candidates.take(3).toList(),
      qualityFlags: quality.map((x) => '$x').toList(),
      cropMismatch: mismatch == null
          ? null
          : CropMismatch(
              cropId: mismatch['crop_id'] as String? ?? '',
              probability: (mismatch['probability'] as num?)?.toDouble() ?? 0,
            ),
      advice: info,
      attentionImage: result['attention_image'] as String?,
      assessmentId: assessment['id'] as String?,
      provenance: Provenance(
        mode: DiagnosisMode.server,
        modelName: (assessment['model'] as Map<String, dynamic>?)?['version'] as String? ?? 'kz',
        modelVersion: (assessment['model'] as Map<String, dynamic>?)?['version'] as String? ?? 'kz',
        latencyMs: DateTime.now().difference(started).inMilliseconds,
      ),
    );
  }

  static DiagnosisStatus _status(Map<String, dynamic> result) {
    return switch (result['model_status'] as String?) {
      'confident' => DiagnosisStatus.confident,
      'unrecognized' => DiagnosisStatus.unrecognized,
      'uncertain' => DiagnosisStatus.uncertain,
      _ => switch (result['outcome'] as String?) {
          'predicted' => DiagnosisStatus.confident,
          'unsupported_input' || 'retake_photo' => DiagnosisStatus.unrecognized,
          _ => DiagnosisStatus.uncertain,
        },
    };
  }
}

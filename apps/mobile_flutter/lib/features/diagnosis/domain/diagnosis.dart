import 'dart:typed_data';

import '../../../core/error/result.dart';
import '../../catalog/domain/catalog_repository.dart';

enum DiagnosisMode { server, onDevice }

enum DiagnosisStatus { confident, uncertain, unrecognized }

class LeafPhoto {
  const LeafPhoto({required this.bytes, this.filename = 'leaf.jpg'});

  final Uint8List bytes;
  final String filename;
}

class Candidate {
  const Candidate({
    required this.classId,
    required this.cropId,
    required this.conditionId,
    required this.probability,
  });

  final String classId;
  final String cropId;
  final String conditionId;
  final double probability;
}

class CropMismatch {
  const CropMismatch({required this.cropId, required this.probability});

  final String cropId;
  final double probability;
}

class Provenance {
  const Provenance({
    required this.mode,
    required this.modelName,
    required this.modelVersion,
    required this.latencyMs,
  });

  final DiagnosisMode mode;
  final String modelName;
  final String modelVersion;
  final int latencyMs;

  String get modelLabel => mode == DiagnosisMode.server
      ? 'Серверная модель KZ · $modelVersion'
      : 'Локальная модель PlantVillage · 6 культур · в поле не проверялась';
}

class Diagnosis {
  const Diagnosis({
    required this.status,
    required this.candidates,
    required this.qualityFlags,
    required this.provenance,
    this.cropMismatch,
    this.advice,
    this.attentionImage,
    this.message,
    this.assessmentId,
  });

  final DiagnosisStatus status;
  final List<Candidate> candidates;
  final List<String> qualityFlags;
  final Provenance provenance;
  final CropMismatch? cropMismatch;
  final ConditionInfo? advice;
  final String? attentionImage;
  final String? message;

  /// Server assessment id; null for the on-device mode (no server record).
  final String? assessmentId;

  Candidate? get best => candidates.isEmpty ? null : candidates.first;
  bool get hasResult => candidates.isNotEmpty;
}

/// Client-side ids generated at capture time; reusing them keeps retries idempotent.
class ClientIds {
  const ClientIds({
    required this.observationId,
    required this.photoId,
    required this.idempotencyKey,
  });

  final String observationId;
  final String photoId;
  final String idempotencyKey;
}

abstract interface class DiagnosisRepository {
  Future<Result<Diagnosis>> diagnose({required LeafPhoto photo, String? cropId, ClientIds? ids});
}

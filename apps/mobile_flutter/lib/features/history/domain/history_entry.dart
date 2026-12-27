import 'dart:typed_data';

class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.createdAt,
    required this.cropId,
    required this.status,
    this.conditionId,
    this.probability,
    this.imagePath,
    this.local = false,
    this.assessmentId,
  });

  final String id;
  final DateTime createdAt;
  final String cropId;
  final String status;
  final String? conditionId;
  final double? probability;
  final String? imagePath;
  final bool local;
  final String? assessmentId;
}

abstract interface class LocalHistoryWriter {
  Future<void> add({
    required String cropId,
    required String conditionId,
    required double probability,
    required Uint8List image,
  });
}

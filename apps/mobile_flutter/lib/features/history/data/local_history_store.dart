import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../domain/history_entry.dart';
import '../domain/history_repository.dart';

/// Offline history: a JSON index plus one image file per entry, kept on the device.
class LocalHistoryStore implements HistoryRepository, LocalHistoryWriter {
  LocalHistoryStore._(this._dir);

  final Directory _dir;

  static Future<LocalHistoryStore> open() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/agrovision_history');
    if (!await dir.exists()) await dir.create(recursive: true);
    return LocalHistoryStore._(dir);
  }

  File get _index => File('${_dir.path}/history.json');

  Future<List<HistoryEntry>> _read() async {
    if (!await _index.exists()) return [];
    final raw = await _index.readAsString();
    if (raw.trim().isEmpty) return [];
    final decoded = jsonDecode(raw) as List;
    return [
      for (final item in decoded.cast<Map<String, dynamic>>())
        HistoryEntry(
          id: item['id'] as String,
          createdAt: DateTime.tryParse(item['created_at'] as String? ?? '') ?? DateTime.now(),
          cropId: item['crop_id'] as String? ?? '',
          status: item['status'] as String? ?? 'uncertain',
          conditionId: item['condition_id'] as String?,
          probability: (item['probability'] as num?)?.toDouble(),
          imagePath: item['image_path'] as String?,
          local: true,
        ),
    ];
  }

  Future<void> _write(List<HistoryEntry> entries) async {
    await _index.writeAsString(jsonEncode([
      for (final entry in entries)
        {
          'id': entry.id,
          'created_at': entry.createdAt.toIso8601String(),
          'crop_id': entry.cropId,
          'status': entry.status,
          'condition_id': entry.conditionId,
          'probability': entry.probability,
          'image_path': entry.imagePath,
        },
    ]));
  }

  @override
  Future<Result<List<HistoryEntry>>> page({String? cursor}) async {
    try {
      final entries = await _read();
      entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Success(entries.take(50).toList());
    } on Exception {
      return const FailureResult(ValidationFailure('Не удалось прочитать локальную историю.'));
    }
  }

  @override
  Future<Result<void>> delete(String id) async {
    try {
      final entries = await _read();
      final removed = entries.where((entry) => entry.id == id).toList();
      for (final entry in removed) {
        final path = entry.imagePath;
        if (path != null) {
          final file = File(path);
          if (await file.exists()) await file.delete();
        }
      }
      await _write(entries.where((entry) => entry.id != id).toList());
      return const Success(null);
    } on Exception {
      return const FailureResult(ValidationFailure('Не удалось удалить запись.'));
    }
  }

  @override
  Future<void> add({
    required String cropId,
    required String conditionId,
    required double probability,
    required Uint8List image,
  }) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final imageFile = File('${_dir.path}/$id.jpg');
    await imageFile.writeAsBytes(image, flush: true);
    final entries = await _read();
    entries.add(HistoryEntry(
      id: id,
      createdAt: DateTime.now(),
      cropId: cropId,
      status: probability >= 0.6 ? 'confident' : 'uncertain',
      conditionId: conditionId,
      probability: probability,
      imagePath: imageFile.path,
      local: true,
    ));
    await _write(entries.take(100).toList());
  }
}

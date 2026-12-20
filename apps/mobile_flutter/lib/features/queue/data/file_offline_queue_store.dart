import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../../../core/util/client_id.dart';
import '../domain/offline_queue_repository.dart';
import '../domain/pending_scan.dart';

/// File-backed offline queue: `queue.json` index plus one JPEG per pending scan.
class FileOfflineQueueStore implements OfflineQueueRepository {
  FileOfflineQueueStore(this._dir);

  final Directory _dir;

  static Future<FileOfflineQueueStore> open() async {
    final base = await getApplicationDocumentsDirectory();
    return FileOfflineQueueStore(Directory('${base.path}/agrovision_queue'));
  }

  File get _index => File('${_dir.path}/queue.json');

  Future<void> _ensureDir() async {
    if (!await _dir.exists()) await _dir.create(recursive: true);
  }

  Future<List<PendingScan>> _read() async {
    if (!await _index.exists()) return [];
    final raw = await _index.readAsString();
    if (raw.trim().isEmpty) return [];
    return [
      for (final item in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
        PendingScan.fromJson(item),
    ];
  }

  Future<void> _write(List<PendingScan> items) async {
    await _ensureDir();
    await _index.writeAsString(jsonEncode([for (final item in items) item.toJson()]));
  }

  @override
  Future<List<PendingScan>> list() async {
    try {
      final items = await _read();
      items.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return items;
    } on Exception {
      return [];
    }
  }

  @override
  Future<PendingScan> add({required Uint8List image, required String cropId}) async {
    await _ensureDir();
    final id = newClientId();
    final file = File('${_dir.path}/$id.jpg');
    await file.writeAsBytes(image, flush: true);
    final item = PendingScan(
      id: id,
      cropId: cropId,
      createdAt: DateTime.now(),
      imagePath: file.path,
      observationId: newClientId(),
      photoId: newClientId(),
      idempotencyKey: newClientId(),
    );
    final items = await _read();
    items.add(item);
    await _write(items);
    return item;
  }

  @override
  Future<void> remove(String id) async {
    final items = await _read();
    final removed = items.where((item) => item.id == id).toList();
    for (final item in removed) {
      final file = File(item.imagePath);
      if (await file.exists()) await file.delete();
    }
    await _write(items.where((item) => item.id != id).toList());
  }

  @override
  Future<void> markError(String id, String? error) async {
    final items = await _read();
    final updated = [
      for (final item in items)
        item.id == id
            ? (error == null ? item.copyWith(clearError: true) : item.copyWith(lastError: error))
            : item,
    ];
    await _write(updated);
  }

  @override
  Future<Uint8List?> readBytes(PendingScan item) async {
    try {
      final file = File(item.imagePath);
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } on Exception {
      return null;
    }
  }
}

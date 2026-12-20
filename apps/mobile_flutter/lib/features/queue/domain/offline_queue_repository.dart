import 'dart:typed_data';

import 'pending_scan.dart';

abstract interface class OfflineQueueRepository {
  Future<List<PendingScan>> list();

  /// Stores the photo and a pending entry with fresh client ids.
  Future<PendingScan> add({required Uint8List image, required String cropId});

  Future<void> remove(String id);

  Future<void> markError(String id, String? error);

  Future<Uint8List?> readBytes(PendingScan item);
}

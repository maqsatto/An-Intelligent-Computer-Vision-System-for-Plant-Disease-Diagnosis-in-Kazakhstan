import '../../../core/error/failure.dart';
import '../../diagnosis/domain/diagnosis.dart';
import 'offline_queue_repository.dart';

class QueueSyncResult {
  const QueueSyncResult({required this.sent, required this.failed});

  final int sent;
  final int failed;

  bool get isEmpty => sent == 0 && failed == 0;
}

/// Sends queued photos through the server repository in FIFO order, reusing the
/// client ids stored with each item. Stops on an expired session: the rest stay
/// queued until the user signs in again.
class SyncQueue {
  const SyncQueue({required this.queue, required this.server});

  final OfflineQueueRepository queue;
  final DiagnosisRepository server;

  Future<QueueSyncResult> call() async {
    final items = await queue.list();
    var sent = 0;
    var failed = 0;
    for (final item in items) {
      final bytes = await queue.readBytes(item);
      if (bytes == null) {
        failed++;
        await queue.markError(item.id, 'Файл снимка не найден.');
        continue;
      }
      final result = await server.diagnose(
        photo: LeafPhoto(bytes: bytes),
        cropId: item.cropId,
        ids: ClientIds(
          observationId: item.observationId,
          photoId: item.photoId,
          idempotencyKey: item.idempotencyKey,
        ),
      );
      if (result.isSuccess) {
        await queue.remove(item.id);
        sent++;
        continue;
      }
      failed++;
      final failure = result.failureOrNull;
      await queue.markError(item.id, failure?.message);
      if (failure is UnauthorizedFailure) break;
    }
    return QueueSyncResult(sent: sent, failed: failed);
  }
}

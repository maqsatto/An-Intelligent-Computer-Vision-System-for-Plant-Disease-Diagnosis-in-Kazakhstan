import 'dart:io';
import 'dart:typed_data';

import 'package:agrovision/core/error/failure.dart';
import 'package:agrovision/core/error/result.dart';
import 'package:agrovision/features/diagnosis/domain/diagnosis.dart';
import 'package:agrovision/features/queue/data/file_offline_queue_store.dart';
import 'package:agrovision/features/queue/domain/sync_queue.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeServer implements DiagnosisRepository {
  _FakeServer({this.fail = false});

  final List<ClientIds?> calls = [];
  final List<String?> crops = [];
  bool fail;

  @override
  Future<Result<Diagnosis>> diagnose({required LeafPhoto photo, String? cropId, ClientIds? ids}) async {
    calls.add(ids);
    crops.add(cropId);
    if (fail) return const FailureResult(NetworkFailure());
    return const Success(Diagnosis(
      status: DiagnosisStatus.confident,
      candidates: [],
      qualityFlags: [],
      provenance: Provenance(
        mode: DiagnosisMode.server,
        modelName: 'kz',
        modelVersion: '1.0',
        latencyMs: 1,
      ),
    ));
  }
}

void main() {
  late Directory dir;
  late FileOfflineQueueStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('agro_sync_');
    store = FileOfflineQueueStore(dir);
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('sends a queued scan with its stored client ids and removes it', () async {
    final item = await store.add(image: Uint8List.fromList([1, 2, 3]), cropId: 'potato');
    final server = _FakeServer();

    final result = await SyncQueue(queue: store, server: server)();

    expect(result.sent, 1);
    expect(result.failed, 0);
    expect(await store.list(), isEmpty);
    expect(server.crops.single, 'potato');
    expect(server.calls.single?.observationId, item.observationId);
    expect(server.calls.single?.photoId, item.photoId);
    expect(server.calls.single?.idempotencyKey, item.idempotencyKey);
  });

  test('keeps the scan and records the error while the network is down', () async {
    final item = await store.add(image: Uint8List.fromList([4, 5]), cropId: 'wheat');
    final server = _FakeServer(fail: true);

    final result = await SyncQueue(queue: store, server: server)();

    expect(result.sent, 0);
    expect(result.failed, 1);
    final remaining = await store.list();
    expect(remaining.single.id, item.id);
    expect(remaining.single.lastError, isNotNull);
  });

  test('delivers in order and keeps the rest after a transient failure', () async {
    final first = await store.add(image: Uint8List.fromList([1]), cropId: 'potato');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final second = await store.add(image: Uint8List.fromList([2]), cropId: 'tomato');
    final server = _FakeServer(fail: true);

    await SyncQueue(queue: store, server: server)();
    server.fail = false;
    final result = await SyncQueue(queue: store, server: server)();

    expect(result.sent, 2);
    expect(await store.list(), isEmpty);
    expect(server.calls.map((ids) => ids?.observationId).toList(), [
      first.observationId,
      second.observationId,
      first.observationId,
      second.observationId,
    ]);
  });
}

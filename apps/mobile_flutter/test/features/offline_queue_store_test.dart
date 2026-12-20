import 'dart:io';
import 'dart:typed_data';

import 'package:agrovision/features/queue/data/file_offline_queue_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('agro_queue_');
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('stores, reads, marks and removes a pending scan', () async {
    final store = FileOfflineQueueStore(dir);
    final item = await store.add(image: Uint8List.fromList([1, 2, 3]), cropId: 'potato');

    expect(item.observationId, isNotEmpty);
    expect(item.photoId, isNot(item.observationId));
    expect(item.idempotencyKey, isNotEmpty);

    final list = await store.list();
    expect(list.single.id, item.id);
    expect(await store.readBytes(item), [1, 2, 3]);

    await store.markError(item.id, 'offline');
    expect((await store.list()).single.lastError, 'offline');

    await store.remove(item.id);
    expect(await store.list(), isEmpty);
    expect(File(item.imagePath).existsSync(), isFalse);
  });

  test('keeps the queue order from oldest to newest', () async {
    final store = FileOfflineQueueStore(dir);
    final first = await store.add(image: Uint8List.fromList([1]), cropId: 'potato');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final second = await store.add(image: Uint8List.fromList([2]), cropId: 'wheat');

    final list = await store.list();
    expect(list.map((item) => item.id).toList(), [first.id, second.id]);
  });
}

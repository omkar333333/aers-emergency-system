import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:emergency_response_app/core/storage/offline_sos_queue.dart';
import 'package:emergency_response_app/models/models.dart';

void main() {
  test('Exponential backoff increases safely and caps at 64 seconds', () {
    expect(OfflineSosQueue.computeExponentialBackoff(0).inSeconds, 2);
    expect(OfflineSosQueue.computeExponentialBackoff(1).inSeconds, 4);
    expect(OfflineSosQueue.computeExponentialBackoff(2).inSeconds, 8);
    expect(OfflineSosQueue.computeExponentialBackoff(10).inSeconds, 64);
  });

  test('Offline SOS queue persists items durably and deletes only on delivery', () async {
    SharedPreferences.setMockInitialValues({});
    final queue = OfflineSosQueue();

    final item = QueuedSosItem(
      idempotencyKey: 'test-idem-001',
      category: 'medical',
      title: 'SOS Medical',
      latitude: 28.63,
      longitude: 77.21,
      locationCapturedAt: DateTime.utc(2026, 12, 4),
      state: SosDeliveryState.queuedOffline,
      retryCount: 1,
      nextRetryAt: DateTime.utc(2026, 12, 4),
    );

    await queue.enqueueOrUpdate(item);
    final loaded = await queue.loadAll();
    expect(loaded.length, 1);
    expect(loaded.first.idempotencyKey, 'test-idem-001');

    await queue.removeDelivered('test-idem-001');
    expect((await queue.loadAll()).isEmpty, true);
  });
}

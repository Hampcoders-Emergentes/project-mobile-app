import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/domain/worker_alert_feed.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/domain/worker_monitoring_repository.dart';

void main() {
  test('Alert updates win against stale snapshots until REST catches up', () {
    final feed = WorkerAlertFeed();
    feed.replaceSnapshot(snapshot(10, [leakage(10)]));

    expect(feed.apply(leakage(11, repeats: 3))!.items.single.repeatCount, 3);
    expect(feed.apply(leakage(9)), isNull);
    expect(feed.apply(leakage(11)), isNull);
    expect(
      feed
          .replaceSnapshot(snapshot(10, [leakage(10)]))
          .items
          .single
          .repeatCount,
      3,
    );

    final resolved = feed.apply(leakage(12, status: AlertStatus.resolved))!;
    expect(resolved.items, isEmpty);
    expect(resolved.hasCriticalLeakage, isFalse);
    expect(feed.apply(leakage(11)), isNull);
    expect(feed.replaceSnapshot(snapshot(11, [leakage(11)])).items, isEmpty);
    expect(feed.replaceSnapshot(snapshot(12, [])).items, isEmpty);
    expect(feed.apply(leakage(10)), isNull);
  });

  test('A REST row newer than its cursor wins over older live events', () {
    final feed = WorkerAlertFeed();
    feed.apply(leakage(12, repeats: 2));
    final synchronized = feed.replaceSnapshot(
      snapshot(11, [leakage(14, repeats: 4)]),
    );
    expect(synchronized.items.single.repeatCount, 4);
    expect(feed.apply(leakage(13)), isNull);
  });
}

ActiveWorkerAlerts snapshot(int sequence, List<WorkerAlert> items) =>
    ActiveWorkerAlerts(
      latestSequence: sequence,
      hasCriticalLeakage: items.isNotEmpty,
      items: items,
    );

WorkerAlert leakage(
  int sequence, {
  int repeats = 0,
  AlertStatus status = AlertStatus.open,
}) => WorkerAlert(
  id: 'fuga-1',
  sequence: sequence,
  equipmentId: 'freidora',
  kind: AlertKind.leakage,
  status: status,
  isCritical: true,
  isCriticalLeakage: true,
  repeatCount: repeats,
);

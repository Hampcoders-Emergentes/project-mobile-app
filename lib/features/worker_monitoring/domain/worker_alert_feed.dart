import 'worker_monitoring_repository.dart';

/// Combines the latest REST snapshot with newer SignalR updates and resolutions.
final class WorkerAlertFeed {
  ActiveWorkerAlerts? _snapshot;
  final _updates = <String, WorkerAlert>{};

  ActiveWorkerAlerts replaceSnapshot(ActiveWorkerAlerts snapshot) {
    final sequence = snapshot.latestSequence;
    final previous = _snapshot?.latestSequence;
    if (sequence != null) {
      if (previous != null && sequence < previous) {
        _updates.clear();
      } else {
        _updates.removeWhere((_, alert) => alert.sequence! <= sequence);
      }
    }
    for (final item in snapshot.items) {
      final update = _updates[item.id];
      if (update != null && update.sequence! <= (item.sequence ?? -1)) {
        _updates.remove(item.id);
      }
    }
    _snapshot = snapshot;
    return _project()!;
  }

  ActiveWorkerAlerts? apply(WorkerAlert alert) {
    final id = alert.id;
    final sequence = alert.sequence;
    if (id == null ||
        sequence == null ||
        sequence <= (_snapshot?.latestSequence ?? -1) ||
        sequence <= (_updates[id]?.sequence ?? -1) ||
        (_snapshot?.items.any(
              (item) => item.id == id && sequence <= (item.sequence ?? -1),
            ) ??
            false)) {
      return null;
    }
    // Keep resolved updates until the next snapshot has observed their sequence.
    _updates[id] = alert;
    return _project();
  }

  ActiveWorkerAlerts? _project() {
    final snapshot = _snapshot;
    if (_updates.isEmpty) return snapshot;

    final items =
        [
          for (final alert in snapshot?.items ?? const <WorkerAlert>[])
            if (!_updates.containsKey(alert.id)) alert,
          for (final alert in _updates.values)
            if (alert.status != AlertStatus.resolved) alert,
        ]..sort((a, b) {
          if (a.isCritical != b.isCritical) return a.isCritical ? -1 : 1;
          final whenA = a.capturedAt;
          final whenB = b.capturedAt;
          final dateOrder = (whenB?.millisecondsSinceEpoch ?? 0).compareTo(
            whenA?.millisecondsSinceEpoch ?? 0,
          );
          return dateOrder == 0
              ? (b.sequence ?? -1).compareTo(a.sequence ?? -1)
              : dateOrder;
        });
    if (snapshot == null && items.isEmpty) return null;

    final hasUnlistedCriticalLeakage =
        snapshot != null &&
        snapshot.hasCriticalLeakage &&
        (snapshot.items.length >= 100 ||
            !snapshot.items.any((alert) => alert.isCriticalLeakage));
    return ActiveWorkerAlerts(
      hasCriticalLeakage:
          hasUnlistedCriticalLeakage ||
          items.any((alert) => alert.isCriticalLeakage),
      items: List.unmodifiable(items),
      latestSequence: snapshot?.latestSequence,
    );
  }
}

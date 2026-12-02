final class StoreLayout {
  const StoreLayout({required this.name, required this.areas});

  final String name;
  final List<StoreArea> areas;
}

final class StoreArea {
  const StoreArea({
    required this.id,
    required this.name,
    required this.equipment,
  });

  final String id;
  final String name;
  final List<StoreEquipment> equipment;
}

final class StoreEquipment {
  const StoreEquipment({required this.id, required this.name});

  final String id;
  final String name;
}

enum AlertKind {
  leakage,
  shortCircuit,
  moisture,
  overvoltage,
  manualReport,
  other,
}

enum AlertOrigin { sensor, manualReport }

enum AlertStatus { open, acknowledged, assigned, resolved }

final class WorkerAlert {
  const WorkerAlert({
    required this.equipmentId,
    required this.kind,
    required this.isCritical,
    this.isCriticalLeakage = false,
    this.id,
    this.sequence,
    this.description,
    this.origin,
    this.status,
    this.capturedAt,
    this.lastDetectedAt,
    this.resolvedAt,
    this.repeatCount = 0,
  });

  final String? id;
  final int? sequence;
  final String equipmentId;
  final AlertKind kind;
  final bool isCritical;
  final bool isCriticalLeakage;
  final String? description;
  final AlertOrigin? origin;
  final AlertStatus? status;
  final DateTime? capturedAt;
  final DateTime? lastDetectedAt;
  final DateTime? resolvedAt;
  final int repeatCount;
}

final class ActiveWorkerAlerts {
  const ActiveWorkerAlerts({
    required this.hasCriticalLeakage,
    required this.items,
    this.latestSequence,
  });

  final bool hasCriticalLeakage;
  final List<WorkerAlert> items;
  final int? latestSequence;
}

enum WorkerAlertHistoryFilter {
  unarchived('false'),
  archived('true'),
  all('all');

  const WorkerAlertHistoryFilter(this.queryValue);

  final String queryValue;
}

final class WorkerAlertHistoryPage {
  const WorkerAlertHistoryPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalItems,
    required this.totalPages,
  });

  final List<WorkerAlert> items;
  final int page;
  final int pageSize;
  final int totalItems;
  final int totalPages;

  bool get hasNextPage => page < totalPages;
}

enum WorkerAlertArchiveOutcome { updated, missing, notResolved }

sealed class WorkerAlertsEvent {
  const WorkerAlertsEvent();
}

final class WorkerAlertChanged extends WorkerAlertsEvent {
  const WorkerAlertChanged(this.alert);

  final WorkerAlert alert;
}

final class WorkerAlertsSnapshotRequested extends WorkerAlertsEvent {
  const WorkerAlertsSnapshotRequested();
}

final class WorkerAlertsConnectionChanged extends WorkerAlertsEvent {
  const WorkerAlertsConnectionChanged({required this.connected});

  final bool connected;
}

abstract interface class WorkerMonitoringRepository {
  Future<StoreLayout> loadLayout(String storeId);
  Future<ActiveWorkerAlerts> loadActiveAlerts(String storeId);

  Future<WorkerAlertHistoryPage> loadAlertHistory(
    WorkerAlertHistoryFilter filter, {
    int page = 1,
  });
  Future<WorkerAlertArchiveOutcome> archiveAlert(String alertId);
  Future<WorkerAlertArchiveOutcome> restoreAlert(String alertId);

  Future<bool> acknowledgeAlert(String alertId);

  Stream<WorkerAlertsEvent>? watchAlertChanges();
}

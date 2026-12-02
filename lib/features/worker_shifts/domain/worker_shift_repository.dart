final class ShiftEquipmentSnapshot {
  const ShiftEquipmentSnapshot({
    required this.name,
    this.areaName,
    this.riskLevel,
    this.operationalState,
  });

  final String name;
  final String? areaName;
  final String? riskLevel;
  final String? operationalState;

  bool get needsAttention =>
      switch (riskLevel) {
        'CRITICAL_RISK' || 'WARNING' || 'UNKNOWN' || 'DISCONNECTED' => true,
        _ => false,
      } ||
      switch (operationalState) {
        'ANOMALY' || 'UNMONITORED' || 'UNKNOWN' || 'STALE' => true,
        _ => false,
      };
}

final class ShiftHandoverReceipt {
  const ShiftHandoverReceipt({
    required this.id,
    required this.shiftDate,
    required this.criticalAlerts,
    required this.otherAlerts,
    required this.managerNotified,
    this.workerName,
    this.recordedAt,
    this.notes,
    this.equipment = const [],
  });

  final String id;
  final String shiftDate;
  final int criticalAlerts;
  final int otherAlerts;
  final bool managerNotified;
  final String? workerName;
  final DateTime? recordedAt;
  final String? notes;
  final List<ShiftEquipmentSnapshot> equipment;
}

typedef WorkerShiftPage = ({List<ShiftHandoverReceipt> items, int? nextPage});

abstract interface class WorkerShiftRepository {
  Future<WorkerShiftPage> loadHistory({int page = 1, int pageSize = 20});

  /// An empty string represents a pending handover without notes.
  Future<String?> pendingNotes();
  Future<ShiftHandoverReceipt> submit(String notes);
  Future<ShiftHandoverReceipt?> retryPending();
  Future<void> acknowledgeReceipt();
}

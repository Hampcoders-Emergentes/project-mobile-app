typedef ShiftHandoverReceipt = ({
  String id,
  String shiftDate,
  int criticalAlerts,
  int otherAlerts,
  bool managerNotified,
});

abstract interface class WorkerShiftRepository {
  /// An empty string represents a pending handover without notes.
  Future<String?> pendingNotes();
  Future<ShiftHandoverReceipt> submit(String notes);
  Future<void> acknowledgeReceipt();
}

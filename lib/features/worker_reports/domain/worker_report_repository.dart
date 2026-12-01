enum ReportCategory {
  noise,
  sparks,
  burningSmell,
  overheating,
  flickering,
  smoke,
  other,
}

typedef ReportReceipt = ({bool attachedToIncident, bool isCritical});

abstract interface class WorkerReportRepository {
  Future<ReportReceipt> submit({
    required String areaId,
    required String equipmentId,
    required ReportCategory category,
    required String description,
  });
}

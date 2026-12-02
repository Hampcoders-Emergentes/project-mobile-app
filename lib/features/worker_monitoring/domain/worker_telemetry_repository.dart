import '../../telemetry/telemetry_data.dart';

abstract interface class WorkerTelemetryRepository {
  Future<List<MonitoredEquipment>> loadMonitoredEquipment(String storeId);
  Future<EquipmentTelemetry> loadEquipmentTelemetry(String equipmentId);
}

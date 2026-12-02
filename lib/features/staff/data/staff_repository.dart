import 'package:dio/dio.dart';

import '../../telemetry/telemetry_data.dart';
import '../domain/staff_models.dart';
import 'staff_api.dart';

class StaffRepository {
  final StaffApi api;
  const StaffRepository(this.api);
  String storePath(String id) => '/api/v1/stores/${Uri.encodeComponent(id)}';
  String equipmentPath(String storeId, StaffEquipment equipment) =>
      '${storePath(storeId)}/areas/${Uri.encodeComponent(equipment.areaId)}/equipment/${Uri.encodeComponent(equipment.id)}';

  Future<Json> _get(String path, {Json? query}) async {
    final response = await api.dio.get<Json>(path, queryParameters: query);
    if (response.data == null) throw const FormatException('Empty response');
    return response.data!;
  }

  Future<List<StaffStore>> stores() async {
    final stores = <StaffStore>[];
    var page = 1;
    while (true) {
      final data = await _get(
        '/api/v1/stores',
        query: {'page': page, 'pageSize': 100},
      );
      final rows = jsonItems(data['items']);
      stores.addAll(rows.map(StaffStore.fromJson));
      if (data['hasMore'] == false) return stores;
      if (data['hasMore'] != true || rows.isEmpty) {
        throw const FormatException('Invalid pagination');
      }
      page++;
    }
  }

  Future<StaffSummary> summary(String storeId) async => StaffSummary.fromJson(
    await _get('${storePath(storeId)}/dashboard-summary'),
  );
  Future<StaffAlerts> alerts(String storeId) async =>
      StaffAlerts.fromJson(await _get('${storePath(storeId)}/alerts/active'));
  Future<StaffAlert> acknowledge(
    String storeId,
    StaffEquipment equipment,
    StaffAlert alert,
  ) async {
    final response = await api.dio.post<Json>(
      '${equipmentPath(storeId, equipment)}/alerts/${Uri.encodeComponent(alert.id)}/acknowledgement',
    );
    return StaffAlert.fromJson(response.data!);
  }

  Future<StaffAlert> alertDetail(
    String storeId,
    StaffEquipment equipment,
    StaffAlert alert,
  ) async {
    final detail = StaffAlert.fromJson(
      await _get(
        '${equipmentPath(storeId, equipment)}/alerts/${Uri.encodeComponent(alert.id)}',
      ),
    );
    if (detail.id != alert.id || detail.equipmentId != equipment.id) {
      throw const FormatException('Unexpected alert');
    }
    return detail;
  }

  Future<StaffAlertResolution> resolveAlert(
    StaffAlert alert,
    String notes,
  ) async {
    try {
      final response = await api.dio.post<Json>(
        '/api/v1/alerts/${Uri.encodeComponent(alert.id)}/resolve',
        data: notes.isEmpty ? null : {'notes': notes},
      );
      final data = response.data;
      if (data?['id'] != alert.id ||
          data?['equipmentId'] != alert.equipmentId ||
          data?['status'] != 'RESOLVED') {
        throw const FormatException('Alert resolution not confirmed');
      }
      return StaffAlertResolution.resolved;
    } on DioException catch (error) {
      if (error.response?.statusCode == 409) {
        return StaffAlertResolution.alreadyResolved;
      }
      rethrow;
    }
  }

  Future<StaffAlertReading?> alertReading(
    String storeId,
    StaffEquipment equipment,
    StaffAlert alert,
  ) async {
    final capturedAt = alert.capturedAt;
    final readingId = alert.readingId;
    if (capturedAt == null || readingId == null || readingId.isEmpty) {
      return null;
    }
    final critical = alert.severity == 'CRITICAL';
    final field = switch (alert.type) {
      'HIGH_TEMPERATURE' => (
        label: 'Temperatura registrada',
        metric: 'temperatureCelsius',
        unit: '°C',
        limit: critical ? 'maxTemperatureCelsius' : 'warningTemperatureCelsius',
      ),
      'CURRENT_LEAKAGE' => (
        label: 'Fuga registrada',
        metric: 'leakageCurrentAmps',
        unit: 'A',
        limit: critical ? 'alertLimitAmps' : 'normalLimitAmps',
      ),
      'OVERCURRENT' => (
        label: 'Corriente registrada',
        metric: 'current',
        unit: 'A',
        limit: 'maxCurrentAmps',
      ),
      _ => null,
    };
    if (field == null) return null;

    final path = equipmentPath(storeId, equipment);
    final data = await _get(
      '$path/measurements',
      query: {
        'from': capturedAt.toIso8601String(),
        'to': capturedAt.add(const Duration(milliseconds: 1)).toIso8601String(),
        'pageSize': 100,
      },
    );
    for (final row in jsonItems(data['items'])) {
      final value = row[field.metric];
      final time = row['capturedAtUtc'];
      if (row['readingId'] != readingId ||
          time is! String ||
          DateTime.tryParse(time) != capturedAt ||
          value is! num ||
          !value.isFinite) {
        continue;
      }
      num? currentLimit;
      try {
        final limit = (await _get('$path/thresholds'))[field.limit];
        if (limit is num && limit.isFinite) currentLimit = limit;
      } on Exception {
        // The reading remains usable without the current threshold.
      }
      return (
        label: field.label,
        unit: field.unit,
        value: value,
        currentLimit: currentLimit,
        capturedAt: capturedAt,
      );
    }
    return null;
  }

  Future<EquipmentTelemetry> telemetry(
    String storeId,
    StaffEquipment equipment,
  ) async {
    final path = equipmentPath(storeId, equipment);
    final results = await Future.wait([
      _get('$path/telemetry'),
      _get('$path/risk-level'),
    ]);
    final live = results[0];
    final risk = results[1];
    if (live['equipmentId'] != equipment.id ||
        risk['equipmentId'] != equipment.id) {
      throw const FormatException('Response belongs to a different equipment');
    }
    final supervised =
        (live['state'] == 'NORMAL' || live['state'] == 'ANOMALY') &&
        risk['riskLevel'] != 'DISCONNECTED';
    return EquipmentTelemetry.fromJson({
      ...risk,
      'isSupervised': supervised,
      'doNotOperate': risk['riskLevel'] == 'CRITICAL_RISK',
      'lastReading': supervised ? live['lastMeasurement'] : null,
    });
  }

  Future<VoltageSeries> voltageHistory(
    String storeId,
    StaffEquipment equipment,
    DateTime from,
    DateTime to,
  ) async => VoltageSeries.fromJson(
    await _get(
      '${equipmentPath(storeId, equipment)}/measurements/series',
      query: {
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
        'buckets': 120,
      },
    ),
  );

  Future<StaffEquipmentDetail> detail(
    String storeId,
    StaffEquipment equipment,
  ) async {
    final path = equipmentPath(storeId, equipment);
    final results = await Future.wait([
      _get('$path/safety-status'),
      _get('$path/shutdown-protocol'),
    ]);
    return StaffEquipmentDetail(
      StaffSafety.fromJson(results[0]),
      StaffProtocol.fromJson(results[1]),
    );
  }
}

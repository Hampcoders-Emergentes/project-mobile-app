import '../../../core/network/api_payload.dart';
import '../domain/worker_monitoring_repository.dart';

ActiveWorkerAlerts activeWorkerAlertsFromJson(ApiObject payload) =>
    ActiveWorkerAlerts(
      hasCriticalLeakage: _flag(payload, 'hasCriticalLeakage'),
      items: apiList(payload, 'items', workerAlertFromJson),
      latestSequence: _sequence(payload['latestSequence']),
    );

WorkerAlertHistoryPage workerAlertHistoryPageFromJson(ApiObject payload) =>
    WorkerAlertHistoryPage(
      items: apiList(payload, 'items', workerAlertFromJson),
      page: _requiredPageNumber(payload, 'page', minimum: 1),
      pageSize: _requiredPageNumber(payload, 'pageSize', minimum: 1),
      totalItems: _requiredPageNumber(payload, 'totalItems'),
      totalPages: _requiredPageNumber(payload, 'totalPages'),
    );

int _requiredPageNumber(ApiObject payload, String key, {int minimum = 0}) {
  final value = payload[key];
  if (value is int && value >= minimum) return value;
  throw FormatException('Invalid history field: $key');
}

WorkerAlert workerAlertFromJson(ApiObject item) => WorkerAlert(
  id: _optionalText(item['id']),
  sequence: _sequence(item['sequence']),
  isCriticalLeakage: _flag(item, 'isCriticalLeakage'),
  equipmentId: apiText(item, 'equipmentId'),
  kind: switch (apiText(item, 'anomalyType')) {
    'CURRENT_LEAKAGE' => AlertKind.leakage,
    'SHORT_CIRCUIT_RISK' => AlertKind.shortCircuit,
    'MOISTURE_HAZARD' => AlertKind.moisture,
    'OVERVOLTAGE' => AlertKind.overvoltage,
    'MANUAL_REPORT' => AlertKind.manualReport,
    _ when item['source'] == 'MANUAL_REPORT' => AlertKind.manualReport,
    _ => AlertKind.other,
  },
  isCritical:
      _flag(item, 'isCriticalLeakage') ||
      apiText(item, 'severity') == 'CRITICAL',
  description: _optionalText(item['description']),
  origin: switch (item['source']) {
    'TELEMETRY' => AlertOrigin.sensor,
    'MANUAL_REPORT' => AlertOrigin.manualReport,
    _ => null,
  },
  status: switch (item['status']) {
    'OPEN' => AlertStatus.open,
    'ACKNOWLEDGED' => AlertStatus.acknowledged,
    'ASSIGNED' => AlertStatus.assigned,
    'RESOLVED' => AlertStatus.resolved,
    _ => null,
  },
  capturedAt: _timestamp(item['capturedAtUtc']),
  lastDetectedAt: _timestamp(item['lastDetectedAtUtc']),
  resolvedAt: _timestamp(item['resolvedAtUtc']),
  repeatCount: switch (item['repeatCount']) {
    final int count when count > 0 => count,
    _ => 0,
  },
);

String? _optionalText(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

DateTime? _timestamp(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;

int? _sequence(Object? value) => value is int && value >= 0 ? value : null;

bool _flag(ApiObject payload, String key) {
  final value = payload[key];
  if (value is bool) return value;
  throw FormatException('Invalid flag: $key');
}

import '../../core/network/api_payload.dart';

typedef ElectricalReading = ({
  DateTime capturedAt,
  double? voltage,
  double? current,
  double? frequency,
  double? powerKw,
  double? powerFactor,
  double? leakage,
  double? temperature,
  double? humidity,
  bool? surfaceMoisture,
});

double? _number(ApiObject data, String key) {
  final value = data[key];
  return value is num && value.isFinite ? value.toDouble() : null;
}

DateTime _time(ApiObject data, String key) =>
    DateTime.parse(apiText(data, key)).toUtc();

ElectricalReading _reading(ApiObject data) => (
  capturedAt: _time(data, 'capturedAtUtc'),
  voltage: _number(data, 'voltage'),
  current: _number(data, 'current'),
  frequency: _number(data, 'frequency'),
  powerKw: _number(data, 'activePowerKw'),
  powerFactor: _number(data, 'powerFactor'),
  leakage: _number(data, 'leakageCurrentAmps'),
  temperature: _number(data, 'temperatureCelsius'),
  humidity: _number(data, 'relativeHumidityPercent'),
  surfaceMoisture: data['panelSurfaceMoistureDetected'] is bool
      ? data['panelSurfaceMoistureDetected'] as bool
      : null,
);

enum EquipmentRisk {
  critical('Riesgo crítico'),
  warning('Advertencia'),
  safe('Dentro de límites'),
  disconnected('Sin conexión'),
  unknown('Sin supervisión');

  const EquipmentRisk(this.label);
  final String label;

  static EquipmentRisk parse(Object? value) => switch (value) {
    'CRITICAL_RISK' => critical,
    'WARNING' => warning,
    'SAFE' => safe,
    'DISCONNECTED' => disconnected,
    _ => unknown,
  };
}

final class MonitoredEquipment {
  const MonitoredEquipment({
    required this.id,
    required this.name,
    required this.area,
    required this.risk,
    required this.supervised,
    required this.doNotOperate,
  });

  factory MonitoredEquipment.fromJson(ApiObject data) => MonitoredEquipment(
    id: apiText(data, 'equipmentId'),
    name: apiText(data, 'name'),
    area: apiText(data, 'areaName'),
    risk: EquipmentRisk.parse(data['riskLevel']),
    supervised: data['isSupervised'] == true,
    doNotOperate: data['doNotOperate'] == true,
  );

  final String id, name, area;
  final EquipmentRisk risk;
  final bool supervised, doNotOperate;
}

final class EquipmentTelemetry {
  const EquipmentTelemetry(this.equipment, this.reading, this.reasons);

  factory EquipmentTelemetry.fromJson(ApiObject data) {
    final equipment = MonitoredEquipment.fromJson(data);
    final reading = data['lastReading'];
    final reasons = data['reasons'];
    final details = data['reasonDetails'];
    return EquipmentTelemetry(
      equipment,
      equipment.supervised && reading != null
          ? _reading(apiObject(reading))
          : null,
      reasons is List
          ? [
              for (final (index, reason) in reasons.indexed)
                if (reason is String)
                  _reason(
                    reason,
                    details is List && index < details.length
                        ? details[index]
                        : null,
                  ),
            ]
          : const [],
    );
  }

  final MonitoredEquipment equipment;
  final ElectricalReading? reading;
  final List<String> reasons;

  static String _reason(String fallback, Object? detail) {
    if (detail is! Map) return fallback;
    final values = detail['values'];
    if (values is! Map) return fallback;
    final value = values['value'];
    final limit = values['limit'];
    return switch (detail['code']) {
      'LEAKAGE_AT_ALERT_LIMIT' when value is String && limit is String =>
        'Fuga de corriente de $value A · límite de $limit A.',
      'NO_SENSOR' => 'El equipo no tiene sensor vinculado.',
      'NO_TELEMETRY_YET' => 'El sensor aún no registra mediciones.',
      'WITHIN_LIMITS' => 'Las lecturas están dentro de los límites.',
      _ => fallback,
    };
  }
}

typedef VoltageRange = ({double min, double average, double max});
typedef VoltageBucket = ({
  DateTime start,
  int count,
  int anomalyCount,
  VoltageRange voltage,
  double? averageTemperature,
});

final class VoltageSeries {
  VoltageSeries.fromJson(ApiObject data)
    : from = _time(data, 'fromUtc'),
      to = _time(data, 'toUtc'),
      bucketSeconds = _int(data, 'bucketSeconds'),
      totalReadings = _int(data, 'totalReadings'),
      buckets = apiList(data, 'buckets', _bucket) {
    if (bucketSeconds <= 0 || !to.isAfter(from)) {
      throw const FormatException('Invalid series range');
    }
  }

  final DateTime from, to;
  final int bucketSeconds, totalReadings;
  final List<VoltageBucket> buckets;

  static int _int(ApiObject data, String key) {
    final value = data[key];
    if (value is int && value >= 0) return value;
    throw FormatException('Invalid series field: $key');
  }

  static VoltageBucket _bucket(ApiObject data) {
    final voltage = apiObject(data['voltage']);
    final min = _number(voltage, 'min');
    final average = _number(voltage, 'avg');
    final max = _number(voltage, 'max');
    if (min == null ||
        average == null ||
        max == null ||
        min > average ||
        average > max) {
      throw const FormatException('Invalid voltage range');
    }
    final temperature = data['temperatureCelsius'];
    return (
      start: _time(data, 'startUtc'),
      count: _int(data, 'count'),
      anomalyCount: _int(data, 'anomalyCount'),
      voltage: (min: min, average: average, max: max),
      averageTemperature: temperature == null
          ? null
          : _number(apiObject(temperature), 'avg'),
    );
  }
}

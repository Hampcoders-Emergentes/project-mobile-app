import 'staff_models.dart';

enum StaffEnergyPeriod {
  day('Día', 'hourly'),
  week('Semana', 'daily'),
  month('Mes', 'daily');

  const StaffEnergyPeriod(this.label, this.granularity);

  final String label;
  final String granularity;

  StaffEnergyRange range(DateTime now) {
    final end = now.toUtc();
    final day = DateTime.utc(end.year, end.month, end.day);
    final from = switch (this) {
      StaffEnergyPeriod.day => day,
      StaffEnergyPeriod.week => day.subtract(Duration(days: day.weekday - 1)),
      StaffEnergyPeriod.month => DateTime.utc(end.year, end.month),
    };
    final previousFrom = switch (this) {
      StaffEnergyPeriod.day => from.subtract(const Duration(days: 1)),
      StaffEnergyPeriod.week => from.subtract(const Duration(days: 7)),
      StaffEnergyPeriod.month => DateTime.utc(end.year, end.month - 1),
    };
    final previousTo = previousFrom.add(end.difference(from));
    return (
      from: from,
      to: end,
      previousFrom: previousFrom,
      previousTo: previousTo.isAfter(from) ? from : previousTo,
    );
  }

  int bucket(DateTime from, DateTime start) => switch (this) {
    StaffEnergyPeriod.day => start.difference(from).inHours ~/ 4,
    StaffEnergyPeriod.week => start.difference(from).inDays,
    StaffEnergyPeriod.month => start.difference(from).inDays ~/ 7,
  };

  List<String> labels(DateTime from) => switch (this) {
    StaffEnergyPeriod.day => ['00 h', '04 h', '08 h', '12 h', '16 h', '20 h'],
    StaffEnergyPeriod.week => ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'],
    StaffEnergyPeriod.month => [
      '1–7',
      '8–14',
      '15–21',
      '22–28',
      if (DateTime.utc(from.year, from.month + 1, 0).day > 28) '29+',
    ],
  };
}

typedef StaffEnergyRange = ({
  DateTime from,
  DateTime to,
  DateTime previousFrom,
  DateTime previousTo,
});

typedef StaffEnergyBar = ({String label, double? kwh});

final class StaffEnergyUsage {
  StaffEnergyUsage.fromJson(Json json, StaffEnergyPeriod period, DateTime from)
    : totalKwh = (json['totalKwh'] as num).toDouble(),
      hasSamples = jsonItems(
        json['equipment'],
      ).any((item) => (item['sampleCount'] as num) > 0),
      bars = _bars(jsonItems(json['series']), period, from);

  final double totalKwh;
  final bool hasSamples;
  final List<StaffEnergyBar> bars;

  static List<StaffEnergyBar> _bars(
    List<Json> series,
    StaffEnergyPeriod period,
    DateTime from,
  ) {
    final labels = period.labels(from);
    final values = List<double?>.filled(labels.length, null);
    for (final row in series) {
      final start = DateTime.parse(row['startUtc'] as String).toUtc();
      if (start.isBefore(from)) continue;
      final index = period.bucket(from, start);
      final kwh = (row['kwh'] as num).toDouble();
      if (index < values.length && kwh.isFinite && kwh >= 0) {
        values[index] = (values[index] ?? 0) + kwh;
      }
    }
    return [
      for (final (index, label) in labels.indexed)
        (label: label, kwh: values[index]),
    ];
  }
}

final class StaffEnergyProjection {
  StaffEnergyProjection.fromJson(Json json)
    : amount = (json['projectedCost'] as num).toDouble(),
      currency = json['currency'] as String,
      preliminary = json['isPreliminary'] == true,
      staleTariff = json['isStaleTariff'] == true,
      hasReadings = jsonItems(json['daily']).isNotEmpty;

  final double amount;
  final String currency;
  final bool preliminary;
  final bool staleTariff;
  final bool hasReadings;
}

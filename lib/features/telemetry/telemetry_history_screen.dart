import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/widgets/account_more.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/worker_notice.dart';
import 'telemetry_data.dart';
import 'telemetry_screen.dart';

class TelemetryHistoryScreen extends StatefulWidget {
  const TelemetryHistoryScreen({
    super.key,
    required this.name,
    required this.area,
    required this.load,
  });

  final String name, area;
  final Future<VoltageSeries> Function(DateTime from, DateTime to) load;

  @override
  State<TelemetryHistoryScreen> createState() => _TelemetryHistoryScreenState();
}

class _TelemetryHistoryScreenState extends State<TelemetryHistoryScreen> {
  late Future<VoltageSeries> _history;
  VoltageBucket? _selected;

  @override
  void initState() {
    super.initState();
    _history = _load();
  }

  Future<VoltageSeries> _load() {
    final now = DateTime.now().toUtc();
    return widget.load(now.subtract(const Duration(hours: 24)), now);
  }

  Future<void> _refresh() async {
    setState(() {
      _selected = null;
      _history = _load();
    });
    try {
      await _history;
    } catch (_) {
      // Displayed in the history content.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: AccountMoreBar.maybeOf(context),
    backgroundColor: AppColors.background,
    appBar: AppBar(
      title: const Text('Historial de telemetría'),
      backgroundColor: AppColors.appBarBg,
      foregroundColor: AppColors.darkNavy,
      leading: IconButton(
        tooltip: 'Volver al equipo',
        onPressed: () => Navigator.of(context).pop(),
        icon: const BackButtonIcon(),
      ),
    ),
    body: RefreshIndicator(
      onRefresh: _refresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Vista de encargado'),
              const SizedBox(height: 8),
              Text(
                widget.name,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              Text(widget.area),
              const SizedBox(height: 16),
              FutureBuilder<VoltageSeries>(
                future: _history,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator(
                      semanticsLabel: 'Consultando historial',
                    );
                  }
                  if (snapshot.hasError || !snapshot.hasData) {
                    return WorkerNotice(
                      icon: Icons.show_chart,
                      title: 'Historial no disponible',
                      message:
                          'Comprueba que tu cuenta tenga acceso al equipo.',
                      action: TextButton(
                        onPressed: _refresh,
                        child: const Text('Volver a consultar'),
                      ),
                    );
                  }
                  final series = snapshot.requireData;
                  if (series.buckets.isEmpty) {
                    return const TelemetryCard(
                      child: Text('Sin lecturas en las últimas 24 horas.'),
                    );
                  }
                  final buckets = [...series.buckets]
                    ..sort((a, b) => a.start.compareTo(b.start));
                  final bucket = _selected ?? buckets.last;
                  final selectedIndex = buckets.indexOf(bucket);
                  final end = bucket.start.add(
                    Duration(seconds: series.bucketSeconds),
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TelemetryCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tensión (V)',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${telemetryTime(context, series.from)} al '
                              '${telemetryTime(context, series.to)}',
                            ),
                            Text(
                              'Intervalos de ${_interval(series.bucketSeconds)} · hora del dispositivo',
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Línea: promedio · Banda: mínimo a máximo',
                            ),
                            const SizedBox(height: 16),
                            _VoltageChart(
                              series: series,
                              onSelect: (value) =>
                                  setState(() => _selected = value),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Los intervalos sin lecturas interrumpen la línea.',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      TelemetryCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Intervalo · ${telemetryTime(context, bucket.start)}',
                            ),
                            Text(
                              'Hasta ${telemetryTime(context, end.isAfter(series.to) ? series.to : end)}',
                            ),
                            Text(
                              '${bucket.count} lecturas · ${bucket.anomalyCount} anomalías',
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 20,
                              runSpacing: 12,
                              children: [
                                TelemetryValue(
                                  'Mínima',
                                  measurement(bucket.voltage.min, 'V'),
                                ),
                                TelemetryValue(
                                  'Promedio',
                                  measurement(bucket.voltage.average, 'V'),
                                ),
                                TelemetryValue(
                                  'Máxima',
                                  measurement(bucket.voltage.max, 'V'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Temperatura promedio · ${measurement(bucket.averageTemperature, '°C')}',
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                TextButton(
                                  onPressed: selectedIndex > 0
                                      ? () => setState(
                                          () => _selected =
                                              buckets[selectedIndex - 1],
                                        )
                                      : null,
                                  child: const Text('Anterior'),
                                ),
                                TextButton(
                                  onPressed: selectedIndex < buckets.length - 1
                                      ? () => setState(
                                          () => _selected =
                                              buckets[selectedIndex + 1],
                                        )
                                      : null,
                                  child: const Text('Siguiente'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );

  String _interval(int seconds) =>
      seconds % 60 == 0 ? '${seconds ~/ 60} min' : '$seconds s';
}

class _VoltageChart extends StatelessWidget {
  const _VoltageChart({required this.series, required this.onSelect});

  final VoltageSeries series;
  final ValueChanged<VoltageBucket> onSelect;

  @override
  Widget build(BuildContext context) {
    double x(DateTime time) =>
        time.difference(series.from).inMilliseconds / 60000;

    final sorted = [...series.buckets]
      ..sort((a, b) => a.start.compareTo(b.start));
    final groups = <List<VoltageBucket>>[];
    for (final bucket in sorted) {
      if (groups.isEmpty ||
          bucket.start.difference(groups.last.last.start) >
              Duration(seconds: series.bucketSeconds)) {
        groups.add([bucket]);
      } else {
        groups.last.add(bucket);
      }
    }

    final bars = <LineChartBarData>[];
    final ranges = <BetweenBarsData>[];
    final averages = <int, List<VoltageBucket>>{};
    for (final group in groups) {
      final minIndex = bars.length;
      bars.addAll([
        for (final selector in [
          (VoltageRange v) => v.min,
          (VoltageRange v) => v.max,
        ])
          LineChartBarData(
            spots: [
              for (final item in group)
                FlSpot(x(item.start), selector(item.voltage)),
            ],
            color: Colors.transparent,
            dotData: const FlDotData(show: false),
          ),
      ]);
      ranges.add(
        BetweenBarsData(
          fromIndex: minIndex,
          toIndex: minIndex + 1,
          color: AppColors.drawerActiveBg,
        ),
      );
      averages[bars.length] = group;
      bars.add(
        LineChartBarData(
          spots: [
            for (final item in group)
              FlSpot(x(item.start), item.voltage.average),
          ],
          color: AppColors.primaryBlue,
          barWidth: 2.5,
          dotData: FlDotData(show: group.length < 4),
        ),
      );
    }
    final minY = sorted
        .map((bucket) => bucket.voltage.min)
        .reduce((a, b) => a < b ? a : b);
    final maxY = sorted
        .map((bucket) => bucket.voltage.max)
        .reduce((a, b) => a > b ? a : b);
    final ticks = x(series.to) / 4;
    final labels = MaterialLocalizations.of(context);
    return SizedBox(
      height: 210,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: x(series.to),
          minY: minY - 1,
          maxY: maxY + 1,
          clipData: const FlClipData.all(),
          borderData: FlBorderData(show: false),
          gridData: const FlGridData(drawVerticalLine: false),
          lineBarsData: bars,
          betweenBarsData: ranges,
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: true, reservedSize: 42),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: ticks,
                reservedSize: 26,
                getTitlesWidget: (value, meta) {
                  final time = series.from
                      .add(Duration(milliseconds: (value * 60000).round()))
                      .toLocal();
                  return SideTitleWidget(
                    meta: meta,
                    fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                    child: Text(
                      labels.formatTimeOfDay(
                        TimeOfDay.fromDateTime(time),
                        alwaysUse24HourFormat: true,
                      ),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            handleBuiltInTouches: false,
            touchCallback: (event, response) {
              if (event is! FlTapUpEvent) return;
              for (final spot
                  in response?.lineBarSpots ?? const <TouchLineBarSpot>[]) {
                final group = averages[spot.barIndex];
                if (group != null) {
                  onSelect(group[spot.spotIndex]);
                  return;
                }
              }
            },
          ),
        ),
        duration: Duration.zero,
      ),
    );
  }
}

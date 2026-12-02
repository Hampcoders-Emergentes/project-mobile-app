import 'dart:math' as math;

import 'package:file_saver/file_saver.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/account_more.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../../telemetry/telemetry_screen.dart' show TelemetryCard;
import '../data/staff_api.dart';
import '../data/staff_energy_repository.dart';
import '../domain/staff_energy.dart';
import '../domain/staff_models.dart';
import 'staff_energy_maintenance.dart';

class StaffEnergyScreen extends StatefulWidget {
  const StaffEnergyScreen({
    super.key,
    required this.store,
    required this.repository,
    this.navigation,
  });

  final StaffStore store;
  final StaffEnergyRepository repository;
  final Widget? navigation;

  @override
  State<StaffEnergyScreen> createState() => _StaffEnergyScreenState();
}

class _StaffEnergyScreenState extends State<StaffEnergyScreen> {
  StaffEnergyPeriod _period = StaffEnergyPeriod.month;
  late StaffEnergyRange _range;
  late Future<StaffEnergyUsage> _usage;
  late Future<StaffEnergyProjection?> _projection;
  late Future<double?> _comparison;
  var _maintenanceVersion = 0;
  var _exporting = false;

  @override
  void initState() {
    super.initState();
    _loadUsage();
    _projection = _loadProjection();
  }

  void _loadUsage() {
    _range = _period.range(DateTime.now());
    _usage = widget.repository.usage(_period, _range);
    _comparison = widget.repository
        .change(_range)
        .then(
          (change) => change,
          onError: (Object error, StackTrace stack) => null,
        );
  }

  Future<StaffEnergyProjection?> _loadProjection() =>
      widget.repository.projection().then<StaffEnergyProjection?>(
        (projection) => projection,
        onError: (Object error, StackTrace stack) => null,
      );

  Future<void> _refresh() async {
    setState(() {
      _loadUsage();
      _projection = _loadProjection();
      _maintenanceVersion++;
    });
    try {
      await _usage;
    } catch (_) {
      // The consumption card shows the error and a retry action.
    }
  }

  Future<void> _export() async {
    if (_exporting) return;
    final range = _range;
    setState(() => _exporting = true);
    try {
      final format = await showDialog<String>(
        context: context,
        useRootNavigator: false,
        builder: (context) => SimpleDialog(
          title: const Text('Exportar reporte'),
          children: [
            for (final format in ['csv', 'pdf'])
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(format),
                child: Text(format.toUpperCase()),
              ),
          ],
        ),
      );
      if (!mounted || format == null) return;
      final bytes = await widget.repository.report(range, format);
      if (!mounted) return;
      final name =
          'electrolink-consumo-${range.from.toIso8601String().substring(0, 10)}';
      final mime = format == 'pdf' ? MimeType.pdf : MimeType.csv;
      final saver = FileSaver.instance;
      if (kIsWeb) {
        await saver.saveFile(
          name: name,
          bytes: bytes,
          fileExtension: format,
          mimeType: mime,
        );
      } else {
        final saved = await saver.saveAs(
          name: name,
          bytes: bytes,
          fileExtension: format,
          mimeType: mime,
        );
        if (saved == null || saved.isEmpty) return;
      }
      if (mounted) _message('Reporte ${format.toUpperCase()} exportado.');
    } catch (error) {
      if (mounted) _message(staffError(error));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Scaffold(
      bottomNavigationBar: switch (widget.navigation) {
        final navigation? => IgnorePointer(
          ignoring: _exporting,
          child: navigation,
        ),
        null => AccountMoreBar.maybeOf(context, enabled: !_exporting),
      },
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarBg,
        foregroundColor: AppColors.darkNavy,
        toolbarHeight: 70,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Energía'),
            Text(
              widget.store.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: EdgeInsets.all(tokens.spacing),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  TelemetryCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SectionHeader('Consumo y proyección'),
                        SizedBox(height: tokens.gap),
                        _PeriodSelector(
                          period: _period,
                          onSelected: (period) => setState(() {
                            _period = period;
                            _loadUsage();
                          }),
                        ),
                        SizedBox(height: tokens.spacing),
                        FutureBuilder<StaffEnergyUsage>(
                          future: _usage,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState !=
                                ConnectionState.done) {
                              return const LinearProgressIndicator(
                                semanticsLabel: 'Consultando consumo',
                              );
                            }
                            if (snapshot.hasError) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'No se pudo consultar el consumo.',
                                  ),
                                  TextButton(
                                    onPressed: _refresh,
                                    child: const Text('Reintentar'),
                                  ),
                                ],
                              );
                            }
                            final usage = snapshot.requireData;
                            if (!usage.hasSamples) {
                              return const Text('Sin lecturas en el período.');
                            }
                            if (!usage.bars.any((bar) => bar.kwh != null)) {
                              return const Text(
                                'Lecturas insuficientes para calcular el consumo.',
                              );
                            }
                            return _consumption(context, usage);
                          },
                        ),
                        if (_period == StaffEnergyPeriod.month)
                          FutureBuilder<StaffEnergyProjection?>(
                            future: _projection,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState !=
                                  ConnectionState.done) {
                                return const SizedBox.shrink();
                              }
                              final data = snapshot.data;
                              if (data == null || !data.hasReadings) {
                                return const Padding(
                                  padding: EdgeInsets.only(top: 12),
                                  child: Text(
                                    'Proyección mensual no disponible.',
                                  ),
                                );
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(
                                  [
                                    'Costo estimado al cierre: ${data.currency == 'PEN' ? 'S/' : data.currency} ${_energyNumber(data.amount)}',
                                    if (data.preliminary)
                                      'Estimación preliminar',
                                    if (data.staleTariff)
                                      'Tarifa pendiente de actualización',
                                  ].join('\n'),
                                  style: const TextStyle(
                                    color: AppColors.idText,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.sectionGap),
                  StaffEnergyMaintenance(
                    key: ValueKey(_maintenanceVersion),
                    repository: widget.repository,
                  ),
                  SizedBox(height: tokens.spacing),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.drawerBg,
                      foregroundColor: AppColors.primaryBlue,
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _exporting ? null : _export,
                    icon: const Icon(Icons.file_download_outlined),
                    label: Text(
                      _exporting
                          ? 'Preparando reporte…'
                          : 'Exportar reporte CSV/PDF',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _consumption(BuildContext context, StaffEnergyUsage usage) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${_energyNumber(usage.totalKwh)} kWh',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: AppColors.darkNavy,
              fontWeight: FontWeight.w800,
            ),
          ),
          FutureBuilder<double?>(
            future: _comparison,
            builder: (context, snapshot) {
              final change = snapshot.connectionState == ConnectionState.done
                  ? snapshot.data
                  : null;
              if (change == null) return const SizedBox.shrink();
              final label =
                  '${change > 0 ? '+' : ''}${_energyNumber(change)} % vs. período anterior';
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: change < 0 ? AppColors.greenBg : AppColors.drawerBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      Text(
        _consumptionPeriod(_period, _range),
        style: const TextStyle(color: AppColors.idText),
      ),
      if (usage.bars.any((bar) => bar.kwh != null)) ...[
        const SizedBox(height: 12),
        _EnergyChart(bars: usage.bars),
      ],
    ],
  );
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({required this.period, required this.onSelected});

  final StaffEnergyPeriod period;
  final ValueChanged<StaffEnergyPeriod> onSelected;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.lightGray,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final option in StaffEnergyPeriod.values)
            Expanded(
              child: Semantics(
                selected: option == period,
                child: TextButton(
                  onPressed: () {
                    if (option != period) onSelected(option);
                  },
                  style: TextButton.styleFrom(
                    backgroundColor: option == period
                        ? AppColors.surface
                        : Colors.transparent,
                    foregroundColor: AppColors.darkNavy,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: const Size(48, 48),
                  ),
                  child: Text(option.label, textAlign: TextAlign.center),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _EnergyChart extends StatelessWidget {
  const _EnergyChart({required this.bars});

  final List<StaffEnergyBar> bars;

  @override
  Widget build(BuildContext context) {
    final max = bars.fold<double>(0, (max, bar) => math.max(max, bar.kwh ?? 0));
    final limit = max > 0 ? max * 1.2 : 1.0;
    final last = bars.lastIndexWhere((bar) => bar.kwh != null);
    final labelStyle = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: AppColors.idText);
    final compactLabels = MediaQuery.textScalerOf(context).scale(12) > 16;
    return Semantics(
      label:
          'Consumo por intervalo. ${bars.map((bar) => '${bar.label}: ${bar.kwh == null ? 'sin datos' : '${_energyNumber(bar.kwh!)} kWh'}').join('. ')}',
      child: SizedBox(
        height: 160,
        child: BarChart(
          BarChartData(
            minY: 0,
            maxY: limit,
            borderData: FlBorderData(show: false),
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: limit / 2,
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 52,
                  interval: limit / 2,
                  getTitlesWidget: (value, meta) =>
                      Text(_energyNumber(value), style: labelStyle),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  getTitlesWidget: (value, meta) {
                    final index = value.toInt();
                    return index >= 0 &&
                            index < bars.length &&
                            (!compactLabels || index.isEven)
                        ? Text(bars[index].label, style: labelStyle)
                        : const SizedBox.shrink();
                  },
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                    BarTooltipItem(
                      '${bars[group.x].label}\n${_energyNumber(rod.toY)} kWh',
                      const TextStyle(color: Colors.white),
                    ),
              ),
            ),
            barGroups: [
              for (final (index, bar) in bars.indexed)
                BarChartGroupData(
                  x: index,
                  barRods: [
                    if (bar.kwh case final kwh?)
                      BarChartRodData(
                        toY: kwh,
                        color: index == last
                            ? AppColors.primaryBlue
                            : AppColors.drawerActiveBg,
                        width: bars.length > 5 ? 15 : 24,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(5),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
        ),
      ),
    );
  }
}

String _consumptionPeriod(StaffEnergyPeriod period, StaffEnergyRange range) {
  const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  final start = range.from;
  final month = months[start.month - 1];
  return switch (period) {
    StaffEnergyPeriod.day => 'Consumo del ${start.day} de $month · UTC',
    StaffEnergyPeriod.week => 'Semana del ${start.day} de $month · UTC',
    StaffEnergyPeriod.month => 'Consumo de $month · UTC',
  };
}

String _energyNumber(num value) {
  final digits = value.abs() > 0 && value.abs() < 0.01 ? 4 : 2;
  return value.toStringAsFixed(digits).replaceFirst(RegExp(r'\.?0+$'), '');
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/widgets/account_more.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/worker_notice.dart';
import 'telemetry_data.dart';

class EquipmentTelemetryScreen extends StatefulWidget {
  const EquipmentTelemetryScreen({
    super.key,
    required this.name,
    required this.area,
    required this.load,
    this.openHistory,
  });

  final String name;
  final String area;
  final Future<EquipmentTelemetry> Function() load;
  final VoidCallback? openHistory;

  @override
  State<EquipmentTelemetryScreen> createState() =>
      _EquipmentTelemetryScreenState();
}

class _EquipmentTelemetryScreenState extends State<EquipmentTelemetryScreen> {
  late Future<EquipmentTelemetry> _telemetry;
  late final Timer _poll;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _telemetry = _load();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (ModalRoute.of(context)?.isCurrent == true &&
          (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
        _refresh();
      }
    });
  }

  Future<EquipmentTelemetry> _load() async {
    _loading = true;
    try {
      return await widget.load();
    } finally {
      _loading = false;
    }
  }

  Future<void> _refresh() async {
    if (!_loading) setState(() => _telemetry = _load());
    try {
      await _telemetry;
    } catch (_) {
      // FutureBuilder renders the failure and the retry action.
    }
  }

  @override
  void dispose() {
    _poll.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: AccountMoreBar.maybeOf(context),
    backgroundColor: AppColors.background,
    appBar: AppBar(
      title: const Text('Telemetría'),
      backgroundColor: AppColors.appBarBg,
      foregroundColor: AppColors.darkNavy,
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
              Text(
                widget.name,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 4),
              Text(widget.area),
              if (widget.openHistory case final open?) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: open,
                  icon: const Icon(Icons.show_chart_rounded),
                  label: const Text('Ver historial'),
                ),
              ],
              const SizedBox(height: 16),
              FutureBuilder<EquipmentTelemetry>(
                future: _telemetry,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return WorkerNotice(
                      icon: Icons.sensors_off,
                      title: 'Telemetría no disponible',
                      message: 'No se pudo consultar la última lectura.',
                      action: TextButton(
                        onPressed: _refresh,
                        child: const Text('Reintentar'),
                      ),
                    );
                  }
                  if (snapshot.data case final data?) {
                    return _TelemetryReadings(data: data);
                  }
                  return const LinearProgressIndicator(
                    semanticsLabel: 'Consultando telemetría',
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _TelemetryReadings extends StatelessWidget {
  const _TelemetryReadings({required this.data});
  final EquipmentTelemetry data;

  @override
  Widget build(BuildContext context) {
    final reading = data.reading;
    final equipment = data.equipment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reading != null) ...[
          Text('Captura: ${telemetryTime(context, reading.capturedAt)}'),
          const SizedBox(height: 12),
        ],
        WorkerNotice(
          icon: Icons.shield_outlined,
          title: equipment.risk.label,
          tone: riskTone(equipment.risk),
          message: [
            ...data.reasons,
            if (equipment.doNotOperate)
              'No operes el equipo y avisa al encargado.',
            if (!equipment.supervised)
              'Consulta al encargado antes de confiar en este equipo.',
          ].join('\n'),
        ),
        const SizedBox(height: 16),
        if (reading == null)
          const TelemetryCard(child: Text('Sin lectura reciente del equipo.'))
        else ...[
          TelemetryCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Lecturas eléctricas',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 18,
                  runSpacing: 14,
                  children: [
                    TelemetryValue(
                      'Tensión',
                      measurement(reading.voltage, 'V'),
                    ),
                    TelemetryValue(
                      'Corriente',
                      measurement(reading.current, 'A'),
                    ),
                    TelemetryValue(
                      'Frecuencia',
                      measurement(reading.frequency, 'Hz'),
                    ),
                    TelemetryValue(
                      'Potencia activa',
                      measurement(reading.powerKw, 'kW', decimals: 2),
                    ),
                    TelemetryValue(
                      'Factor de potencia',
                      measurement(reading.powerFactor, '', decimals: 2),
                    ),
                    TelemetryValue(
                      'Fuga',
                      measurement(reading.leakage, 'A', decimals: 2),
                    ),
                  ],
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
                  'Sensores adicionales',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 18,
                  runSpacing: 14,
                  children: [
                    TelemetryValue(
                      'Temperatura',
                      measurement(reading.temperature, '°C'),
                    ),
                    TelemetryValue(
                      'Humedad relativa',
                      measurement(reading.humidity, '%'),
                    ),
                    TelemetryValue(
                      'Humedad superficial',
                      switch (reading.surfaceMoisture) {
                        true => 'Detectada',
                        false => 'No detectada',
                        null => 'Sin lectura',
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class TelemetryCard extends StatelessWidget {
  const TelemetryCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: AppColors.surface,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: AppColors.lightGray),
    ),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
}

class TelemetryValue extends StatelessWidget {
  const TelemetryValue(this.label, this.value, {super.key});

  final String label, value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: TextStyle(color: AppColors.idText)),
      const SizedBox(height: 4),
      Text(
        value,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          color: AppColors.darkNavy,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

String measurement(double? value, String unit, {int decimals = 1}) =>
    value == null
    ? 'Sin lectura'
    : '${value.toStringAsFixed(decimals)}${unit.isEmpty ? '' : ' $unit'}';

String telemetryTime(BuildContext context, DateTime timestamp) {
  final local = timestamp.toLocal();
  final localization = MaterialLocalizations.of(context);
  return '${localization.formatCompactDate(local)} · ${localization.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: true)}';
}

WorkerNoticeTone riskTone(EquipmentRisk risk) => switch (risk) {
  EquipmentRisk.critical => WorkerNoticeTone.critical,
  EquipmentRisk.warning => WorkerNoticeTone.caution,
  EquipmentRisk.safe => WorkerNoticeTone.success,
  _ => WorkerNoticeTone.neutral,
};

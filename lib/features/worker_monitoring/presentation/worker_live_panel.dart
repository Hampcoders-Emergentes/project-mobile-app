import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/worker_notice.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../../telemetry/telemetry_data.dart';
import '../../telemetry/telemetry_screen.dart';
import '../domain/worker_telemetry_repository.dart';

typedef _PanelData = ({
  List<MonitoredEquipment> equipment,
  EquipmentTelemetry? featured,
});

class WorkerLivePanel extends StatefulWidget {
  const WorkerLivePanel({
    super.key,
    required this.repository,
    required this.storeId,
    required this.criticalAlerts,
  });

  final WorkerTelemetryRepository repository;
  final String storeId;
  final int? criticalAlerts;

  @override
  State<WorkerLivePanel> createState() => WorkerLivePanelState();
}

class WorkerLivePanelState extends State<WorkerLivePanel> {
  late Future<_PanelData> _panel;
  late final Timer _poll;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _panel = _load();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (ModalRoute.of(context)?.isCurrent == true &&
          (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
        refresh();
      }
    });
  }

  Future<_PanelData> _load() async {
    _loading = true;
    try {
      final equipment = (await widget.repository.loadMonitoredEquipment(
        widget.storeId,
      )).toList();
      equipment.sort((a, b) {
        final severity = a.risk.index.compareTo(b.risk.index);
        return severity == 0 ? a.name.compareTo(b.name) : severity;
      });
      final selected = equipment.where((item) => item.supervised).firstOrNull;
      EquipmentTelemetry? featured;
      if (selected != null) {
        try {
          featured = await widget.repository.loadEquipmentTelemetry(
            selected.id,
          );
          equipment[equipment.indexOf(selected)] = featured.equipment;
        } catch (_) {
          // The list is still valid when the separate reading request fails.
        }
      }
      return (equipment: equipment, featured: featured);
    } finally {
      _loading = false;
    }
  }

  Future<void> refresh() async {
    if (!_loading) setState(() => _panel = _load());
    try {
      await _panel;
    } catch (_) {
      // The panel exposes failures with a retry action.
    }
  }

  @override
  void dispose() {
    _poll.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_PanelData>(
    future: _panel,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return WorkerNotice(
          icon: Icons.sensors_off,
          title: 'No se pudieron consultar los equipos',
          action: TextButton(
            onPressed: refresh,
            child: const Text('Reintentar'),
          ),
        );
      }
      final data = snapshot.data;
      if (data == null) {
        return const LinearProgressIndicator(
          semanticsLabel: 'Consultando equipos del local',
        );
      }
      final equipment = data.equipment;
      final reading = data.featured?.reading;
      final supervised = equipment.where((item) => item.supervised).length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TelemetryCard(
            child: Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                TelemetryValue(
                  'Alertas críticas visibles',
                  widget.criticalAlerts?.toString() ?? 'Sin datos',
                ),
                TelemetryValue(
                  'Equipos supervisados',
                  '$supervised de ${equipment.length}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Equipos del local',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          if (equipment.isEmpty)
            const TelemetryCard(
              child: Text('Este local aún no tiene equipos registrados.'),
            ),
          for (final item in equipment)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: WorkerNotice(
                icon: item.supervised ? Icons.sensors : Icons.sensors_off,
                title: item.name,
                tone: riskTone(item.risk),
                badge: StatusChip(
                  item.risk.label,
                  tone: riskTone(item.risk),
                  icon: Icons.shield_outlined,
                ),
                message: [
                  item.area,
                  if (item.doNotOperate) 'No operar',
                  if (item.id == data.featured?.equipment.id && reading != null)
                    '${measurement(reading.voltage, 'V')} · ${measurement(reading.current, 'A')} · ${measurement(reading.powerKw, 'kW', decimals: 2)}',
                ].join('\n'),
                action: TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => EquipmentTelemetryScreen(
                        name: item.name,
                        area: item.area,
                        load: () =>
                            widget.repository.loadEquipmentTelemetry(item.id),
                      ),
                    ),
                  ),
                  child: const Text('Ver telemetría'),
                ),
              ),
            ),
        ],
      );
    },
  );
}

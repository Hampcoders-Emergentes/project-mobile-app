import 'package:flutter/material.dart';

import '../../../core/theme/worker_notice.dart';
import '../domain/worker_monitoring_repository.dart';
import 'worker_monitoring_controller.dart';

class WorkerAlertsSection extends StatelessWidget {
  const WorkerAlertsSection({
    super.key,
    required this.result,
    required this.equipmentNames,
    required this.loading,
    required this.onRefresh,
    this.liveDisconnected = false,
  });

  final MonitoringResult<ActiveWorkerAlerts> result;
  final Map<String, String> equipmentNames;
  final bool loading;
  final VoidCallback onRefresh;
  final bool liveDisconnected;

  @override
  Widget build(BuildContext context) {
    final alerts = result.data?.items ?? const <WorkerAlert>[];
    final critical = alerts.where((alert) => alert.isCritical);
    final others = alerts.where((alert) => !alert.isCritical);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!liveDisconnected &&
            result.failure == null &&
            alerts.isNotEmpty) ...[
          WorkerNotice(
            icon: critical.isNotEmpty
                ? Icons.warning_amber_rounded
                : Icons.info_outline,
            tone: critical.isNotEmpty
                ? WorkerNoticeTone.critical
                : WorkerNoticeTone.caution,
            title: critical.isNotEmpty
                ? 'Peligro eléctrico'
                : 'Trabaja con precaución',
            message: critical.isNotEmpty
                ? 'Revisa primero las alertas críticas.'
                : 'Revisa las alertas activas de tu local.',
          ),
          const SizedBox(height: 20),
        ],
        Semantics(
          header: true,
          child: Text(
            'Alertas activas',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 10),
        if (result.failure != null)
          WorkerNotice(
            icon: Icons.sync_problem_outlined,
            tone: WorkerNoticeTone.caution,
            title: result.data == null
                ? 'No se pudieron consultar las alertas.'
                : 'Las alertas pueden estar desactualizadas',
            message: result.data == null
                ? 'Revisa tu conexión e intenta actualizar.'
                : 'Se muestran las alertas de la última consulta.',
            action: TextButton(
              onPressed: loading ? null : onRefresh,
              child: const Text('Reintentar'),
            ),
            live: true,
          )
        else if (result.data == null)
          const WorkerNotice(
            icon: Icons.sync_outlined,
            title: 'Consultando alertas…',
            live: true,
          )
        else if (alerts.isEmpty)
          WorkerNotice(
            icon: liveDisconnected
                ? Icons.sync_problem_outlined
                : Icons.notifications_none_outlined,
            title: liveDisconnected
                ? 'Sin alertas en la última consulta.'
                : 'Sin alertas activas.',
            message: 'La última consulta no encontró alertas abiertas.',
          ),
        for (final alert in [...critical, ...others])
          Padding(
            key: alert.id == null ? null : ValueKey(alert.id),
            padding: const EdgeInsets.only(bottom: 10),
            child: WorkerNotice(
              icon: alert.isCritical
                  ? Icons.warning_amber_rounded
                  : Icons.info_outline,
              tone: alert.isCritical
                  ? WorkerNoticeTone.critical
                  : WorkerNoticeTone.caution,
              title: alert.isCritical
                  ? '${_label(alert.kind)} · Crítica'
                  : _label(alert.kind),
              message: [
                equipmentNames[alert.equipmentId] ?? 'Equipo sin identificar',
                if (alert.description case final description?
                    when description.trim().isNotEmpty)
                  description,
                ?_originAndStatus(alert),
                if (alert.capturedAt case final timestamp?)
                  'Primera detección ${_localTimestamp(timestamp)}',
                if (alert.lastDetectedAt case final timestamp?)
                  'Última detección ${_localTimestamp(timestamp)}',
                if (alert.repeatCount == 1) '1 detección adicional',
                if (alert.repeatCount > 1)
                  '${alert.repeatCount} detecciones adicionales',
              ].join('\n'),
            ),
          ),
      ],
    );
  }

  String? _originAndStatus(WorkerAlert alert) {
    final origin = switch (alert.origin) {
      AlertOrigin.sensor => 'Sensor',
      AlertOrigin.manualReport => 'Reporte manual',
      null => null,
    };
    final status = switch (alert.status) {
      AlertStatus.open => 'Abierta',
      AlertStatus.acknowledged => 'Reconocida',
      AlertStatus.assigned => 'Asignada',
      AlertStatus.resolved => 'Resuelta',
      null => null,
    };
    if (origin == null) return status;
    return status == null ? origin : '$origin · $status';
  }

  String _localTimestamp(DateTime timestamp) {
    final local = timestamp.toLocal();
    String pad(int value) => value.toString().padLeft(2, '0');
    return '${pad(local.day)}/${pad(local.month)}/${local.year} '
        '${pad(local.hour)}:${pad(local.minute)}:${pad(local.second)}';
  }

  String _label(AlertKind kind) => switch (kind) {
    AlertKind.leakage => 'Fuga eléctrica',
    AlertKind.shortCircuit => 'Riesgo de cortocircuito',
    AlertKind.moisture => 'Riesgo por humedad',
    AlertKind.overvoltage => 'Sobretensión',
    AlertKind.manualReport => 'Anomalía reportada',
    AlertKind.other => 'Anomalía en equipo',
  };
}

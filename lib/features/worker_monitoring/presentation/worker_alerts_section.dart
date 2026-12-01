import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../../worker_emergency/presentation/worker_emergency_screen.dart';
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
    this.onOpen,
  });

  final MonitoringResult<ActiveWorkerAlerts> result;
  final Map<String, String> equipmentNames;
  final bool loading;
  final VoidCallback onRefresh;
  final bool liveDisconnected;
  final ValueChanged<WorkerAlert>? onOpen;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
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
        const SectionHeader(
          'Alertas activas',
          icon: Icons.notifications_outlined,
        ),
        SizedBox(height: tokens.gap),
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
        for (final (index, alert) in [...critical, ...others].indexed)
          Padding(
            key: alert.id == null ? null : ValueKey(alert.id),
            padding: EdgeInsets.only(bottom: tokens.gap),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: onOpen == null ? 1 : 0, end: 1),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : Duration(milliseconds: 160 + index.clamp(0, 4) * 35),
              curve: Curves.easeOutCubic,
              builder: (context, progress, child) => Opacity(
                opacity: 0.72 + 0.28 * progress,
                child: Transform.translate(
                  offset: Offset(0, 6 * (1 - progress)),
                  child: child,
                ),
              ),
              child: AlertCard(
                critical: alert.isCritical,
                badge: onOpen == null ? null : _statusChip(alert),
                title: _alertTitle(alert),
                onTap: onOpen == null ? null : () => onOpen!(alert),
                metadata: [
                  equipmentNames[alert.equipmentId] ?? 'Equipo sin identificar',
                  if (onOpen == null &&
                      alert.description != null &&
                      alert.description!.trim().isNotEmpty)
                    alert.description!,
                  if (onOpen == null) ?_originAndStatus(alert),
                  if (alert.origin case final origin? when onOpen != null)
                    origin == AlertOrigin.sensor ? 'Sensor' : 'Reporte manual',
                  if (alert.capturedAt case final timestamp?)
                    'Primera detección ${_localTimestamp(timestamp)}',
                  if (onOpen == null && alert.lastDetectedAt != null)
                    'Última detección ${_localTimestamp(alert.lastDetectedAt!)}',
                  if (alert.repeatCount == 1) '1 detección adicional',
                  if (alert.repeatCount > 1)
                    '${alert.repeatCount} detecciones adicionales',
                ].join('\n'),
              ),
            ),
          ),
      ],
    );
  }
}

String _alertTitle(WorkerAlert alert) =>
    alert.isCritical ? '${_label(alert.kind)} · Crítica' : _label(alert.kind);

Widget? _statusChip(WorkerAlert alert) => switch (alert.status) {
  AlertStatus.open => const StatusChip(
    'Abierta',
    tone: WorkerNoticeTone.caution,
    icon: Icons.schedule_rounded,
  ),
  AlertStatus.acknowledged => const StatusChip(
    'Reconocida',
    tone: WorkerNoticeTone.neutral,
    icon: Icons.visibility_outlined,
  ),
  AlertStatus.assigned => const StatusChip(
    'Asignada',
    tone: WorkerNoticeTone.neutral,
    icon: Icons.assignment_ind_outlined,
  ),
  AlertStatus.resolved => const StatusChip(
    'Resuelta',
    tone: WorkerNoticeTone.success,
    icon: Icons.check_circle_outline,
  ),
  null => null,
};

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

class WorkerAlertDetail extends StatefulWidget {
  const WorkerAlertDetail({
    super.key,
    required this.initialAlert,
    required this.onSessionEnded,
    required this.statusNotices,
  });

  final WorkerAlert initialAlert;
  final ValueChanged<AppFailure> onSessionEnded;
  final Iterable<Widget> Function(WorkerMonitoringState) statusNotices;

  @override
  State<WorkerAlertDetail> createState() => _WorkerAlertDetailState();
}

class _WorkerAlertDetailState extends State<WorkerAlertDetail> {
  bool _submitting = false;
  bool? _acknowledged;
  String? _error;

  Future<void> _acknowledge(String id) async {
    if (_submitting) return;
    final controller = context.read<WorkerMonitoringController>();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final acknowledged = await controller.acknowledgeAlert(id);
      if (mounted) setState(() => _acknowledged = acknowledged);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      if (failure.kind == FailureKind.sessionExpired ||
          failure.kind == FailureKind.accountInactive) {
        widget.onSessionEnded(failure);
      } else {
        setState(() {
          _error = failure.kind == FailureKind.connection
              ? 'Revisa la conexión y vuelve a intentarlo.'
              : 'Intenta confirmar de nuevo en un momento.';
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<WorkerMonitoringController>().state;
    final initial = widget.initialAlert;
    final id = initial.id;
    final current = id == null
        ? initial
        : state.alerts.data?.items.where((alert) => alert.id == id).firstOrNull;
    final alert = current ?? initial;
    final stale =
        state.connection == WorkerLiveConnection.disconnected ||
        state.alerts.failure != null;
    final inactive =
        _acknowledged == false ||
        (current == null && state.alerts.data != null && !stale);
    StoreArea? area;
    StoreEquipment? equipment;
    for (final candidate in state.layout.data?.areas ?? const <StoreArea>[]) {
      equipment = candidate.equipment
          .where((item) => item.id == alert.equipmentId)
          .firstOrNull;
      if (equipment != null) {
        area = candidate;
        break;
      }
    }
    final status = inactive
        ? 'Ya no figura entre las alertas activas.'
        : switch (alert.status) {
            AlertStatus.open when _acknowledged == true => 'Reconocida',
            AlertStatus.open => 'Abierta',
            AlertStatus.acknowledged => 'Reconocida',
            AlertStatus.assigned => 'Asignada',
            AlertStatus.resolved => 'Resuelta',
            null => 'Sin información',
          };
    final canAcknowledge =
        id != null &&
        !stale &&
        !inactive &&
        _acknowledged != true &&
        current?.status == AlertStatus.open;

    return Scaffold(
      appBar: AppBar(title: const Text('Detalle de alerta')),
      floatingActionButton: const WorkerEmergencyButton(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                20,
                20,
                20,
                WorkerEmergencyButton.scrollClearance,
              ),
              children: [
                ...widget.statusNotices(state),
                WorkerNotice(
                  icon: Icons.info_outline,
                  tone: inactive
                      ? WorkerNoticeTone.neutral
                      : alert.isCritical
                      ? WorkerNoticeTone.critical
                      : WorkerNoticeTone.caution,
                  title: _alertTitle(alert),
                  message: [
                    'Equipo: ${equipment?.name ?? 'Equipo sin identificar'}',
                    'Área: ${area?.name ?? 'Área sin identificar'}',
                    'Estado: $status',
                    if (stale)
                      'Datos de la última consulta. Estado sin verificar.',
                    if (alert.origin != null)
                      alert.origin == AlertOrigin.sensor
                          ? 'Sensor'
                          : 'Reporte manual',
                    if (alert.capturedAt case final timestamp?)
                      'Primera detección ${_localTimestamp(timestamp)}',
                    if (alert.lastDetectedAt case final timestamp?)
                      'Última detección ${_localTimestamp(timestamp)}',
                    if (alert.repeatCount == 1) '1 detección adicional',
                    if (alert.repeatCount > 1)
                      '${alert.repeatCount} detecciones adicionales',
                  ].join('\n'),
                  live: true,
                ),
                if (alert.description case final description?
                    when description.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  WorkerNotice(
                    icon: Icons.description_outlined,
                    title: 'Descripción',
                    message: description,
                  ),
                ],
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  WorkerNotice(
                    icon: Icons.info_outline,
                    title: 'No se pudo confirmar la lectura',
                    message: error,
                    tone: WorkerNoticeTone.caution,
                    live: true,
                  ),
                ],
                if (canAcknowledge || _submitting) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _submitting || !canAcknowledge
                        ? null
                        : () => _acknowledge(id),
                    child: Text(
                      _submitting ? 'Confirmando…' : 'Confirmar que la vi',
                    ),
                  ),
                ] else if (!inactive &&
                    (_acknowledged == true ||
                        alert.status == AlertStatus.acknowledged)) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'La alerta sigue activa hasta que el encargado la resuelva.',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

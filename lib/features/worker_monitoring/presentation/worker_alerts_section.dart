import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/widgets/account_more.dart';
import '../../../core/domain/app_failure.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../../telemetry/telemetry_screen.dart';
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
    this.onHistory,
  });

  final MonitoringResult<ActiveWorkerAlerts> result;
  final Map<String, String> equipmentNames;
  final bool loading;
  final VoidCallback onRefresh;
  final bool liveDisconnected;
  final ValueChanged<WorkerAlert>? onOpen;
  final VoidCallback? onHistory;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final alerts = result.data?.items ?? const <WorkerAlert>[];
    final prioritized = alerts.indexed.toList()
      ..sort((a, b) {
        final (indexA, first) = a;
        final (indexB, second) = b;
        if (first.isCritical != second.isCritical) {
          return first.isCritical ? -1 : 1;
        }
        final firstDetection = first.lastDetectedAt ?? first.capturedAt;
        final secondDetection = second.lastDetectedAt ?? second.capturedAt;
        final recency = switch ((firstDetection, secondDetection)) {
          (final DateTime first, final DateTime second) => second.compareTo(
            first,
          ),
          (null, DateTime()) => 1,
          (DateTime(), null) => -1,
          (null, null) => 0,
        };
        return recency == 0 ? indexA.compareTo(indexB) : recency;
      });
    final hasCritical = prioritized.firstOrNull?.$2.isCritical ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onHistory case final openHistory?) ...[
          OutlinedButton.icon(
            onPressed: openHistory,
            icon: const Icon(Icons.history_rounded),
            label: const Text('Historial de alertas'),
          ),
          SizedBox(height: tokens.spacing),
        ],
        if (onHistory == null &&
            !liveDisconnected &&
            result.failure == null &&
            alerts.isNotEmpty) ...[
          WorkerNotice(
            icon: hasCritical
                ? Icons.warning_amber_rounded
                : Icons.info_outline,
            tone: hasCritical
                ? WorkerNoticeTone.critical
                : WorkerNoticeTone.caution,
            title: hasCritical ? 'Peligro eléctrico' : 'Trabaja con precaución',
            message: hasCritical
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
        for (final (index, (_, alert)) in prioritized.indexed)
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
                badge: onOpen == null ? null : workerAlertStatusChip(alert),
                title: workerAlertTitle(alert),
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
                  if (alert.lastDetectedAt case final timestamp?)
                    'Última detección ${workerAlertTimestamp(timestamp)}'
                  else if (alert.capturedAt case final timestamp?)
                    'Primera detección ${workerAlertTimestamp(timestamp)}',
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

String workerAlertTitle(WorkerAlert alert) =>
    alert.isCritical ? '${_label(alert.kind)} · Crítica' : _label(alert.kind);

Widget? workerAlertStatusChip(WorkerAlert alert) => switch (alert.status) {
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
  final status = workerAlertStatusLabel(alert.status);
  if (origin == null) return status;
  return status == null ? origin : '$origin · $status';
}

String? workerAlertStatusLabel(AlertStatus? status) => switch (status) {
  AlertStatus.open => 'Abierta',
  AlertStatus.acknowledged => 'Reconocida',
  AlertStatus.assigned => 'Asignada',
  AlertStatus.resolved => 'Resuelta',
  null => null,
};

String workerAlertDetailTitle(WorkerAlert alert) =>
    alert.kind == AlertKind.leakage ? 'Fuga de corriente' : _label(alert.kind);

String workerAlertTimestamp(DateTime timestamp) {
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

AppBar workerAlertAppBar(BuildContext context, String title) {
  final tokens = ElectroTokens.of(context);
  return AppBar(
    backgroundColor: AppColors.appBarBg,
    foregroundColor: AppColors.darkNavy,
    leadingWidth: tokens.spacing + 48 + tokens.gap,
    leading: Padding(
      padding: EdgeInsetsDirectional.only(start: tokens.spacing),
      child: Center(
        child: BackButton(
          style: IconButton.styleFrom(
            backgroundColor: AppColors.drawerBg,
            foregroundColor: AppColors.primaryBlue,
            minimumSize: const Size.square(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.chipRadius),
            ),
          ),
        ),
      ),
    ),
    titleSpacing: tokens.gap,
    title: SectionHeader(title),
  );
}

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

  static const _activeMessage =
      'La alerta sigue activa hasta que el encargado la resuelva.';

  Future<void> _acknowledge(String id) async {
    if (_submitting) return;
    final controller = context.read<WorkerMonitoringController>();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final acknowledged = await controller.acknowledgeAlert(id);
      if (!mounted) return;
      setState(() => _acknowledged = acknowledged);
      if (acknowledged && ModalRoute.of(context)?.isCurrent == true) {
        final state = controller.state;
        final equipment = _alertEquipment(
          state.layout.data,
          widget.initialAlert.equipmentId,
        );
        final active =
            state.connection != WorkerLiveConnection.disconnected &&
            state.alerts.failure == null &&
            state.alerts.data?.items.any(
                  (alert) =>
                      alert.id == id && alert.status != AlertStatus.resolved,
                ) ==
                true;
        await showDialog<void>(
          context: context,
          useRootNavigator: false,
          barrierColor: AppColors.darkNavy.withValues(alpha: 0.4),
          builder: (_) => _AlertReadConfirmation(
            equipmentName: equipment?.name,
            active: active,
          ),
        );
      }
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
    final monitoring = context.watch<WorkerMonitoringController>();
    final state = monitoring.state;
    final telemetry = monitoring.telemetry;
    final tokens = ElectroTokens.of(context);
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
    final equipment = _alertEquipment(state.layout.data, alert.equipmentId);
    final equipmentName = equipment?.name ?? 'Equipo sin identificar';
    final areaName = equipment?.area ?? 'Área sin identificar';
    final effectiveStatus = switch (alert.status) {
      AlertStatus.open when _acknowledged == true => AlertStatus.acknowledged,
      final status => status,
    };
    final active = !inactive && effectiveStatus != AlertStatus.resolved;
    final description = alert.description?.trim();
    final canAcknowledge =
        id != null &&
        !stale &&
        !inactive &&
        _acknowledged != true &&
        current?.status == AlertStatus.open;

    return Scaffold(
      bottomNavigationBar: AccountMoreBar.maybeOf(
        context,
        enabled: !_submitting,
      ),
      appBar: workerAlertAppBar(context, 'Detalle de alerta'),
      floatingActionButton: const WorkerEmergencyButton(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                tokens.spacing,
                tokens.spacing,
                tokens.spacing,
                WorkerEmergencyButton.scrollClearance,
              ),
              children: [
                _AlertContextCard(
                  alert: alert,
                  equipmentName: equipmentName,
                  areaName: areaName,
                  status: effectiveStatus,
                  active: active,
                  missing: inactive,
                  stale: stale,
                ),
                ...widget
                    .statusNotices(state)
                    .map(
                      (notice) => Padding(
                        padding: EdgeInsets.only(top: tokens.gap),
                        child: notice,
                      ),
                    ),
                SizedBox(height: tokens.spacing),
                TelemetryCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader('Descripción'),
                      SizedBox(height: tokens.gap),
                      Text(
                        description != null && description.isNotEmpty
                            ? description
                            : 'No hay una descripción registrada para esta alerta.',
                      ),
                    ],
                  ),
                ),
                if (telemetry != null) ...[
                  SizedBox(height: tokens.spacing),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.drawerBg,
                      foregroundColor: AppColors.primaryBlue,
                    ),
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => EquipmentTelemetryScreen(
                                name: equipmentName,
                                area: areaName,
                                load: () => telemetry.loadEquipmentTelemetry(
                                  alert.equipmentId,
                                ),
                              ),
                            ),
                          ),
                    child: const Text('Ver telemetría del equipo'),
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
                if (canAcknowledge ||
                    (_submitting && _acknowledged == null)) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _submitting || !canAcknowledge
                        ? null
                        : () => _acknowledge(id),
                    child: Text(
                      _submitting ? 'Confirmando…' : 'Confirmar que la vi',
                    ),
                  ),
                ],
                if (active && effectiveStatus != null) ...[
                  SizedBox(height: tokens.spacing),
                  Text(
                    stale
                        ? 'Confirmar la lectura no resuelve la alerta.'
                        : _activeMessage,
                    style: const TextStyle(color: AppColors.idText),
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

({String name, String area})? _alertEquipment(
  StoreLayout? layout,
  String equipmentId,
) {
  for (final area in layout?.areas ?? const <StoreArea>[]) {
    for (final equipment in area.equipment) {
      if (equipment.id == equipmentId) {
        return (name: equipment.name, area: area.name);
      }
    }
  }
  return null;
}

class _AlertReadConfirmation extends StatelessWidget {
  const _AlertReadConfirmation({
    required this.equipmentName,
    required this.active,
  });

  final String? equipmentName;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final theme = Theme.of(context);
    final subject = equipmentName == null
        ? 'La alerta'
        : 'La alerta de $equipmentName';
    return AlertDialog(
      scrollable: true,
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      constraints: const BoxConstraints.tightFor(width: 345),
      insetPadding: EdgeInsets.symmetric(
        horizontal: tokens.sectionGap,
        vertical: tokens.spacing,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
      ),
      iconPadding: EdgeInsets.only(top: tokens.spacing, bottom: tokens.gap),
      icon: const Center(
        child: CircleAvatar(
          radius: 21,
          backgroundColor: AppColors.greenBg,
          child: Icon(Icons.check_rounded, color: Color(0xFF167055)),
        ),
      ),
      titlePadding: EdgeInsets.symmetric(horizontal: tokens.spacing),
      title: Text(
        'Lectura confirmada',
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        tokens.spacing,
        tokens.gap,
        tokens.spacing,
        tokens.spacing,
      ),
      content: Text(
        active
            ? '$subject sigue activa hasta que el encargado la resuelva.'
            : 'La lectura de la alerta quedó registrada.',
        textAlign: TextAlign.center,
      ),
      actionsPadding: EdgeInsets.fromLTRB(
        tokens.spacing,
        0,
        tokens.spacing,
        tokens.spacing,
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendido'),
          ),
        ),
      ],
    );
  }
}

class _AlertContextCard extends StatelessWidget {
  const _AlertContextCard({
    required this.alert,
    required this.equipmentName,
    required this.areaName,
    required this.status,
    required this.active,
    required this.missing,
    required this.stale,
  });

  final WorkerAlert alert;
  final String equipmentName;
  final String areaName;
  final AlertStatus? status;
  final bool active;
  final bool missing;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ElectroTokens.of(context);
    final critical = alert.isCritical && active;
    final border = critical ? AppColors.criticalBorder : AppColors.lightGray;
    final lastDetection = alert.lastDetectedAt ?? alert.capturedAt;
    final statusText = missing
        ? 'Fuera de alertas activas'
        : (workerAlertStatusLabel(status) ?? 'Sin información');

    return Card(
      color: critical ? AppColors.criticalBg : AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: BorderSide(color: border),
      ),
      child: Padding(
        padding: EdgeInsets.all(tokens.spacing),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (alert.isCritical)
                  Flexible(
                    child: WorkerAlertBadge(
                      'Crítica',
                      background: critical
                          ? AppColors.errorRed
                          : AppColors.criticalBg,
                      foreground: critical
                          ? AppColors.surface
                          : AppColors.errorRed,
                    ),
                  ),
                const Spacer(),
                Flexible(
                  flex: 2,
                  child: Semantics(
                    liveRegion: true,
                    child: WorkerAlertBadge(
                      statusText,
                      semanticLabel: 'Estado: $statusText',
                      background: critical
                          ? AppColors.surface
                          : AppColors.drawerBg,
                      foreground: critical
                          ? AppColors.errorRed
                          : AppColors.darkNavy,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: tokens.gap),
            Semantics(
              header: true,
              child: Text(
                workerAlertDetailTitle(alert),
                style: theme.textTheme.headlineLarge,
              ),
            ),
            SizedBox(height: tokens.gap / 2),
            Text(
              '$equipmentName · $areaName',
              semanticsLabel: '$equipmentName. Área: $areaName',
              style: theme.textTheme.titleSmall?.copyWith(
                color: AppColors.darkNavy,
                fontWeight: FontWeight.w700,
              ),
            ),
            Divider(height: tokens.sectionGap, color: border),
            Wrap(
              spacing: tokens.sectionGap,
              runSpacing: tokens.gap,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 104),
                  child: _AlertDetailField('Origen', switch (alert.origin) {
                    AlertOrigin.sensor => 'Sensor',
                    AlertOrigin.manualReport => 'Reporte manual',
                    null => 'Sin información',
                  }),
                ),
                _AlertDetailField(
                  'Última detección',
                  lastDetection == null
                      ? 'Sin información'
                      : workerAlertTimestamp(lastDetection),
                ),
              ],
            ),
            if (alert.repeatCount > 0) ...[
              SizedBox(height: tokens.gap),
              Text(
                alert.repeatCount == 1
                    ? '1 detección adicional'
                    : '${alert.repeatCount} detecciones adicionales',
              ),
            ],
            if (critical) ...[
              SizedBox(height: tokens.spacing),
              Text(
                'No operes el equipo y avisa al encargado.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.errorRed,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (stale) ...[
              SizedBox(height: tokens.gap),
              const Text('Datos de la última consulta. Estado sin verificar.'),
            ],
          ],
        ),
      ),
    );
  }
}

class WorkerAlertBadge extends StatelessWidget {
  const WorkerAlertBadge(
    this.label, {
    super.key,
    required this.background,
    required this.foreground,
    this.semanticLabel,
  });

  final String label;
  final Color background;
  final Color foreground;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(tokens.chipRadius),
        color: background,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spacing,
          vertical: tokens.gap / 2,
        ),
        child: Text(
          label,
          semanticsLabel: semanticLabel,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _AlertDetailField extends StatelessWidget {
  const _AlertDetailField(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(color: AppColors.idText)),
      Text(
        value,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: AppColors.darkNavy,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

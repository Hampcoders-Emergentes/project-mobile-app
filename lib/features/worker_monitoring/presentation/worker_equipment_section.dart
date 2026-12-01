import 'package:flutter/material.dart';

import '../../../core/theme/worker_notice.dart';
import '../../../core/theme/worker_theme.dart';
import '../domain/worker_monitoring_repository.dart';
import 'worker_monitoring_controller.dart';

class WorkerEquipmentSection extends StatefulWidget {
  const WorkerEquipmentSection({
    super.key,
    required this.result,
    required this.loading,
    required this.onRefresh,
    required this.onReport,
    required this.alerts,
    required this.alertsMayBeStale,
  });

  final MonitoringResult<StoreLayout> result;
  final bool loading;
  final VoidCallback onRefresh;
  final ValueChanged<String> onReport;
  final List<WorkerAlert> alerts;
  final bool alertsMayBeStale;

  @override
  State<WorkerEquipmentSection> createState() => _WorkerEquipmentSectionState();
}

class _WorkerEquipmentSectionState extends State<WorkerEquipmentSection> {
  String _query = '';
  bool _onlyWithAlerts = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final areas = widget.result.data?.areas;
    final active = widget.alerts.map((alert) => alert.equipmentId).toSet();
    final critical = {
      for (final alert in widget.alerts)
        if (alert.isCritical) alert.equipmentId,
    };
    final sections = <(StoreArea, List<StoreEquipment>)>[];
    for (final area in areas ?? const <StoreArea>[]) {
      final areaMatches = area.name.toLowerCase().contains(_query);
      final equipment = area.equipment.where((item) {
        final matches = areaMatches || item.name.toLowerCase().contains(_query);
        return matches && (!_onlyWithAlerts || active.contains(item.id));
      }).toList();
      if (equipment.isNotEmpty ||
          (!_onlyWithAlerts && areaMatches && area.equipment.isEmpty)) {
        sections.add((area, equipment));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Áreas y equipos', style: theme.textTheme.titleLarge),
        ),
        const SizedBox(height: 10),
        if (widget.result.failure != null)
          WorkerNotice(
            icon: Icons.sync_problem_outlined,
            title: areas == null
                ? 'No se pudieron consultar los equipos.'
                : 'El listado puede estar desactualizado',
            action: TextButton(
              onPressed: widget.loading ? null : widget.onRefresh,
              child: const Text('Reintentar'),
            ),
            live: true,
          )
        else if (areas == null)
          const WorkerNotice(
            icon: Icons.sync_outlined,
            title: 'Consultando equipos…',
          )
        else if (areas.isEmpty)
          const WorkerNotice(
            icon: Icons.inventory_2_outlined,
            title: 'Este local aún no tiene áreas registradas.',
          ),
        if (areas?.isNotEmpty == true) ...[
          TextField(
            decoration: const InputDecoration(
              labelText: 'Buscar equipo o área',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            textInputAction: TextInputAction.search,
            onChanged: (query) =>
                setState(() => _query = query.trim().toLowerCase()),
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterChip(
              label: const Text('Con alertas'),
              selected: _onlyWithAlerts,
              onSelected: (value) => setState(() => _onlyWithAlerts = value),
            ),
          ),
          if (sections.isEmpty) ...[
            const SizedBox(height: 12),
            WorkerNotice(
              icon: Icons.search_off_rounded,
              title: 'No encontramos coincidencias',
              message: _onlyWithAlerts
                  ? 'Quita el filtro para volver a ver todos los equipos.'
                  : 'Prueba con otro nombre de equipo o área.',
              live: true,
            ),
          ],
        ],
        for (final (area, equipment) in sections)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Material(
              color: theme.colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  if (area.name.trim().toLowerCase() == 'cocina demo')
                    const Positioned.fill(child: _DemoKitchenBackground()),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            area.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (equipment.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text('Sin equipos registrados'),
                          ),
                        for (final item in equipment) ...[
                          const Divider(height: 14),
                          _equipmentTile(
                            item,
                            hasAlert: active.contains(item.id),
                            isCritical: critical.contains(item.id),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _equipmentTile(
    StoreEquipment item, {
    required bool hasAlert,
    required bool isCritical,
  }) {
    final stale = widget.alertsMayBeStale;
    final status = isCritical ? 'Alerta crítica' : 'Alerta activa';
    return Semantics(
      label: 'Reportar anomalía en ${item.name}',
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.precision_manufacturing_outlined),
        title: Text(item.name),
        subtitle: hasAlert
            ? Text(
                stale ? '$status en la última consulta' : status,
                style: TextStyle(
                  color: isCritical ? WorkerTheme.danger : WorkerTheme.caution,
                  fontWeight: FontWeight.w600,
                ),
              )
            : const Text('Reportar anomalía'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => widget.onReport(item.id),
      ),
    );
  }
}

class _DemoKitchenBackground extends StatelessWidget {
  const _DemoKitchenBackground();

  static const _photoUrl =
      'https://equipexitos.com/wp-content/uploads/2026/08/%C2%BFQue-freidora-industrial-comprar-en-Bolivia-Gas-o-electrica-y-que-capacidad-necesita-tu-negocio.png';

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            _photoUrl,
            fit: BoxFit.cover,
            alignment: Alignment.centerRight,
            excludeFromSemantics: true,
            webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  surface.withValues(alpha: 0.96),
                  surface.withValues(alpha: 0.82),
                  surface.withValues(alpha: 0.61),
                ],
                stops: const [0, 0.48, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

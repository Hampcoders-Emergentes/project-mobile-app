import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../data/staff_energy_repository.dart';
import '../domain/staff_models.dart';
import 'staff_checklist_screen.dart';
import 'staff_session.dart';

class StaffEnergyMaintenance extends StatefulWidget {
  const StaffEnergyMaintenance({super.key, required this.repository});

  final StaffEnergyRepository repository;

  @override
  State<StaffEnergyMaintenance> createState() => _StaffEnergyMaintenanceState();
}

class _StaffEnergyMaintenanceState extends State<StaffEnergyMaintenance> {
  late var _certificates = widget.repository.certificates();
  late var _preventive = widget.repository.preventive();
  late var _checklists = widget.repository.checklists();

  Future<void> _openChecklist() async {
    final session = context.read<StaffSession>().state;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => StaffChecklistScreen(
          repository: widget.repository,
          inspectorId: session.userId,
        ),
      ),
    );
    if (mounted) {
      setState(() => _checklists = widget.repository.checklists());
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Mantenimiento'),
        SizedBox(height: tokens.gap),
        _MaintenanceCard(
          icon: Icons.verified_outlined,
          title: 'Certificados de mantenimiento',
          leading: (data) {
            final value = data.coverage;
            return value == null
                ? null
                : SizedBox.square(
                    dimension: 46,
                    child: Center(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox.expand(
                            child: CircularProgressIndicator(
                              value: (value / 100).clamp(0.0, 1.0),
                              color: AppColors.green,
                              backgroundColor: AppColors.greenBg,
                              strokeWidth: 4,
                            ),
                          ),
                          ExcludeSemantics(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('${value.toStringAsFixed(0)}%'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
          },
          future: _certificates,
          retry: () =>
              setState(() => _certificates = widget.repository.certificates()),
          content: (data) {
            final coverage = data.coverage;
            return (
              summary: coverage == null
                  ? 'Cobertura sin información'
                  : '${coverage.toStringAsFixed(0)} % de equipos con certificado vigente',
              details: [
                if (data.expirations.isEmpty)
                  const Text(
                    'No hay certificados vencidos o por vencer en los próximos 30 días.',
                  ),
                for (final item in data.expirations)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_text(item['equipmentName'], 'Equipo')),
                    subtitle: Text(
                      '${_text(item['certificationNumber'], 'Sin número')} · ${_certificateExpiry(item)}',
                    ),
                  ),
              ],
            );
          },
        ),
        SizedBox(height: tokens.gap),
        _MaintenanceCard(
          icon: Icons.calendar_today_outlined,
          title: 'Evaluación preventiva',
          future: _preventive,
          retry: () =>
              setState(() => _preventive = widget.repository.preventive()),
          content: (data) {
            final windows = [
              for (final prediction in data.predictions)
                if (prediction['recommendedWindow'] case final Map window)
                  if (DateTime.tryParse(window['startUtc']?.toString() ?? '')
                      case final DateTime start)
                    (
                      equipment: _text(prediction['equipmentName'], 'Equipo'),
                      start: start,
                    ),
            ]..sort((a, b) => a.start.compareTo(b.start));
            final none = data.insufficient
                ? 'Datos insuficientes para una recomendación'
                : 'Sin ventana recomendada';
            return (
              summary: windows.isEmpty
                  ? none
                  : '${_date(windows.first.start.toLocal())} · ${windows.first.equipment}',
              details: [
                if (windows.isEmpty) Text(none),
                for (final window in windows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(window.equipment),
                    subtitle: Text(
                      'Ventana sugerida desde el ${_date(window.start.toLocal())}',
                    ),
                  ),
              ],
            );
          },
        ),
        SizedBox(height: tokens.gap),
        _MaintenanceCard(
          icon: Icons.fact_check_outlined,
          title: 'Checklist semanal',
          onOpen: _openChecklist,
          future: _checklists,
          retry: () =>
              setState(() => _checklists = widget.repository.checklists()),
          content: (records) {
            final sorted = records.toList()
              ..sort(
                (a, b) => _text(
                  b['weekStartDate'],
                  '',
                ).compareTo(_text(a['weekStartDate'], '')),
              );
            final latest = sorted.firstOrNull;
            return (
              summary: latest == null
                  ? 'Sin inspecciones registradas'
                  : '${_week(latest)} · ${_checklistStatus(latest)}',
              details: [
                if (latest == null)
                  const Text(
                    'Este local todavía no tiene inspecciones semanales registradas.',
                  )
                else
                  for (final checklist in sorted)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_week(checklist)),
                      subtitle: Text(
                        '${_checklistStatus(checklist)} · ${_text(checklist['inspectorName'], 'Inspector sin identificar')}',
                      ),
                    ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _MaintenanceCard<T> extends StatelessWidget {
  const _MaintenanceCard({
    required this.icon,
    required this.title,
    required this.future,
    required this.retry,
    required this.content,
    this.leading,
    this.onOpen,
  });

  final IconData icon;
  final String title;
  final Future<T> future;
  final VoidCallback retry;
  final VoidCallback? onOpen;
  final Widget? Function(T)? leading;
  final ({String summary, List<Widget> details}) Function(T) content;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      final data = loading || snapshot.hasError
          ? null
          : content(snapshot.requireData);
      return Card(
        margin: EdgeInsets.zero,
        color: AppColors.surface,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            ElectroTokens.of(context).cardRadius,
          ),
          side: const BorderSide(color: AppColors.lightGray),
        ),
        child: ListTile(
          leading:
              (data == null ? null : leading?.call(snapshot.requireData)) ??
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.drawerBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Icon(icon, color: AppColors.primaryBlue),
                ),
              ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            data?.summary ??
                (loading
                    ? 'Consultando…'
                    : onOpen != null
                    ? 'Historial no disponible.'
                    : 'No disponible. Toca para reintentar.'),
            style: const TextStyle(color: AppColors.idText),
          ),
          trailing: onOpen != null && data != null
              ? IconButton(
                  tooltip: 'Ver historial de checklist',
                  icon: const Icon(Icons.history),
                  onPressed: () => _showDetails(context, data.details),
                )
              : onOpen != null && !loading && snapshot.hasError
              ? IconButton(
                  tooltip: 'Reintentar historial de checklist',
                  icon: const Icon(Icons.refresh),
                  onPressed: retry,
                )
              : loading
              ? null
              : Icon(snapshot.hasError ? Icons.refresh : Icons.chevron_right),
          onTap:
              onOpen ??
              (loading
                  ? null
                  : snapshot.hasError
                  ? retry
                  : () => _showDetails(context, data!.details)),
        ),
      );
    },
  );
  Future<void> _showDetails(BuildContext context, List<Widget> details) =>
      showDialog<void>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: Text(title),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: details,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
}

String _text(Object? value, String fallback) =>
    value is String && value.trim().isNotEmpty ? value : fallback;

String _date(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

String _week(Json checklist) {
  final date = DateTime.tryParse(_text(checklist['weekStartDate'], ''));
  return date == null ? 'Semana sin fecha' : 'Semana del ${_date(date)}';
}

String _certificateExpiry(Json item) {
  final date = DateTime.tryParse(_text(item['expiresAtUtc'], ''))?.toLocal();
  if (date == null) return 'Sin fecha de vencimiento';
  return date.isBefore(DateTime.now())
      ? 'Venció el ${_date(date)}'
      : 'Vence el ${_date(date)}';
}

String _checklistStatus(Json checklist) => switch (checklist['status']) {
  'SUBMITTED' => 'Enviado',
  'DRAFT' => 'Borrador',
  _ => 'Sin estado',
};

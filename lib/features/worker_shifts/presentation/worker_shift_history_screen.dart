import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/widgets/account_more.dart';
import '../../../core/domain/app_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../../worker_emergency/presentation/worker_emergency_screen.dart';
import '../domain/worker_shift_repository.dart';

class WorkerShiftSummary extends StatelessWidget {
  const WorkerShiftSummary({
    super.key,
    required this.receipt,
    this.title,
    this.action,
  });

  final ShiftHandoverReceipt receipt;
  final String? title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final recordedAt = receipt.recordedAt?.toLocal();
    final worker = receipt.workerName ?? 'Operario sin identificar';
    final localizations = MaterialLocalizations.of(context);
    return WorkerNotice(
      icon: Icons.assignment_turned_in_outlined,
      title: title ?? worker,
      message: [
        if (title != null) worker,
        if (recordedAt != null)
          '${recordedAt.day}/${recordedAt.month}/${recordedAt.year} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(recordedAt), alwaysUse24HourFormat: true)}'
        else
          receipt.shiftDate,
        receipt.notes ?? 'Sin nota para el siguiente turno.',
        '${receipt.criticalAlerts} críticas · ${receipt.otherAlerts} otras alertas activas',
      ].join('\n'),
      action: action,
    );
  }
}

class WorkerShiftEquipment extends StatelessWidget {
  const WorkerShiftEquipment({
    super.key,
    required this.equipment,
    required this.handoverId,
  });

  final List<ShiftEquipmentSnapshot> equipment;
  final String handoverId;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final notable = equipment.where((item) => item.needsAttention);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader('Equipos al cierre', icon: Icons.inventory_2_outlined),
        SizedBox(height: tokens.gap),
        if (equipment.isEmpty)
          const Text('Este cierre no incluye equipos.')
        else ...[
          for (final item in notable)
            Padding(
              padding: EdgeInsets.only(bottom: tokens.gap),
              child: _equipmentRow(item),
            ),
          ExpansionTile(
            key: PageStorageKey('shift-equipment-$handoverId'),
            title: const Text('Ver equipos del cierre'),
            children: [for (final item in equipment) _equipmentRow(item)],
          ),
        ],
      ],
    );
  }

  Widget _equipmentRow(ShiftEquipmentSnapshot item) {
    final risk = switch (item.riskLevel) {
      'CRITICAL_RISK' => 'Riesgo crítico',
      'WARNING' => 'Advertencia',
      'DISCONNECTED' => 'Desconectado',
      'UNKNOWN' => 'Riesgo sin verificar',
      _ => null,
    };
    final state = switch (item.operationalState) {
      'UNMONITORED' => 'Sin supervisión',
      'STALE' => 'Lectura desactualizada',
      'UNKNOWN' => 'Estado sin verificar',
      'ANOMALY' => 'Anomalía',
      'NORMAL' => 'Estado normal al cierre',
      _ => null,
    };
    return ListTile(
      leading: Icon(
        item.needsAttention ? Icons.info_outline : Icons.inventory_2_outlined,
        color: item.riskLevel == 'CRITICAL_RISK' ? AppColors.errorRed : null,
      ),
      title: Text(item.name),
      subtitle: Text(
        [
          ?item.areaName,
          ?risk,
          ?state,
          if (risk == null && state == null) 'Estado sin verificar',
        ].join(' · '),
      ),
    );
  }
}

class WorkerShiftHistoryScreen extends StatefulWidget {
  const WorkerShiftHistoryScreen({
    super.key,
    required this.repository,
    required this.onSessionEnded,
  });

  final WorkerShiftRepository repository;
  final ValueChanged<AppFailure> onSessionEnded;

  @override
  State<WorkerShiftHistoryScreen> createState() =>
      _WorkerShiftHistoryScreenState();
}

class _WorkerShiftHistoryScreenState extends State<WorkerShiftHistoryScreen> {
  List<ShiftHandoverReceipt> _items = const [];
  int? _nextPage;
  bool _loading = false;
  bool _failed = false;
  int _failedPage = 1;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({int page = 1}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await widget.repository.loadHistory(page: page);
      if (!mounted) return;
      setState(() {
        if (page == 1) {
          _items = result.items;
        } else {
          final ids = _items.map((item) => item.id).toSet();
          _items = [
            ..._items,
            for (final item in result.items)
              if (ids.add(item.id)) item,
          ];
        }
        _nextPage = result.nextPage;
      });
    } on AppFailure catch (failure) {
      if (!mounted) return;
      if (failure.kind == FailureKind.sessionExpired ||
          failure.kind == FailureKind.accountInactive) {
        widget.onSessionEnded(failure);
      } else {
        setState(() {
          _failed = true;
          _failedPage = page;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Scaffold(
      bottomNavigationBar: AccountMoreBar.maybeOf(context),
      appBar: AppBar(title: const Text('Historial de turnos')),
      floatingActionButton: const WorkerEmergencyButton(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  tokens.spacing,
                  tokens.spacing,
                  tokens.spacing,
                  WorkerEmergencyButton.scrollClearance,
                ),
                children: [
                  if (_failed)
                    WorkerNotice(
                      icon: Icons.sync_problem_outlined,
                      title: 'No se pudieron cargar los cierres.',
                      action: TextButton(
                        onPressed: () => _load(page: _failedPage),
                        child: const Text('Reintentar'),
                      ),
                    )
                  else if (_items.isEmpty && _loading)
                    const ShimmerList()
                  else if (_items.isEmpty)
                    const WorkerNotice(
                      icon: Icons.history_rounded,
                      title: 'Todavía no hay cierres registrados.',
                    ),
                  for (final receipt in _items)
                    Padding(
                      key: ValueKey(receipt.id),
                      padding: EdgeInsets.only(bottom: tokens.gap),
                      child: WorkerShiftSummary(receipt: receipt),
                    ),
                  if (_loading && _items.isNotEmpty)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Cargando cierres',
                    )
                  else if (_nextPage case final nextPage? when !_failed)
                    OutlinedButton(
                      onPressed: () => _load(page: nextPage),
                      child: const Text('Cargar más'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

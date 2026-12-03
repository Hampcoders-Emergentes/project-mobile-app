import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/account_more.dart';
import '../../../core/domain/app_failure.dart';
import '../../../core/theme/worker_notice.dart';
import '../../worker_emergency/presentation/worker_emergency_screen.dart';
import '../../worker_monitoring/domain/worker_monitoring_repository.dart';
import '../domain/worker_report_repository.dart';

class WorkerReportScreen extends StatefulWidget {
  const WorkerReportScreen({
    super.key,
    required this.layout,
    required this.repository,
    required this.onSessionEnded,
    this.equipmentId,
    this.statusNotices,
  });

  final StoreLayout layout;
  final WorkerReportRepository repository;
  final ValueChanged<AppFailure> onSessionEnded;
  final String? equipmentId;
  final Widget? statusNotices;

  @override
  State<WorkerReportScreen> createState() => _WorkerReportScreenState();
}

enum _ReportStep { equipment, observation, description }

class _WorkerReportScreenState extends State<WorkerReportScreen> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  late final _equipment = {
    for (final area in widget.layout.areas)
      for (final equipment in area.equipment)
        equipment.id: (area: area, equipment: equipment),
  };
  late String? _equipmentId = widget.equipmentId;
  late _ReportStep _step = _equipment.containsKey(_equipmentId)
      ? _ReportStep.observation
      : _ReportStep.equipment;
  ReportCategory? _category;
  ReportReceipt? _receipt;
  AppFailure? _failure;
  bool _submitting = false;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    HapticFeedback.lightImpact();
    if (_submitting || !_form.currentState!.validate()) return;
    final target = _equipment[_equipmentId]!;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _failure = null;
    });

    try {
      final receipt = await widget.repository.submit(
        areaId: target.area.id,
        equipmentId: target.equipment.id,
        category: _category!,
        description: _description.text.trim(),
      );
      if (mounted) setState(() => _receipt = receipt);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      if (failure.kind == FailureKind.sessionExpired ||
          failure.kind == FailureKind.accountInactive) {
        widget.onSessionEnded(failure);
      } else {
        setState(() => _failure = failure);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _goTo(_ReportStep step) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _step = step;
      _failure = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final receipt = _receipt;
    final target = _equipment[_equipmentId];
    final targetLabel = target == null
        ? null
        : '${target.equipment.name} · ${target.area.name}';
    final stepNumber = _step.index + 1;

    return PopScope<bool>(
      canPop:
          !_submitting && (_step == _ReportStep.equipment || receipt != null),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop &&
            !_submitting &&
            receipt == null &&
            _step != _ReportStep.equipment) {
          _goTo(_ReportStep.values[_step.index - 1]);
        }
      },
      child: Scaffold(
        bottomNavigationBar: AccountMoreBar.maybeOf(
          context,
          enabled: !_submitting,
        ),
        floatingActionButton: const WorkerEmergencyButton(),
        appBar: AppBar(title: const Text('Reportar anomalía')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                key: ValueKey(receipt == null ? _step : 'report-receipt'),
                padding: const EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  WorkerEmergencyButton.scrollClearance,
                ),
                children: [
                  ?widget.statusNotices,
                  if (receipt == null) ...[
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: stepNumber / _ReportStep.values.length,
                        borderRadius: BorderRadius.circular(4),
                        minHeight: 5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Paso $stepNumber de ${_ReportStep.values.length}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      header: true,
                      child: Text(switch (_step) {
                        _ReportStep.equipment => '¿Qué equipo es?',
                        _ReportStep.observation => '¿Qué observaste?',
                        _ReportStep.description => 'Describe lo que pasó',
                      }, style: theme.textTheme.headlineMedium),
                    ),
                    if (targetLabel != null &&
                        _step != _ReportStep.equipment) ...[
                      const SizedBox(height: 8),
                      Text(targetLabel, style: theme.textTheme.bodyLarge),
                    ],
                    const SizedBox(height: 16),
                    ...switch (_step) {
                      _ReportStep.equipment => _equipmentChoices(),
                      _ReportStep.observation => _observationChoices(),
                      _ReportStep.description => [_descriptionForm()],
                    },
                  ] else ...[
                    WorkerNotice(
                      icon: receipt.isCritical
                          ? Icons.warning_amber_rounded
                          : Icons.check_circle_outline,
                      tone: receipt.isCritical
                          ? WorkerNoticeTone.critical
                          : WorkerNoticeTone.success,
                      title: receipt.attachedToIncident
                          ? 'Reporte añadido a un incidente abierto'
                          : 'Reporte registrado',
                      message: receipt.isCritical
                          ? 'El reporte quedó registrado como crítico. Mantente alejado del equipo y avisa al encargado.'
                          : 'El reporte quedó registrado para el local.',
                      live: true,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      child: const Text('Volver a alertas'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _equipmentChoices() {
    final theme = Theme.of(context);
    return [
      for (final area in widget.layout.areas)
        if (area.equipment.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text(area.name, style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: 8),
          Card.outlined(
            margin: EdgeInsets.zero,
            elevation: 0,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final equipment in area.equipment) ...[
                  if (equipment != area.equipment.first)
                    const Divider(height: 1),
                  ListTile(
                    title: Text(equipment.name),
                    trailing: Icon(
                      equipment.id == _equipmentId
                          ? Icons.check_rounded
                          : Icons.chevron_right_rounded,
                    ),
                    selected: equipment.id == _equipmentId,
                    onTap: () {
                      _equipmentId = equipment.id;
                      _goTo(_ReportStep.observation);
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
    ];
  }

  List<Widget> _observationChoices() => [
    Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final category in ReportCategory.values)
          ChoiceChip(
            label: Text(_categoryLabel(category)),
            selected: _category == category,
            onSelected: (_) {
              _category = category;
              _goTo(_ReportStep.description);
            },
          ),
      ],
    ),
    const SizedBox(height: 16),
    TextButton(
      onPressed: () => _goTo(_ReportStep.equipment),
      child: const Text('Cambiar equipo'),
    ),
  ];

  Widget _descriptionForm() {
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _categoryLabel(_category!),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _description,
            enabled: !_submitting,
            maxLength: 1000,
            minLines: 3,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Descripción',
              alignLabelWithHint: true,
              hintText: 'Ej. Se escuchó un ruido al encender el equipo.',
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Describe qué ocurrió.'
                : null,
          ),
          if (_failure case final failure?) ...[
            const SizedBox(height: 8),
            WorkerNotice(
              icon: Icons.info_outline,
              title: switch (failure.kind) {
                FailureKind.unconfirmed => 'El envío quedó sin confirmar',
                FailureKind.rateLimited => 'Espera un momento antes de enviar',
                FailureKind.invalidInput => 'Revisa los datos del reporte',
                FailureKind.unavailable => 'El equipo ya no está disponible',
                _ => 'No se pudo enviar el reporte',
              },
              message: switch (failure.kind) {
                FailureKind.unconfirmed =>
                  'Consulta las alertas o al encargado antes de volver a enviarlo.',
                FailureKind.unavailable =>
                  'Vuelve a Equipos y actualiza el listado.',
                _ => null,
              },
              tone: WorkerNoticeTone.caution,
              live: true,
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: const Icon(Icons.send_outlined),
            label: Text(_submitting ? 'Enviando…' : 'Enviar reporte'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _submitting
                ? null
                : () => _goTo(_ReportStep.observation),
            child: const Text('Cambiar observación'),
          ),
        ],
      ),
    );
  }

  String _categoryLabel(ReportCategory category) => switch (category) {
    ReportCategory.noise => 'Ruido inusual',
    ReportCategory.sparks => 'Chispas',
    ReportCategory.burningSmell => 'Olor a quemado',
    ReportCategory.overheating => 'Sobrecalentamiento',
    ReportCategory.flickering => 'Luces parpadeantes',
    ReportCategory.smoke => 'Humo',
    ReportCategory.other => 'Otro',
  };
}

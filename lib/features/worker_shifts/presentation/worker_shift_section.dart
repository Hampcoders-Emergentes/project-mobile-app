import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/theme/worker_notice.dart';
import '../../worker_monitoring/domain/worker_monitoring_repository.dart';
import '../domain/worker_shift_repository.dart';
import 'worker_shift_history_screen.dart';

class WorkerShiftSection extends StatefulWidget {
  const WorkerShiftSection({
    super.key,
    required this.repository,
    required this.onSessionEnded,
    required this.onFinished,
    required this.workerName,
    required this.activeAlerts,
    required this.onRecorded,
    this.recoveredReceipt,
  });

  final WorkerShiftRepository repository;
  final ValueChanged<AppFailure> onSessionEnded;
  final VoidCallback onFinished;
  final VoidCallback onRecorded;
  final ShiftHandoverReceipt? recoveredReceipt;
  final String workerName;
  final List<WorkerAlert>? activeAlerts;

  @override
  State<WorkerShiftSection> createState() => _WorkerShiftSectionState();
}

class _WorkerShiftSectionState extends State<WorkerShiftSection> {
  final _form = GlobalKey<FormState>();
  final _notes = TextEditingController();
  bool _ready = false;
  bool _pending = false;
  bool _busy = false;
  AppFailure? _failure;
  ShiftHandoverReceipt? _receipt;

  @override
  void initState() {
    super.initState();
    _receipt = widget.recoveredReceipt;
    if (_receipt == null) _restore();
  }

  @override
  void didUpdateWidget(covariant WorkerShiftSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recoveredReceipt != null) _receipt = widget.recoveredReceipt;
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    try {
      final notes = await widget.repository.pendingNotes();
      if (!mounted) return;
      setState(() {
        _ready = true;
        _pending = notes != null;
        _notes.text = notes ?? '';
        _failure = null;
      });
    } on AppFailure catch (failure) {
      if (mounted) setState(() => _failure = failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    HapticFeedback.lightImpact();
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _failure = null;
      _pending = true;
    });
    try {
      final receipt = await widget.repository.submit(_notes.text);
      if (mounted) {
        setState(() => _receipt = receipt);
        widget.onRecorded();
      }
    } on AppFailure catch (failure) {
      if (!mounted) return;
      if (failure.kind == FailureKind.sessionExpired ||
          failure.kind == FailureKind.accountInactive) {
        widget.onSessionEnded(failure);
      } else {
        setState(() => _failure = failure);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await widget.repository.acknowledgeReceipt();
      if (mounted) widget.onFinished();
    } on AppFailure catch (failure) {
      if (mounted) setState(() => _failure = failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    final alerts = widget.activeAlerts;
    final criticalCount = alerts?.where((alert) => alert.isCritical).length;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Cierre de turno',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 10),
        if (receipt != null) ...[
          WorkerNotice(
            icon: Icons.assignment_turned_in_outlined,
            title: 'Cierre de turno registrado',
            tone: WorkerNoticeTone.success,
            message: [
              'Fecha del cierre ${receipt.shiftDate}',
              'Alertas críticas activas ${receipt.criticalAlerts}',
              'Otras alertas activas ${receipt.otherAlerts}',
              receipt.managerNotified
                  ? 'Aviso enviado al encargado.'
                  : 'Aviso al encargado sin confirmar.',
            ].join('\n'),
            live: true,
          ),
          const SizedBox(height: 16),
          WorkerShiftEquipment(
            equipment: receipt.equipment,
            handoverId: receipt.id,
          ),
        ] else if (_ready) ...[
          Text(widget.workerName, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          WorkerNotice(
            icon: Icons.notifications_none_rounded,
            title: 'Alertas del local',
            message: alerts == null || criticalCount == null
                ? 'Recuento sin verificar.'
                : '$criticalCount críticas · ${alerts.length - criticalCount} otras activas',
            tone: criticalCount != null && criticalCount > 0
                ? WorkerNoticeTone.critical
                : WorkerNoticeTone.neutral,
          ),
          const SizedBox(height: 16),
          Text(
            _pending
                ? 'Hay un envío pendiente de confirmación. El reintento conserva las notas originales.'
                : 'El cierre registra las alertas y el estado de los equipos del local.',
          ),
          const SizedBox(height: 16),
          Form(
            key: _form,
            child: TextFormField(
              controller: _notes,
              readOnly: _pending,
              minLines: 3,
              maxLines: 5,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nota opcional',
                hintText: '¿Qué debe saber el siguiente turno?',
                alignLabelWithHint: true,
              ),
              validator: (value) => (value?.trim().length ?? 0) > 2000
                  ? 'Reduce las notas a 2000 caracteres.'
                  : null,
            ),
          ),
        ] else if (_busy) ...[
          const LinearProgressIndicator(
            semanticsLabel: 'Buscando cierres pendientes',
          ),
        ],
        if (_failure case final failure?) ...[
          const SizedBox(height: 12),
          WorkerNotice(
            icon: Icons.info_outline,
            title: switch (failure.kind) {
              FailureKind.unconfirmed || FailureKind.connection =>
                'Envío sin confirmar. Reintenta el cierre.',
              FailureKind.rateLimited =>
                'Espera un momento y reintenta el cierre.',
              FailureKind.storage =>
                'No se pudo acceder al cierre guardado en este dispositivo.',
              _ =>
                'No se pudo registrar el cierre. Si el problema continúa, avisa al encargado.',
            },
            live: true,
          ),
        ],
        const SizedBox(height: 16),
        if (receipt != null)
          FilledButton(
            onPressed: _busy ? null : _finish,
            child: const Text('Volver a alertas'),
          )
        else if (_ready)
          FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: const Icon(Icons.check_circle_outline),
            label: Text(
              _busy
                  ? 'Registrando…'
                  : _pending
                  ? 'Reintentar cierre'
                  : 'Registrar cierre',
            ),
          )
        else if (!_busy)
          FilledButton(
            onPressed: _restore,
            child: const Text('Reintentar carga'),
          ),
      ],
    );
  }
}

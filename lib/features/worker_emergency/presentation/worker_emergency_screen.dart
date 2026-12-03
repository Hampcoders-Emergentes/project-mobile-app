import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/theme/worker_theme.dart';
import '../../worker_monitoring/domain/worker_monitoring_repository.dart';
import '../../worker_monitoring/presentation/worker_monitoring_controller.dart';
import '../../worker_reports/domain/worker_report_repository.dart';

class WorkerEmergencyButton extends StatelessWidget {
  const WorkerEmergencyButton({
    super.key,
    this.critical = false,
    this.outlined = false,
  });

  final bool critical;
  final bool outlined;

  static const scrollClearance = 96.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final button = FloatingActionButton.extended(
      heroTag: null,
      backgroundColor: outlined ? WorkerTheme.dangerSurface : WorkerTheme.navy,
      foregroundColor: outlined
          ? WorkerTheme.danger
          : theme.colorScheme.onPrimary,
      elevation: outlined ? 0 : 9,
      shape: outlined
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: AppColors.criticalBorder),
            )
          : StadiumBorder(
              side: BorderSide(color: theme.colorScheme.onPrimary, width: 2),
            ),
      icon: Icon(
        outlined ? Icons.warning_amber_rounded : Icons.headset_mic_outlined,
      ),
      label: const Text('Emergencia'),
      onPressed: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const WorkerEmergencyScreen(),
          ),
        );
      },
    );
    if (!critical || MediaQuery.disableAnimationsOf(context)) return button;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      child: button,
      builder: (context, progress, child) => Transform.scale(
        scale: 1 + math.sin(math.pi * progress) * 0.045,
        child: child,
      ),
    );
  }
}

typedef PhoneLauncher = Future<bool> Function(Uri uri);

/// Peru emergency numbers; change here to localise.
const emergencyContacts = <EmergencyContact>[
  EmergencyContact(
    number: '116',
    name: 'Bomberos',
    detail: 'Incendio o emergencia eléctrica',
    icon: Icons.local_fire_department_outlined,
  ),
  EmergencyContact(
    number: '106',
    name: 'SAMU · Ambulancia',
    detail: 'Lesión o descarga eléctrica',
    icon: Icons.medical_services_outlined,
  ),
  EmergencyContact(
    number: '105',
    name: 'Policía',
    detail: 'Emergencia de seguridad',
    icon: Icons.local_police_outlined,
  ),
];

class EmergencyContact {
  const EmergencyContact({
    required this.number,
    required this.name,
    required this.detail,
    required this.icon,
  });

  final String number;
  final String name;
  final String detail;
  final IconData icon;
}

final _panelPattern = RegExp(
  r'tablero|general|el[eé]ctric',
  caseSensitive: false,
);

/// Equipment/area best suited to be the main electrical panel, if any.
({String equipment, String area, String equipmentId, String areaId})?
findMainPanel(StoreLayout? layout) {
  if (layout == null) return null;
  for (final area in layout.areas) {
    for (final equipment in area.equipment) {
      if (_panelPattern.hasMatch(equipment.name)) {
        return (
          equipment: equipment.name,
          area: area.name,
          equipmentId: equipment.id,
          areaId: area.id,
        );
      }
    }
  }
  return null;
}

class WorkerEmergencyScreen extends StatefulWidget {
  const WorkerEmergencyScreen({
    super.key,
    this.launcher = _launch,
    this.managerPhone,
  });

  final PhoneLauncher launcher;

  /// Direct line of the on-duty manager. The worker API does not expose one
  /// yet, so the call button only appears when a number is supplied.
  final String? managerPhone;

  static Future<bool> _launch(Uri uri) => launchUrl(uri);

  @override
  State<WorkerEmergencyScreen> createState() => _WorkerEmergencyScreenState();
}

enum _PanicStatus { idle, sending, sent, failed }

class _WorkerEmergencyScreenState extends State<WorkerEmergencyScreen> {
  _PanicStatus _status = _PanicStatus.idle;

  WorkerMonitoringController? _monitoring() {
    try {
      return context.read<WorkerMonitoringController>();
    } on Object {
      return null;
    }
  }

  WorkerReportRepository? _reports() {
    try {
      return RepositoryProvider.of<WorkerReportRepository>(
        context,
        listen: false,
      );
    } on Object {
      return null;
    }
  }

  ({String equipmentId, String areaId})? _target(StoreLayout? layout) {
    if (findMainPanel(layout) case final panel?) {
      return (equipmentId: panel.equipmentId, areaId: panel.areaId);
    }
    for (final area in layout?.areas ?? const <StoreArea>[]) {
      if (area.equipment.isNotEmpty) {
        return (equipmentId: area.equipment.first.id, areaId: area.id);
      }
    }
    return null;
  }

  Future<void> _panic(StoreLayout? layout) async {
    final reports = _reports();
    final target = _target(layout);
    if (_status == _PanicStatus.sending ||
        _status == _PanicStatus.sent ||
        reports == null ||
        target == null) {
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() => _status = _PanicStatus.sending);
    try {
      await reports.submit(
        areaId: target.areaId,
        equipmentId: target.equipmentId,
        category: ReportCategory.sparks,
        description:
            'EMERGENCIA: el trabajador activó la alerta de emergencia del '
            'local desde la app.',
      );
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _status = _PanicStatus.sent);
      _monitoring()?.refresh();
    } on Object {
      if (!mounted) return;
      HapticFeedback.vibrate();
      setState(() => _status = _PanicStatus.failed);
    }
  }

  Future<void> _call(String number) async {
    HapticFeedback.lightImpact();
    var opened = false;
    try {
      opened = await widget.launcher(Uri(scheme: 'tel', path: number));
    } on Object {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('No se pudo abrir el teléfono. Marca $number.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final layout = _monitoring()?.state.layout.data;
    final canPanic = _reports() != null && _target(layout) != null;
    final panel = findMainPanel(layout);
    return Scaffold(
      appBar: AppBar(title: const Text('Emergencia')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                16,
                16,
                16,
                WorkerEmergencyButton.scrollClearance,
              ),
              children: [
                if (_status == _PanicStatus.sent)
                  const WorkerNotice(
                    icon: Icons.check_circle_outline,
                    title:
                        'Alerta crítica enviada al encargado y al equipo en turno',
                    tone: WorkerNoticeTone.success,
                    live: true,
                  )
                else if (_status == _PanicStatus.failed)
                  const WorkerNotice(
                    icon: Icons.error_outline,
                    title: 'No se pudo enviar la alerta',
                    message:
                        'Revisa la conexión, inténtalo de nuevo y llama al '
                        'encargado o a emergencias.',
                    tone: WorkerNoticeTone.critical,
                    live: true,
                  ),
                if (_status == _PanicStatus.sent ||
                    _status == _PanicStatus.failed)
                  const SizedBox(height: 12),
                _PanicCard(
                  enabled: canPanic,
                  sending: _status == _PanicStatus.sending,
                  sent: _status == _PanicStatus.sent,
                  onActivated: () => _panic(layout),
                ),
                const SizedBox(height: 24),
                _Heading('Llamar ahora', theme),
                for (final contact in emergencyContacts) ...[
                  const SizedBox(height: 8),
                  _CallButton(
                    icon: contact.icon,
                    title: '${contact.name} · ${contact.number}',
                    subtitle: contact.detail,
                    onPressed: () => _call(contact.number),
                  ),
                ],
                const SizedBox(height: 8),
                if (widget.managerPhone case final phone?)
                  _CallButton(
                    icon: Icons.support_agent_outlined,
                    title: 'Llamar al encargado del local',
                    subtitle: phone,
                    onPressed: () => _call(phone),
                  )
                else
                  const WorkerNotice(
                    icon: Icons.support_agent_outlined,
                    title: 'Avisar al encargado',
                    message:
                        'Mantén presionado «Activar alerta de emergencia» y '
                        'el encargado recibirá el aviso al instante.',
                  ),
                const SizedBox(height: 24),
                _Heading('Corte de energía — Tablero principal', theme),
                const SizedBox(height: 8),
                WorkerNotice(
                  icon: Icons.electrical_services_outlined,
                  title: panel == null
                      ? 'Ubica el tablero general'
                      : '${panel.equipment} · ${panel.area}',
                  message: panel == null
                      ? 'Busca la caja de interruptores principal del local y '
                            'pregunta al encargado dónde está antes de que '
                            'haga falta.'
                      : 'Baja el interruptor general solo si puedes llegar '
                            'sin exponerte.',
                  tone: WorkerNoticeTone.caution,
                ),
                const SizedBox(height: 24),
                _Heading('Primeros auxilios eléctricos', theme),
                const SizedBox(height: 8),
                const _ProtocolCard(
                  step: 1,
                  icon: Icons.back_hand_outlined,
                  title: 'No toques a la persona',
                  message: 'Si sigue en contacto con la corriente.',
                ),
                const SizedBox(height: 8),
                const _ProtocolCard(
                  step: 2,
                  icon: Icons.power_off_outlined,
                  title: 'Corta la corriente',
                  message:
                      'Desde el tablero general o desconectando el equipo.',
                ),
                const SizedBox(height: 8),
                const _ProtocolCard(
                  step: 3,
                  icon: Icons.handyman_outlined,
                  title: 'Separa con material aislante seco',
                  message:
                      'Madera seca, plástico o cartón, solo si no puedes '
                      'cortar la energía.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, this.theme);

  final String text;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: theme.textTheme.titleLarge),
  );
}

class _CallButton extends StatelessWidget {
  const _CallButton({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonal(
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(64),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      foregroundColor: WorkerTheme.navy,
      backgroundColor: WorkerTheme.paleBlue,
      alignment: Alignment.centerLeft,
    ),
    onPressed: onPressed,
    child: Row(
      children: [
        Icon(icon, size: 28),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        const Icon(Icons.call_rounded),
      ],
    ),
  );
}

/// Press-and-hold guard so the alert cannot fire from a pocket tap.
class _PanicCard extends StatefulWidget {
  const _PanicCard({
    required this.enabled,
    required this.sending,
    required this.sent,
    required this.onActivated,
  });

  final bool enabled;
  final bool sending;
  final bool sent;
  final VoidCallback onActivated;

  @override
  State<_PanicCard> createState() => _PanicCardState();
}

class _PanicCardState extends State<_PanicCard>
    with SingleTickerProviderStateMixin {
  static const holdDuration = Duration(milliseconds: 1200);
  late final AnimationController _hold =
      AnimationController(vsync: this, duration: holdDuration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            widget.onActivated();
            _hold.value = 0;
          }
        });

  bool get _active => widget.enabled && !widget.sending && !widget.sent;

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _start() {
    if (!_active) return;
    HapticFeedback.mediumImpact();
    _hold.forward();
  }

  void _stop() {
    if (_hold.status != AnimationStatus.completed) _hold.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.sent
        ? 'Alerta enviada'
        : widget.sending
        ? 'Enviando alerta…'
        : 'Activar alerta de emergencia en el local';
    final hint = !widget.enabled
        ? 'Esperando los datos del local. Llama a emergencias si es urgente.'
        : widget.sent
        ? 'El encargado y el equipo en turno ya fueron avisados.'
        : 'Mantén presionado para enviar una alerta crítica.';
    return Semantics(
      button: true,
      enabled: _active,
      label: label,
      hint: hint,
      onLongPress: _active ? widget.onActivated : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _start(),
          onTapUp: (_) => _stop(),
          onTapCancel: _stop,
          child: AnimatedBuilder(
            animation: _hold,
            builder: (context, _) => Container(
              constraints: const BoxConstraints(minHeight: 112),
              decoration: BoxDecoration(
                color: _active ? WorkerTheme.danger : Colors.grey.shade600,
                borderRadius: BorderRadius.circular(20),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: _hold.value,
                      child: const ColoredBox(color: Color(0x66000000)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Icon(
                          widget.sent
                              ? Icons.check_circle_outline
                              : Icons.crisis_alert_rounded,
                          size: 40,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.sent || widget.sending
                                    ? label
                                    : 'Activar Alerta de Emergencia en el Local',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.enabled && !widget.sent
                                    ? 'Mantén presionado'
                                    : hint,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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

class _ProtocolCard extends StatelessWidget {
  const _ProtocolCard({
    required this.step,
    required this.icon,
    required this.title,
    required this.message,
  });

  final int step;
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WorkerTheme.navy,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 32, color: AppColors.accentYellow),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$step. $title',
                  style: textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: textTheme.bodyLarge?.copyWith(color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

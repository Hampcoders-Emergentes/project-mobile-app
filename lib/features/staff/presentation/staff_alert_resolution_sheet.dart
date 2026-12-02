import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../data/staff_api.dart';
import '../data/staff_repository.dart';
import '../domain/staff_models.dart';
import 'staff_widgets.dart';

typedef _ResolutionContext = ({
  StaffAlert alert,
  StaffAlertReading? reading,
  bool readingFailed,
});

class StaffAlertResolutionSheet extends StatefulWidget {
  const StaffAlertResolutionSheet({
    super.key,
    required this.repository,
    required this.store,
    required this.equipment,
    required this.initialAlert,
  });

  final StaffRepository repository;
  final StaffStore store;
  final StaffEquipment equipment;
  final StaffAlert initialAlert;

  @override
  State<StaffAlertResolutionSheet> createState() =>
      _StaffAlertResolutionSheetState();
}

class _StaffAlertResolutionSheetState extends State<StaffAlertResolutionSheet> {
  final _notes = TextEditingController();
  late Future<_ResolutionContext> _resolutionContext;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _resolutionContext = _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<_ResolutionContext> _load() async {
    final alert = await widget.repository.alertDetail(
      widget.store.id,
      widget.equipment,
      widget.initialAlert,
    );
    if (!alert.canResolve) {
      return (alert: alert, reading: null, readingFailed: false);
    }
    try {
      final reading = await widget.repository.alertReading(
        widget.store.id,
        widget.equipment,
        alert,
      );
      return (alert: alert, reading: reading, readingFailed: false);
    } catch (_) {
      return (alert: alert, reading: null, readingFailed: true);
    }
  }

  void _reload() => setState(() => _resolutionContext = _load());

  Future<void> _resolve(StaffAlert alert) async {
    if (_saving || !alert.canResolve) return;
    final notes = _notes.text.trim();
    if (notes.length > 1000) {
      setState(
        () => _error = 'Las notas exceden el límite de 1000 caracteres.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.repository.resolveAlert(alert, notes);
      if (mounted) Navigator.of(context).pop(result);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = staffError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ElectroTokens.of(context);
    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.9,
          child: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: EdgeInsets.all(tokens.spacing),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.borderLight,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    SizedBox(height: tokens.gap),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  'Resolver alerta',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: AppColors.darkNavy,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Text(
                                '${widget.initialAlert.title} · ${widget.equipment.name}',
                              ),
                              Text(
                                widget.initialAlert.id,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.idText),
                              ),
                            ],
                          ),
                        ),
                        IconButton.filledTonal(
                          tooltip: 'Cerrar formulario',
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    FutureBuilder<_ResolutionContext>(
                      future: _resolutionContext,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return StaffMessage(
                            title: 'No se pudo consultar la alerta.',
                            message: staffError(snapshot.error!),
                            retry: _reload,
                          );
                        }
                        if (snapshot.connectionState != ConnectionState.done) {
                          return Padding(
                            padding: EdgeInsets.only(top: tokens.spacing),
                            child: const LinearProgressIndicator(
                              semanticsLabel: 'Consultando alerta',
                            ),
                          );
                        }
                        final view = snapshot.requireData;
                        if (!view.alert.canResolve) {
                          final resolved = view.alert.status == 'RESOLVED';
                          return Padding(
                            padding: EdgeInsets.only(top: tokens.spacing),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  resolved
                                      ? 'La alerta ya estaba resuelta.'
                                      : 'Esta alerta no está disponible para cierre.',
                                ),
                                TextButton(
                                  onPressed: () => Navigator.of(context).pop(
                                    resolved
                                        ? StaffAlertResolution.alreadyResolved
                                        : null,
                                  ),
                                  child: const Text('Volver a alertas'),
                                ),
                              ],
                            ),
                          );
                        }
                        return _form(context, view);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context, _ResolutionContext view) {
    final tokens = ElectroTokens.of(context);
    final theme = Theme.of(context);
    final alert = view.alert;
    final reading = view.reading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: tokens.spacing),
        _ResolutionSteps(
          telemetry: reading != null,
          assigned: alert.status == 'ASSIGNED',
        ),
        SizedBox(height: tokens.spacing),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.drawerBg,
            borderRadius: BorderRadius.circular(tokens.chipRadius),
          ),
          child: Padding(
            padding: EdgeInsets.all(tokens.spacing),
            child: Wrap(
              spacing: tokens.sectionGap,
              runSpacing: tokens.gap,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(reading?.label ?? 'Telemetría de la alerta'),
                    if (reading != null)
                      Text(
                        '${reading.value} ${reading.unit}',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: alert.severity == 'CRITICAL'
                              ? AppColors.errorRed
                              : AppColors.darkNavy,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    else
                      Text(
                        view.readingFailed
                            ? 'No se pudo consultar la medición.'
                            : 'Sin medición vinculada disponible.',
                      ),
                  ],
                ),
                if (reading != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (reading.currentLimit case final limit?)
                        Text('Umbral actual $limit ${reading.unit}'),
                      Text(staffTime(reading.capturedAt)),
                    ],
                  ),
                if (view.readingFailed)
                  TextButton(
                    onPressed: _saving ? null : _reload,
                    child: const Text('Reintentar'),
                  ),
              ],
            ),
          ),
        ),
        SizedBox(height: tokens.spacing),
        Text(
          'Evidencia de campo',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: tokens.gap),
        _ResolutionPhotos(photo: alert.reportPhoto),
        SizedBox(height: tokens.spacing),
        TextField(
          controller: _notes,
          enabled: !_saving,
          maxLength: 1000,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: 'Notas del técnico',
            hintText:
                'Describe la intervención y las verificaciones realizadas.',
            filled: true,
            fillColor: AppColors.lightGray,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(tokens.chipRadius),
            ),
          ),
        ),
        if (_error case final error?)
          Padding(
            padding: EdgeInsets.only(bottom: tokens.gap),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: const TextStyle(color: AppColors.errorRed),
              ),
            ),
          ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: AppColors.surface,
            minimumSize: const Size(48, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.chipRadius),
            ),
          ),
          onPressed: _saving ? null : () => _resolve(alert),
          child: Text(_saving ? 'Cerrando alerta…' : 'Cerrar alerta'),
        ),
        SizedBox(height: tokens.gap),
        const Text(
          'El cierre es definitivo y guarda las notas en el historial.',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _ResolutionSteps extends StatelessWidget {
  const _ResolutionSteps({required this.telemetry, required this.assigned});

  final bool telemetry;
  final bool assigned;

  @override
  Widget build(BuildContext context) {
    final steps = [
      (label: 'Telemetría', done: telemetry),
      (label: 'Asignación', done: assigned),
      (label: 'Evidencia', done: false),
      (label: 'Cierre', done: false),
    ];
    return Stack(
      children: [
        const Positioned(
          top: 14,
          left: 24,
          right: 24,
          child: Divider(height: 1, color: AppColors.lightGray),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, step) in steps.indexed)
              Expanded(
                child: Semantics(
                  selected: index == 2,
                  label: step.done ? '${step.label}, completado' : step.label,
                  excludeSemantics: true,
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: step.done || index == 2
                            ? AppColors.primaryBlue
                            : AppColors.lightGray,
                        foregroundColor: step.done || index == 2
                            ? AppColors.surface
                            : AppColors.darkNavy,
                        child: step.done
                            ? const Icon(Icons.check, size: 16)
                            : Text('${index + 1}'),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        step.label,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ResolutionPhotos extends StatelessWidget {
  const _ResolutionPhotos({required this.photo});

  final Uri? photo;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final before = photo;
    final radius = BorderRadius.circular(tokens.chipRadius);
    const noPhoto = _PhotoPlaceholder(
      icon: Icons.photo_outlined,
      title: 'Foto del reporte',
      message: 'Sin foto disponible',
    );
    final cards = [
      if (before == null)
        noPhoto
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: radius,
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: Image.network(
                  before.toString(),
                  fit: BoxFit.cover,
                  semanticLabel: 'Foto del reporte original',
                  errorBuilder: (context, error, stackTrace) => noPhoto,
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Text('Foto del reporte', textAlign: TextAlign.center),
          ],
        ),
      const _PhotoPlaceholder(
        icon: Icons.photo_camera_outlined,
        title: 'Foto después',
        message: 'Sin carga de fotos de cierre',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal =
            constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(270);
        return Wrap(
          spacing: tokens.gap,
          runSpacing: tokens.gap,
          children: [
            for (final card in cards)
              SizedBox(
                width: horizontal
                    ? (constraints.maxWidth - tokens.gap) / 2
                    : constraints.maxWidth,
                child: card,
              ),
          ],
        );
      },
    );
  }
}

class _PhotoPlaceholder extends StatelessWidget {
  const _PhotoPlaceholder({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 128),
      padding: EdgeInsets.all(tokens.gap),
      decoration: BoxDecoration(
        color: AppColors.appBarBg,
        border: Border.all(color: AppColors.borderLight),
        borderRadius: BorderRadius.circular(tokens.chipRadius),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.idText),
          SizedBox(height: tokens.gap),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

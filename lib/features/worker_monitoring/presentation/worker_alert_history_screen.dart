import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/widgets/account_more.dart';
import '../../../core/domain/app_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../../worker_emergency/presentation/worker_emergency_screen.dart';
import '../domain/worker_monitoring_repository.dart';
import 'worker_alerts_section.dart';
import 'worker_monitoring_controller.dart';

class WorkerAlertHistoryScreen extends StatefulWidget {
  const WorkerAlertHistoryScreen({super.key, required this.onSessionEnded});

  final ValueChanged<AppFailure> onSessionEnded;

  @override
  State<WorkerAlertHistoryScreen> createState() =>
      _WorkerAlertHistoryScreenState();
}

class _WorkerAlertHistoryScreenState extends State<WorkerAlertHistoryScreen> {
  final _messages = GlobalKey<ScaffoldMessengerState>();
  WorkerAlertHistoryFilter _filter = WorkerAlertHistoryFilter.unarchived;
  List<WorkerAlert> _items = const [];
  int _requestVersion = 0;
  int? _nextPage;
  bool _loading = true;
  String? _changingId;
  AppFailure? _failure;
  String? _undoId;
  Timer? _undoTimer;

  bool get _archived => _filter == WorkerAlertHistoryFilter.archived;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    final page = append ? _nextPage : 1;
    if (page == null || (append && (_loading || _changingId != null))) return;
    final request = ++_requestVersion;
    final monitoring = context.read<WorkerMonitoringController>();
    setState(() {
      _loading = true;
      _failure = null;
      if (!append) _nextPage = null;
    });

    try {
      final result = await monitoring.loadAlertHistory(_filter, page: page);
      if (!mounted || request != _requestVersion) return;
      setState(() {
        final knownIds = {
          for (final item in _items)
            if (item.id != null) item.id,
        };
        _items = append
            ? [
                ..._items,
                for (final item in result.items)
                  if (item.id == null || knownIds.add(item.id)) item,
              ]
            : result.items;
        _nextPage = result.hasNextPage && result.page == page ? page + 1 : null;
        _loading = false;
      });
    } on AppFailure catch (failure) {
      if (!mounted || request != _requestVersion) return;
      if (_endSessionIfNeeded(failure)) return;
      setState(() {
        _failure = failure;
        _loading = false;
      });
    }
  }

  void _select(WorkerAlertHistoryFilter filter) {
    if (_filter == filter || _changingId != null) return;
    setState(() {
      _filter = filter;
      _items = const [];
    });
    unawaited(_load());
  }

  Future<void> _changeArchive(String id, {required bool archive}) async {
    if (_changingId != null) return;
    HapticFeedback.lightImpact();
    final monitoring = context.read<WorkerMonitoringController>();
    _messages.currentState?.hideCurrentSnackBar();
    if (!archive && _undoId == id) _undoTimer?.cancel();
    setState(() => _changingId = id);
    try {
      final outcome = archive
          ? await monitoring.archiveAlert(id)
          : await monitoring.restoreAlert(id);
      if (!mounted) return;
      if (outcome == WorkerAlertArchiveOutcome.updated &&
          archive != _archived) {
        setState(() => _items = _items.where((item) => item.id != id).toList());
      }
      if (!archive && _undoId == id) _dismissUndo();
      switch (outcome) {
        case WorkerAlertArchiveOutcome.updated:
          if (archive) {
            _showUndo(id);
          } else {
            _showMessage(
              'Alerta restaurada',
              action: _archived
                  ? SnackBarAction(
                      label: 'Ver historial',
                      onPressed: () =>
                          _select(WorkerAlertHistoryFilter.unarchived),
                    )
                  : null,
            );
          }
        case WorkerAlertArchiveOutcome.missing:
          _showMessage('La alerta ya no está disponible.');
        case WorkerAlertArchiveOutcome.notResolved:
          _showMessage(
            archive
                ? 'La alerta sigue activa. Solo se pueden archivar alertas resueltas.'
                : 'No se pudo restaurar la alerta. El historial se actualizará.',
          );
      }
      // A mutation can change the page boundaries, so discard any in-flight
      // page response and reload from page one.
      unawaited(_load());
    } on AppFailure catch (failure) {
      if (!mounted || _endSessionIfNeeded(failure)) return;
      if (!archive && _undoId == id) _showUndo(id);
      _showMessage(
        failure.kind == FailureKind.connection
            ? 'Revisa tu conexión e inténtalo de nuevo.'
            : archive
            ? 'No se pudo archivar la alerta.'
            : 'No se pudo restaurar la alerta.',
      );
    } finally {
      if (mounted) setState(() => _changingId = null);
    }
  }

  bool _endSessionIfNeeded(AppFailure failure) {
    if (failure.kind != FailureKind.sessionExpired &&
        failure.kind != FailureKind.accountInactive) {
      return false;
    }
    widget.onSessionEnded(failure);
    return true;
  }

  void _showUndo(String id) {
    _undoTimer?.cancel();
    setState(() => _undoId = id);
    if (!MediaQuery.accessibleNavigationOf(context)) {
      _undoTimer = Timer(const Duration(seconds: 8), _dismissUndo);
    }
  }

  void _dismissUndo() {
    _undoTimer?.cancel();
    if (mounted && _undoId != null) setState(() => _undoId = null);
  }

  void _showMessage(String message, {SnackBarAction? action}) {
    _messages.currentState?.showSnackBar(
      SnackBar(content: Text(message), action: action),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final layout = context
        .watch<WorkerMonitoringController>()
        .state
        .layout
        .data;
    final equipmentLocations = {
      for (final area in layout?.areas ?? const <StoreArea>[])
        for (final item in area.equipment)
          item.id: '${item.name} · ${area.name}',
    };

    return ScaffoldMessenger(
      key: _messages,
      child: Scaffold(
        appBar: workerAlertAppBar(context, 'Historial de alertas'),
        floatingActionButton: const WorkerEmergencyButton(),
        bottomNavigationBar: AccountMoreBar.maybeOf(
          context,
          previous: _undoPanel(context),
          enabled: _changingId == null,
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: RefreshIndicator(
                onRefresh: () => _load(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    tokens.spacing,
                    tokens.spacing,
                    tokens.spacing,
                    WorkerEmergencyButton.scrollClearance,
                  ),
                  children: [
                    _HistoryTabs(
                      filter: _filter,
                      onChanged: _changingId == null ? _select : null,
                    ),
                    SizedBox(height: tokens.sectionGap),
                    SectionHeader(_archived ? 'Archivadas' : 'Recientes'),
                    SizedBox(height: tokens.gap / 2),
                    Text(
                      _archived
                          ? 'Solo se archivan alertas resueltas.'
                          : 'Puedes archivar las alertas resueltas.',
                      style: const TextStyle(color: AppColors.idText),
                    ),
                    SizedBox(height: tokens.spacing),
                    if (_failure case final failure?)
                      WorkerNotice(
                        icon: Icons.sync_problem_outlined,
                        title: _archived
                            ? 'No se pudieron cargar las alertas archivadas.'
                            : 'No se pudo cargar el historial.',
                        message: failure.kind == FailureKind.connection
                            ? 'Revisa tu conexión y vuelve a intentarlo.'
                            : null,
                        tone: WorkerNoticeTone.caution,
                        action: TextButton(
                          onPressed: () => _load(append: _nextPage != null),
                          child: const Text('Reintentar'),
                        ),
                        live: true,
                      )
                    else if (_items.isEmpty && _loading)
                      const ShimmerList()
                    else if (_items.isEmpty)
                      WorkerNotice(
                        icon: _archived
                            ? Icons.archive_outlined
                            : Icons.history_rounded,
                        title: _archived
                            ? 'No hay alertas archivadas.'
                            : 'No hay alertas en el historial.',
                      ),
                    for (final alert in _items)
                      Padding(
                        key: alert.id == null ? null : ValueKey(alert.id),
                        padding: EdgeInsets.only(bottom: tokens.gap),
                        child: _alert(
                          alert,
                          equipmentLocations[alert.equipmentId],
                        ),
                      ),
                    if (_loading && _items.isNotEmpty)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Cargando alertas',
                      )
                    else if (_nextPage != null && _failure == null)
                      OutlinedButton(
                        onPressed: _changingId == null
                            ? () => _load(append: true)
                            : null,
                        child: const Text('Cargar más'),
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

  Widget _undoPanel(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final undoId = _undoId;
    return AnimatedSwitcher(
      duration: reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 260),
      reverseDuration: reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 160),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        if (reducedMotion) return child;
        return SizeTransition(
          sizeFactor: animation,
          alignment: Alignment.bottomCenter,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.25),
              end: Offset.zero,
            ).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          ),
        );
      },
      child: undoId == null
          ? const SizedBox.shrink()
          : _ArchiveUndoDrawer(
              enabled: _changingId == null,
              onUndo: () {
                if (_undoId == undoId) _changeArchive(undoId, archive: false);
              },
              onDismiss: _dismissUndo,
            ),
    );
  }

  Widget _alert(WorkerAlert alert, String? equipmentLocation) {
    final id = alert.id;
    final canChange =
        id != null && (_archived || alert.status == AlertStatus.resolved);
    return _HistoryAlertCard(
      alert: alert,
      archived: _archived,
      equipmentLocation: equipmentLocation ?? 'Equipo sin identificar',
      action: canChange
          ? FilledButton.tonal(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.drawerBg,
                foregroundColor: AppColors.primaryBlue,
                minimumSize: const Size(128, 48),
              ),
              onPressed: _changingId == null
                  ? () => _changeArchive(id, archive: !_archived)
                  : null,
              child: Text(
                _changingId == id
                    ? (_archived ? 'Restaurando…' : 'Archivando…')
                    : (_archived ? 'Restaurar' : 'Archivar'),
              ),
            )
          : null,
    );
  }
}

class _HistoryTabs extends StatelessWidget {
  const _HistoryTabs({required this.filter, required this.onChanged});

  final WorkerAlertHistoryFilter filter;
  final ValueChanged<WorkerAlertHistoryFilter>? onChanged;

  static const _labels = {
    WorkerAlertHistoryFilter.unarchived: 'Historial',
    WorkerAlertHistoryFilter.archived: 'Archivadas',
  };

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final radius = BorderRadius.circular(tokens.chipRadius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.lightGray,
        borderRadius: radius,
      ),
      child: Padding(
        padding: EdgeInsets.all(tokens.gap / 2),
        child: Row(
          children: [
            for (final entry in _labels.entries)
              Expanded(
                child: Semantics(
                  selected: entry.key == filter,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: entry.key == filter
                          ? AppColors.surface
                          : Colors.transparent,
                      foregroundColor: entry.key == filter
                          ? AppColors.darkNavy
                          : AppColors.idText,
                      minimumSize: const Size(48, 48),
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.gap / 2,
                        vertical: tokens.gap,
                      ),
                      shape: RoundedRectangleBorder(borderRadius: radius),
                      textStyle: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    onPressed: onChanged == null
                        ? null
                        : () => onChanged!(entry.key),
                    child: Text(entry.value, textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryAlertCard extends StatelessWidget {
  const _HistoryAlertCard({
    required this.alert,
    required this.archived,
    required this.equipmentLocation,
    required this.action,
  });

  final WorkerAlert alert;
  final bool archived;
  final String equipmentLocation;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final theme = Theme.of(context);
    final resolved = alert.status == AlertStatus.resolved;
    final critical = alert.isCritical && !resolved && !archived;
    final status = workerAlertStatusLabel(alert.status);
    final badgeLabel = critical ? 'Crítica' : status;
    final resolvedAt = alert.resolvedAt;
    final resolutionTime = resolvedAt == null
        ? null
        : _resolutionTimestamp(context, resolvedAt);
    final description = alert.description?.trim();

    return Card(
      color: critical ? AppColors.criticalBg : AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: BorderSide(
          color: critical ? AppColors.criticalBorder : AppColors.lightGray,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(tokens.spacing),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (badgeLabel != null || resolutionTime != null) ...[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: tokens.gap,
                runSpacing: tokens.gap,
                children: [
                  if (badgeLabel != null)
                    WorkerAlertBadge(
                      badgeLabel,
                      background: critical
                          ? AppColors.errorRed
                          : resolved
                          ? AppColors.greenBg
                          : AppColors.drawerBg,
                      foreground: critical
                          ? AppColors.surface
                          : AppColors.darkNavy,
                    ),
                  if (critical && status != null)
                    Text(
                      status,
                      semanticsLabel: 'Estado: $status',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.errorRed,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  else if (resolutionTime != null)
                    Text(
                      resolutionTime,
                      semanticsLabel:
                          'Fecha de resolución: ${workerAlertTimestamp(resolvedAt!)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.idText,
                      ),
                    ),
                ],
              ),
              SizedBox(height: tokens.gap),
            ],
            Semantics(
              header: true,
              child: Text(
                workerAlertDetailTitle(alert),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.darkNavy,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            SizedBox(height: tokens.gap / 2),
            Text(
              equipmentLocation,
              style: const TextStyle(color: AppColors.idText),
            ),
            if (description != null && description.isNotEmpty) ...[
              SizedBox(height: tokens.gap / 2),
              Text(description),
            ],
            if (action case final button?) ...[
              SizedBox(height: tokens.gap),
              Align(alignment: AlignmentDirectional.centerEnd, child: button),
            ],
          ],
        ),
      ),
    );
  }
}

String _resolutionTimestamp(BuildContext context, DateTime timestamp) {
  const months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];
  final local = timestamp.toLocal();
  final year = local.year == DateTime.now().year ? '' : ' ${local.year}';
  final time = MaterialLocalizations.of(
    context,
  ).formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: true);
  return '${local.day} ${months[local.month - 1]}$year · $time';
}

class _ArchiveUndoDrawer extends StatelessWidget {
  const _ArchiveUndoDrawer({
    required this.enabled,
    required this.onUndo,
    required this.onDismiss,
  });

  final bool enabled;
  final VoidCallback onUndo;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spacing,
          tokens.gap,
          tokens.spacing,
          tokens.gap,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Material(
              color: colors.surface,
              elevation: 8,
              shadowColor: colors.shadow.withValues(alpha: 0.22),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(tokens.cardRadius),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.spacing,
                  tokens.gap,
                  tokens.spacing,
                  tokens.spacing,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            Icons.archive_outlined,
                            color: colors.primary,
                          ),
                        ),
                        SizedBox(width: tokens.gap),
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              'Alerta archivada',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: onDismiss,
                          tooltip: 'Cerrar aviso',
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    FilledButton.icon(
                      onPressed: enabled ? onUndo : null,
                      icon: const Icon(Icons.undo_rounded),
                      label: const Text('Deshacer'),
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
}

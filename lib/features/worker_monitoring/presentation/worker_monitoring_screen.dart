import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/theme/worker_theme.dart';
import '../../../core/widgets/account_more.dart';
import '../../../core/widgets/glass_nav_bar.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../../worker_emergency/presentation/worker_emergency_screen.dart';
import '../../worker_reports/domain/worker_report_repository.dart';
import '../../worker_reports/presentation/worker_report_screen.dart';
import '../../worker_shifts/domain/worker_shift_repository.dart';
import '../../worker_shifts/presentation/worker_shift_history_screen.dart';
import '../../worker_shifts/presentation/worker_shift_section.dart';
import '../domain/worker_leakage_audio.dart';
import '../domain/worker_monitoring_repository.dart';
import 'worker_alert_history_screen.dart';
import 'worker_alerts_section.dart';
import 'worker_equipment_section.dart';
import 'worker_leakage_alarm.dart';
import 'worker_live_panel.dart';
import 'worker_monitoring_controller.dart';

class WorkerMonitoringScreen extends StatefulWidget {
  const WorkerMonitoringScreen({
    super.key,
    required this.workerName,
    required this.reports,
    required this.shifts,
    required this.onSignOut,
    required this.onSessionEnded,
    this.createLeakageAudio,
  });

  final String workerName;
  final WorkerReportRepository reports;
  final WorkerShiftRepository shifts;
  final VoidCallback onSignOut;
  final ValueChanged<AppFailure> onSessionEnded;
  final WorkerLeakageAudio Function()? createLeakageAudio;

  @override
  State<WorkerMonitoringScreen> createState() => WorkerMonitoringScreenState();
}

class WorkerMonitoringScreenState extends State<WorkerMonitoringScreen> {
  bool _compactNav = false;
  late final AppLifecycleListener _lifecycle;
  WorkerLeakageAlarm? _alarm;
  late bool _foreground;
  int _destination = 0;
  final _livePanel = GlobalKey<WorkerLivePanelState>();
  MaterialPageRoute<void>? _moreShiftRoute;

  ShiftHandoverReceipt? _latestShift;
  ShiftHandoverReceipt? _recoveredShift;
  bool _latestShiftFailed = false;
  bool _loadingLatestShift = true;
  int _latestShiftRequest = 0;
  bool _retryingShift = false;
  bool _retryShiftAgain = false;
  WorkerLiveConnection? _lastConnection;
  bool _lastAlertsOffline = false;

  @override
  void initState() {
    super.initState();
    _foreground = _isForeground(WidgetsBinding.instance.lifecycleState);
    final monitoring = context.read<WorkerMonitoringController>().state;
    _lastConnection = monitoring.connection;
    _lastAlertsOffline =
        monitoring.alerts.failure?.kind == FailureKind.connection;
    unawaited(_loadLatestShift());
    unawaited(_retryPendingShift());
    if (widget.createLeakageAudio case final create?) {
      _alarm = WorkerLeakageAlarm(create(), requiresActivation: kIsWeb);
      _syncAlarm(context.read<WorkerMonitoringController>().state);
    }
    _lifecycle = AppLifecycleListener(
      onResume: _refreshDashboard,
      onStateChange: (lifecycleState) {
        final foreground = _isForeground(lifecycleState);
        if (_foreground == foreground) return;
        _foreground = foreground;
        _syncAlarm(context.read<WorkerMonitoringController>().state);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _alarm?.dispose();
    super.dispose();
  }

  Future<void> _refreshDashboard() async {
    final monitoring = context.read<WorkerMonitoringController>();
    await Future.wait([
      monitoring.refresh(),
      if (_livePanel.currentState case final panel?) panel.refresh(),
      _loadLatestShift(),
      _retryPendingShift(),
    ]);
  }

  Future<void> _loadLatestShift() async {
    final request = ++_latestShiftRequest;
    setState(() => _loadingLatestShift = true);
    try {
      final history = await widget.shifts.loadHistory(pageSize: 1);
      if (!mounted || request != _latestShiftRequest) return;
      setState(() {
        _latestShift = history.items.firstOrNull;
        _latestShiftFailed = false;
      });
    } on AppFailure catch (failure) {
      if (!mounted || request != _latestShiftRequest) return;
      if (!_endShiftSessionIfNeeded(failure)) {
        setState(() => _latestShiftFailed = true);
      }
    } finally {
      if (mounted && request == _latestShiftRequest) {
        setState(() => _loadingLatestShift = false);
      }
    }
  }

  Future<void> _retryPendingShift() async {
    if (_retryingShift) {
      _retryShiftAgain = true;
      return;
    }
    _retryingShift = true;
    try {
      final receipt = await widget.shifts.retryPending();
      if (!mounted || receipt == null) return;
      setState(() => _recoveredShift = receipt);
      unawaited(_loadLatestShift());
    } on AppFailure catch (failure) {
      // The repository retains the original draft if the retry is unconfirmed.
      if (mounted) _endShiftSessionIfNeeded(failure);
    } finally {
      _retryingShift = false;
      if (mounted && _retryShiftAgain) {
        _retryShiftAgain = false;
        unawaited(_retryPendingShift());
      }
    }
  }

  bool _endShiftSessionIfNeeded(AppFailure failure) {
    if (failure.kind != FailureKind.sessionExpired &&
        failure.kind != FailureKind.accountInactive) {
      return false;
    }
    widget.onSessionEnded(failure);
    return true;
  }

  void _openAlertHistory() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            WorkerAlertHistoryScreen(onSessionEnded: widget.onSessionEnded),
      ),
    );
  }

  Widget _alertsSection(
    WorkerMonitoringState state,
    Map<String, String> equipmentNames, {
    VoidCallback? onHistory,
  }) => WorkerAlertsSection(
    result: state.alerts,
    equipmentNames: equipmentNames,
    loading: state.loading,
    onRefresh: context.read<WorkerMonitoringController>().refresh,
    onHistory: onHistory,
    onOpen: (alert) => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => WorkerAlertDetail(
          initialAlert: alert,
          onSessionEnded: widget.onSessionEnded,
          statusNotices: (state) =>
              _statusNotices(state, _equipmentNames(state.layout.data)),
        ),
      ),
    ),
    liveDisconnected: state.connection == WorkerLiveConnection.disconnected,
  );

  void _openShiftHistory() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => WorkerShiftHistoryScreen(
          repository: widget.shifts,
          onSessionEnded: widget.onSessionEnded,
        ),
      ),
    );
  }

  void openMore() {
    if (!mounted) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) =>
            BlocBuilder<WorkerMonitoringController, WorkerMonitoringState>(
              builder: (context, state) => AccountMoreScreen(
                subtitle: state.layout.data?.name,
                navigation: GlassNavBar(
                  index: _moreDestination,
                  compact: false,
                  items: _destinations,
                  featuredIndex: 2,
                  onChanged: (destination) {
                    if (destination == _moreDestination) return;
                    Navigator.of(context).popUntil((route) => route.isFirst);
                    _selectDestination(destination);
                  },
                ),
                content: _moreSection(state.layout.data, _openShiftFromMore),
              ),
            ),
      ),
    );
  }

  Future<void> _openShiftFromMore() async {
    final navigator = Navigator.of(context);
    if (_moreShiftRoute case final previous? when previous.isActive) {
      navigator.popUntil((route) => identical(route, previous));
      return;
    }
    if (_destination == _shiftDestination) {
      navigator.popUntil((route) => route.isFirst);
      return;
    }
    final shiftRoute = MaterialPageRoute<void>(
      builder: (context) =>
          BlocBuilder<WorkerMonitoringController, WorkerMonitoringState>(
            builder: (context, state) => Scaffold(
              bottomNavigationBar: AccountMoreBar.maybeOf(context),
              appBar: AppBar(title: const Text('Entrega de turno')),
              floatingActionButton: const WorkerEmergencyButton(),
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
                        ..._statusNotices(
                          state,
                          _equipmentNames(state.layout.data),
                        ),
                        _shiftSection(state, () {
                          setState(() => _recoveredShift = null);
                          final route = ModalRoute.of(context);
                          if (route?.isCurrent == true) {
                            navigator.pop();
                          } else if (route != null && route.isActive) {
                            navigator.removeRoute(route);
                          }
                        }),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
    );
    _moreShiftRoute = shiftRoute;
    try {
      await navigator.push<void>(shiftRoute);
    } finally {
      if (identical(_moreShiftRoute, shiftRoute)) _moreShiftRoute = null;
    }
  }

  Widget _moreSection(StoreLayout? layout, VoidCallback onEndShift) =>
      AccountMoreSection(
        account: [
          AccountMoreRow(
            icon: Icons.person_outline,
            title: widget.workerName,
            subtitle: 'Cuenta del trabajador',
          ),
          AccountMoreRow(
            icon: Icons.store_outlined,
            title: 'Local asignado',
            subtitle: layout?.name ?? 'Sin información del local',
          ),
          const AccountMoreRow(
            icon: Icons.lock_outline,
            title: 'Acceso a Electrolink',
            subtitle: 'DNI y PIN',
          ),
        ],
        activity: [
          AccountMoreRow(
            icon: Icons.notifications_outlined,
            title: 'Historial de alertas',
            subtitle: 'Alertas anteriores y archivadas',
            onTap: _openAlertHistory,
          ),
          AccountMoreRow(
            icon: Icons.history,
            title: 'Historial de turnos',
            subtitle: 'Revisa tus cierres de turno',
            onTap: _openShiftHistory,
          ),
          AccountMoreRow(
            icon: Icons.assignment_outlined,
            title: 'Terminar mi turno',
            subtitle: 'Registra tu entrega de turno',
            onTap: onEndShift,
          ),
        ],
        onSignOut: widget.onSignOut,
      );

  Widget _shiftSection(WorkerMonitoringState state, VoidCallback onFinished) =>
      WorkerShiftSection(
        repository: widget.shifts,
        onSessionEnded: widget.onSessionEnded,
        recoveredReceipt: _recoveredShift,
        onRecorded: _loadLatestShift,
        onFinished: onFinished,
        workerName: widget.workerName,
        activeAlerts:
            state.connection == WorkerLiveConnection.disconnected ||
                state.alerts.failure != null
            ? null
            : state.alerts.data?.items,
      );

  Widget _latestShiftSection(BuildContext context) {
    final receipt = _latestShift;
    final history = TextButton(
      onPressed: _openShiftHistory,
      child: const Text('Ver historial de turnos'),
    );
    if (receipt != null && !_latestShiftFailed) {
      return WorkerShiftSummary(
        title: 'Último cierre',
        receipt: receipt,
        action: history,
      );
    }
    return WorkerNotice(
      icon: Icons.history_rounded,
      title: 'Último cierre',
      message: _latestShiftFailed
          ? 'No se pudo consultar el último cierre.'
          : _loadingLatestShift
          ? 'Consultando el último cierre…'
          : 'Todavía no hay cierres registrados.',
      action: history,
    );
  }

  bool _isForeground(AppLifecycleState? state) =>
      state == null ||
      state == AppLifecycleState.resumed ||
      state == AppLifecycleState.inactive;

  void _syncAlarm(WorkerMonitoringState state) {
    final alarm = _alarm;
    if (alarm != null) {
      unawaited(
        alarm.setActive(
          _foreground && state.alerts.data?.hasCriticalLeakage == true,
        ),
      );
    }
  }

  Widget _criticalNotice(bool stale, Set<String> equipment) {
    final instruction = equipment.isEmpty
        ? 'Aléjate del equipo afectado y avisa al encargado.'
        : 'Aléjate de ${equipment.join(', ')} y avisa al encargado.';
    WorkerNotice notice([Widget? action]) => WorkerNotice(
      icon: Icons.warning_amber_rounded,
      title: 'Fuga eléctrica crítica',
      message: stale
          ? 'La última consulta registró una fuga. $instruction'
          : instruction,
      tone: WorkerNoticeTone.critical,
      prominent: true,
      live: true,
      action: action,
    );
    final alarm = _alarm;
    if (alarm == null) return notice();
    return ListenableBuilder(
      listenable: alarm,
      builder: (context, _) => notice(
        alarm.soundUnavailable
            ? TextButton.icon(
                onPressed: alarm.retry,
                icon: const Icon(Icons.volume_up_outlined),
                label: const Text('Activar sonido'),
              )
            : null,
      ),
    );
  }

  Future<void> _report(StoreLayout layout, {String? equipmentId}) async {
    final registered = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkerReportScreen(
          layout: layout,
          repository: widget.reports,
          onSessionEnded: widget.onSessionEnded,
          equipmentId: equipmentId,
          statusNotices:
              BlocBuilder<WorkerMonitoringController, WorkerMonitoringState>(
                builder: (context, state) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _statusNotices(
                    state,
                    _equipmentNames(state.layout.data),
                  ).toList(),
                ),
              ),
        ),
      ),
    );
    if (!mounted) return;
    if (registered == true) setState(() => _destination = 0);
    context.read<WorkerMonitoringController>().refresh();
  }

  Map<String, String> _equipmentNames(StoreLayout? layout) => {
    for (final area in layout?.areas ?? const <StoreArea>[])
      for (final equipment in area.equipment) equipment.id: equipment.name,
  };

  Iterable<Widget> _statusNotices(
    WorkerMonitoringState state,
    Map<String, String> equipmentNames,
  ) sync* {
    final disconnected = state.connection == WorkerLiveConnection.disconnected;
    final alerts = state.alerts.data;
    final stale = disconnected || state.alerts.failure != null;
    if (alerts != null && alerts.hasCriticalLeakage) {
      final equipment = {
        for (final alert in alerts.items)
          if (alert.isCriticalLeakage ||
              (alert.isCritical && alert.kind == AlertKind.leakage))
            ?equipmentNames[alert.equipmentId],
      };
      yield _criticalNotice(stale, equipment);
      yield const SizedBox(height: 16);
    }
    if (disconnected) {
      yield const WorkerNotice(
        icon: Icons.sync_problem_outlined,
        title: 'Conexión en vivo interrumpida',
        message:
            'Los datos pueden estar desactualizados. Seguridad sin verificar.',
        tone: WorkerNoticeTone.caution,
        live: true,
      );
      yield const SizedBox(height: 16);
    }
  }

  void _selectDestination(int destination) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (destination == 2) {
      final state = context.read<WorkerMonitoringController>().state;
      final layout = state.layout.data;
      if (layout != null && _equipmentNames(layout).isNotEmpty) {
        _report(layout);
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(switch (state.layout) {
                (data: _, failure: final _?) =>
                  'Actualiza los equipos para poder reportar.',
                (data: null, failure: null) =>
                  'Espera a que se carguen los equipos.',
                _ => 'El local aún no tiene equipos registrados.',
              }),
            ),
          );
      }
      return;
    }
    setState(() => _destination = destination);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<WorkerMonitoringController>();
    final state = controller.state;
    final layout = state.layout.data;
    final liveDisconnected =
        state.connection == WorkerLiveConnection.disconnected;
    final equipmentNames = _equipmentNames(layout);

    final wide = MediaQuery.sizeOf(context).width >= 840;
    final showingAlerts = _destination == _alertsDestination;
    final showingShift = _destination == _shiftDestination;
    final showingPanel = _destination == 0 && controller.telemetry != null;
    final showingMore = _destination == _moreDestination;
    final useLightHeader = showingPanel || showingAlerts || showingMore;
    final selectedTab = showingShift ? 0 : _destination;
    final selectedLabel = showingShift
        ? 'Entrega de turno'
        : showingPanel
        ? 'Panel en Vivo'
        : _destinations[selectedTab].label;
    final theme = Theme.of(context);
    final tokens = ElectroTokens.of(context);

    final select = _selectDestination;

    return BlocListener<WorkerMonitoringController, WorkerMonitoringState>(
      listener: (context, state) {
        _syncAlarm(state);
        final reconnected =
            state.connection == WorkerLiveConnection.connected &&
            _lastConnection != WorkerLiveConnection.connected;
        final readingsRecovered =
            _lastAlertsOffline &&
            state.alerts.failure == null &&
            state.alerts.data != null;
        _lastConnection = state.connection;
        _lastAlertsOffline =
            state.alerts.failure?.kind == FailureKind.connection;
        if (reconnected || readingsRecovered) {
          unawaited(_retryPendingShift());
          unawaited(_loadLatestShift());
        }
        for (final failure in [state.alerts.failure, state.layout.failure]) {
          if (failure != null &&
              (failure.kind == FailureKind.sessionExpired ||
                  failure.kind == FailureKind.accountInactive)) {
            widget.onSessionEnded(failure);
            break;
          }
        }
      },
      child: Scaffold(
        extendBody: !wide,
        floatingActionButton: WorkerEmergencyButton(
          critical:
              !liveDisconnected &&
              state.alerts.failure == null &&
              (state.alerts.data?.hasCriticalLeakage == true ||
                  state.alerts.data?.items.any((alert) => alert.isCritical) ==
                      true),
        ),
        appBar: AppBar(
          backgroundColor: useLightHeader ? AppColors.appBarBg : null,
          foregroundColor: useLightHeader ? AppColors.darkNavy : null,
          flexibleSpace: useLightHeader
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.darkNavy, AppColors.headerTint],
                    ),
                  ),
                ),
          leading: showingShift ? BackButton(onPressed: () => select(0)) : null,
          toolbarHeight: 28 + MediaQuery.textScalerOf(context).scale(48),
          title: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                selectedLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: useLightHeader
                      ? AppColors.darkNavy
                      : theme.colorScheme.onPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Tooltip(
                message: layout?.name ?? 'Mi local',
                excludeFromSemantics: true,
                child: Text(
                  layout?.name ?? 'Mi local',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: useLightHeader
                        ? AppColors.idText
                        : AppColors.lightBlueText,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              onPressed: state.loading ? null : _refreshDashboard,
              tooltip: 'Actualizar datos',
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              onPressed: widget.onSignOut,
              tooltip: 'Cerrar sesión',
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        bottomNavigationBar: wide
            ? null
            : GlassNavBar(
                index: selectedTab,
                compact: _compactNav,
                onChanged: select,
                items: _destinations,
                featuredIndex: 2,
              ),
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomRight,
              colors: [
                theme.scaffoldBackgroundColor,
                Color.alphaBlend(
                  theme.colorScheme.primaryContainer.withValues(alpha: 0.38),
                  theme.scaffoldBackgroundColor,
                ),
              ],
            ),
          ),
          child: SafeArea(
            bottom: wide,
            child: Row(
              children: [
                if (wide) ...[
                  NavigationRail(
                    selectedIndex: selectedTab,
                    onDestinationSelected: select,
                    labelType: NavigationRailLabelType.all,
                    indicatorColor: theme.colorScheme.primaryContainer,
                    scrollable: true,
                    destinations: [
                      for (final entry in _destinations)
                        NavigationRailDestination(
                          icon: entry.icon,
                          selectedIcon: entry.selectedIcon,
                          label: Text(entry.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refreshDashboard,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: NotificationListener<UserScrollNotification>(
                          onNotification: (notification) {
                            if (wide || notification.depth != 0) return false;
                            final compact = switch (notification.direction) {
                              ScrollDirection.reverse => true,
                              ScrollDirection.forward => false,
                              ScrollDirection.idle => _compactNav,
                            };
                            if (compact != _compactNav) {
                              setState(() => _compactNav = compact);
                            }
                            return false;
                          },
                          child: ListView(
                            key: PageStorageKey(_destination),
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(
                              tokens.spacing,
                              tokens.spacing,
                              tokens.spacing,
                              WorkerEmergencyButton.scrollClearance +
                                  (wide
                                      ? 0
                                      : GlassNavBar.height +
                                            MediaQuery.paddingOf(
                                              context,
                                            ).bottom),
                            ),
                            children: [
                              if (state.loading &&
                                  ((_destination == 0 &&
                                          state.alerts.data == null) ||
                                      (_destination == 1 && layout == null)))
                                const ShimmerList()
                              else if (state.loading) ...[
                                const LinearProgressIndicator(
                                  semanticsLabel: 'Actualizando datos',
                                ),
                                const SizedBox(height: 16),
                              ],
                              ..._statusNotices(state, equipmentNames),
                              TweenAnimationBuilder<double>(
                                key: ValueKey(_destination),
                                tween: Tween(begin: 0, end: 1),
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 160),
                                curve: Curves.easeOutCubic,
                                builder: (context, value, child) => Opacity(
                                  opacity: 0.8 + 0.2 * value,
                                  child: child,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (_destination == 0) ...[
                                      if (controller.telemetry
                                          case final telemetry?) ...[
                                        WorkerLivePanel(
                                          key: _livePanel,
                                          repository: telemetry,
                                          storeId: controller.storeId,
                                          criticalAlerts:
                                              state.alerts.failure == null
                                              ? state.alerts.data?.items
                                                    .where(
                                                      (item) => item.isCritical,
                                                    )
                                                    .length
                                              : null,
                                        ),
                                        SizedBox(height: tokens.sectionGap),
                                      ],
                                      _alertsSection(state, equipmentNames),
                                      if (_recoveredShift != null) ...[
                                        SizedBox(height: tokens.gap),
                                        WorkerNotice(
                                          icon: Icons
                                              .assignment_turned_in_outlined,
                                          title: 'Cierre pendiente registrado',
                                          tone: WorkerNoticeTone.success,
                                          live: true,
                                          action: TextButton(
                                            onPressed: () =>
                                                select(_shiftDestination),
                                            child: const Text(
                                              'Ver comprobante',
                                            ),
                                          ),
                                        ),
                                      ],
                                      SizedBox(height: tokens.sectionGap),
                                      const SectionHeader(
                                        '¿Qué vas a hacer?',
                                        icon: Icons.assignment_outlined,
                                      ),

                                      const SizedBox(height: 10),
                                      const WorkerNotice(
                                        icon: Icons.health_and_safety_outlined,
                                        title:
                                            'Seguridad para limpieza sin verificar.',
                                        message:
                                            'Consulta al encargado antes de limpiar.',
                                      ),
                                      const SizedBox(height: 8),
                                      _WorkerAction(
                                        icon: Icons.cleaning_services_outlined,
                                        title: 'Voy a limpiar',
                                        subtitle:
                                            'Consulta las áreas de tu local',
                                        onTap: () => select(3),
                                      ),
                                      const SizedBox(height: 8),
                                      _WorkerAction(
                                        icon: Icons.assignment_outlined,
                                        title: 'Terminar mi turno',
                                        subtitle:
                                            'Deja una nota para quien sigue',
                                        onTap: () => select(_shiftDestination),
                                      ),
                                      SizedBox(height: tokens.sectionGap),
                                      _latestShiftSection(context),
                                    ] else if (_destination == 1)
                                      WorkerEquipmentSection(
                                        result: state.layout,
                                        loading: state.loading,
                                        onRefresh: controller.refresh,
                                        alerts:
                                            state.alerts.data?.items ??
                                            const [],
                                        alertsMayBeStale:
                                            liveDisconnected ||
                                            state.alerts.failure != null,
                                        onReport: (equipmentId) => _report(
                                          layout!,
                                          equipmentId: equipmentId,
                                        ),
                                      )
                                    else if (_destination == 3) ...[
                                      const WorkerNotice(
                                        icon: Icons.health_and_safety_outlined,
                                        title:
                                            'Seguridad para limpieza sin verificar.',
                                        message:
                                            'Consulta al encargado antes de limpiar.',
                                        tone: WorkerNoticeTone.caution,
                                      ),
                                      if (layout != null &&
                                          layout.areas.isNotEmpty) ...[
                                        const SizedBox(height: 20),
                                        const SectionHeader(
                                          'Áreas del local',
                                          icon: Icons.room_outlined,
                                        ),
                                        const SizedBox(height: 10),
                                        for (final area in layout.areas)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: WorkerNotice(
                                              icon: Icons.room_outlined,
                                              title: area.name,
                                              badge: const StatusChip(
                                                'Seguridad sin verificar',
                                                tone: WorkerNoticeTone.caution,
                                                icon: Icons.shield_outlined,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ] else if (showingAlerts)
                                      _alertsSection(
                                        state,
                                        equipmentNames,
                                        onHistory: _openAlertHistory,
                                      )
                                    else if (showingMore)
                                      _moreSection(
                                        layout,
                                        () => select(_shiftDestination),
                                      )
                                    else
                                      _shiftSection(
                                        state,
                                        () => setState(() {
                                          _recoveredShift = null;
                                          _destination = 0;
                                        }),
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
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkerAction extends StatelessWidget {
  const _WorkerAction({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Card.outlined(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(icon, color: WorkerTheme.blue),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

const _alertsDestination = 4;
const _moreDestination = 5;
const _shiftDestination = 6;

const _destinations = [
  NavigationDestination(
    icon: Icon(Icons.home_outlined),
    selectedIcon: Icon(Icons.home_rounded),
    label: 'Inicio',
  ),
  NavigationDestination(
    icon: Icon(Icons.inventory_2_outlined),
    selectedIcon: Icon(Icons.inventory_2),
    label: 'Equipos',
  ),
  NavigationDestination(
    icon: DecoratedBox(
      decoration: BoxDecoration(
        color: WorkerTheme.blue,
        shape: BoxShape.circle,
      ),
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Icon(Icons.send_rounded, size: 20, color: AppColors.surface),
      ),
    ),
    label: 'Reportar',
  ),
  NavigationDestination(
    icon: Icon(Icons.cleaning_services_outlined),
    selectedIcon: Icon(Icons.cleaning_services_rounded),
    label: 'Limpieza',
  ),
  NavigationDestination(
    icon: Icon(Icons.notifications_outlined),
    selectedIcon: Icon(Icons.notifications_rounded),
    label: 'Alertas',
  ),
  accountMoreDestination,
];

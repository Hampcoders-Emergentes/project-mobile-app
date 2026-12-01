import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/theme/worker_theme.dart';
import '../../../core/widgets/glass_nav_bar.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../../worker_emergency/presentation/worker_emergency_screen.dart';
import '../../worker_reports/domain/worker_report_repository.dart';
import '../../worker_reports/presentation/worker_report_screen.dart';
import '../../worker_shifts/domain/worker_shift_repository.dart';
import '../../worker_shifts/presentation/worker_shift_section.dart';
import '../domain/worker_leakage_audio.dart';
import '../domain/worker_monitoring_repository.dart';
import 'worker_alerts_section.dart';
import 'worker_equipment_section.dart';
import 'worker_leakage_alarm.dart';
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
  State<WorkerMonitoringScreen> createState() => _WorkerMonitoringScreenState();
}

class _WorkerMonitoringScreenState extends State<WorkerMonitoringScreen> {
  bool _compactNav = false;
  late final AppLifecycleListener _lifecycle;
  WorkerLeakageAlarm? _alarm;
  late bool _foreground;
  int _destination = 0;

  @override
  void initState() {
    super.initState();
    _foreground = _isForeground(WidgetsBinding.instance.lifecycleState);
    if (widget.createLeakageAudio case final create?) {
      _alarm = WorkerLeakageAlarm(create(), requiresActivation: kIsWeb);
      _syncAlarm(context.read<WorkerMonitoringController>().state);
    }
    _lifecycle = AppLifecycleListener(
      onResume: () => context.read<WorkerMonitoringController>().refresh(),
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

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<WorkerMonitoringController>();
    final state = controller.state;
    final layout = state.layout.data;
    final liveDisconnected =
        state.connection == WorkerLiveConnection.disconnected;
    final equipmentNames = _equipmentNames(layout);

    final wide = MediaQuery.sizeOf(context).width >= 840;
    final showingShift = _destination == _shiftDestination;
    final selectedTab = showingShift ? 0 : _destination;
    final selectedLabel = showingShift
        ? 'Entrega de turno'
        : _destinations[selectedTab].label;
    final theme = Theme.of(context);
    final tokens = ElectroTokens.of(context);

    void select(int destination) {
      FocusManager.instance.primaryFocus?.unfocus();
      if (destination == 2) {
        if (layout != null && equipmentNames.isNotEmpty) {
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

    return BlocListener<WorkerMonitoringController, WorkerMonitoringState>(
      listener: (context, state) {
        _syncAlarm(state);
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
          flexibleSpace: DecoratedBox(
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
                  color: theme.colorScheme.onPrimary,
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
                    color: AppColors.lightBlueText,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              onPressed: state.loading ? null : controller.refresh,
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
                    onRefresh: controller.refresh,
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
                                      WorkerAlertsSection(
                                        result: state.alerts,
                                        equipmentNames: equipmentNames,
                                        loading: state.loading,
                                        onRefresh: controller.refresh,
                                        onOpen: (alert) =>
                                            Navigator.of(context).push<void>(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    WorkerAlertDetail(
                                                      initialAlert: alert,
                                                      onSessionEnded:
                                                          widget.onSessionEnded,
                                                      statusNotices: (state) =>
                                                          _statusNotices(
                                                            state,
                                                            _equipmentNames(
                                                              state.layout.data,
                                                            ),
                                                          ),
                                                    ),
                                              ),
                                            ),
                                        liveDisconnected: liveDisconnected,
                                      ),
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
                                    ] else if (_destination == 4) ...[
                                      WorkerNotice(
                                        icon: Icons.account_circle_outlined,
                                        title: widget.workerName,
                                        message: layout?.name,
                                        prominent: true,
                                      ),
                                      const SizedBox(height: 12),
                                      _WorkerAction(
                                        icon: Icons.assignment_outlined,
                                        title: 'Terminar mi turno',
                                        onTap: () => select(_shiftDestination),
                                      ),
                                      const SizedBox(height: 12),
                                      OutlinedButton.icon(
                                        onPressed: widget.onSignOut,
                                        icon: const Icon(Icons.logout_rounded),
                                        label: const Text('Cerrar sesión'),
                                      ),
                                    ] else
                                      WorkerShiftSection(
                                        repository: widget.shifts,
                                        onSessionEnded: widget.onSessionEnded,
                                        onFinished: () =>
                                            setState(() => _destination = 0),
                                        workerName: widget.workerName,
                                        activeAlerts:
                                            liveDisconnected ||
                                                state.alerts.failure != null
                                            ? null
                                            : state.alerts.data?.items,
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

const _shiftDestination = 5;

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
  NavigationDestination(icon: Icon(Icons.menu_rounded), label: 'Más'),
];

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/account_more.dart';
import '../../telemetry/telemetry_history_screen.dart';
import '../../telemetry/telemetry_screen.dart';
import '../data/staff_api.dart';
import '../data/staff_repository.dart';
import '../data/staff_energy_repository.dart';
import '../data/staff_management_repository.dart';
import '../domain/staff_models.dart';
import 'staff_alert_resolution_sheet.dart';
import 'staff_dashboard_controller.dart';
import 'staff_dashboard_content.dart';
import 'staff_equipment_screen.dart';
import 'staff_energy_screen.dart';
import 'staff_management_screen.dart';
import 'staff_session.dart';
import 'staff_section_navigation.dart';
import 'staff_widgets.dart';

class StaffDashboardScreen extends StatefulWidget {
  final StaffRepository repository;
  final String email;
  const StaffDashboardScreen({
    super.key,
    required this.repository,
    required this.email,
  });
  @override
  State<StaffDashboardScreen> createState() => StaffDashboardScreenState();
}

class StaffDashboardScreenState extends State<StaffDashboardScreen>
    with WidgetsBindingObserver {
  late final StaffDashboardController controller;
  final _saving = <String>{};
  final _alerts = GlobalKey();
  final _scroll = ScrollController();
  var _dashboardDestination = StaffDestination.home;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller = StaffDashboardController(widget.repository)..load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) controller.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.close();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _acknowledge(
    StaffStore store,
    StaffEquipment equipment,
    StaffAlert alert,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Reconocer alerta'),
        content: const Text(
          'Se registrará que viste esta alerta. Reconocerla no resuelve la incidencia ni cambia el estado del equipo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reconocer'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted || _saving.contains(alert.id)) return;
    setState(() => _saving.add(alert.id));
    try {
      final updated = await widget.repository.acknowledge(
        store.id,
        equipment,
        alert,
      );
      if (!mounted || controller.state.selected?.id != store.id) return;
      final recognized = updated.status == 'ACKNOWLEDGED';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            recognized
                ? 'Alerta reconocida. La incidencia sigue pendiente de atención.'
                : 'El estado cambió. Se actualizará la lista.',
          ),
        ),
      );
      await controller.refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(staffError(error))));
      }
    } finally {
      if (mounted) setState(() => _saving.remove(alert.id));
    }
  }

  Future<void> _openResolution(
    StaffStore store,
    StaffEquipment equipment,
    StaffAlert alert,
  ) async {
    final result = await showModalBottomSheet<StaffAlertResolution>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      isDismissible: false,
      barrierColor: AppColors.darkNavy.withValues(alpha: 0.4),
      backgroundColor: AppColors.surface,
      builder: (_) => StaffAlertResolutionSheet(
        repository: widget.repository,
        store: store,
        equipment: equipment,
        initialAlert: alert,
      ),
    );
    if (!mounted ||
        result == null ||
        controller.state.selected?.id != store.id) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result == StaffAlertResolution.resolved
              ? 'Alerta resuelta.'
              : 'La alerta ya estaba resuelta.',
        ),
      ),
    );
    await controller.refresh();
  }

  Widget _navigation(StaffDestination destination) =>
      StaffSectionNavigation(destination: destination, onSelected: _navigate);

  void _openEnergy(StaffStore store) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => StaffEnergyScreen(
          store: store,
          repository: StaffEnergyRepository(widget.repository, store),
          navigation: _navigation(StaffDestination.energy),
        ),
      ),
    );
  }

  void _openManagement(StaffStore store) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => StaffManagementScreen(
          store: store,
          repository: StaffManagementRepository(widget.repository, store),
          navigation: _navigation(StaffDestination.management),
        ),
      ),
    );
  }

  void openMore() {
    if (!mounted) return;
    final session = context.read<StaffSession>();
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            BlocBuilder<StaffDashboardController, StaffDashboardState>(
              bloc: controller,
              builder: (context, state) => AccountMoreScreen(
                subtitle: state.selected?.name,
                navigation: _navigation(StaffDestination.more),
                content: AccountMoreSection(
                  account: [
                    AccountMoreRow(
                      icon: Icons.person_outline,
                      title: widget.email.isEmpty
                          ? 'Cuenta del encargado'
                          : widget.email,
                      subtitle: 'Cuenta del encargado',
                    ),
                    AccountMoreRow(
                      icon: Icons.store_outlined,
                      title: 'Local seleccionado',
                      subtitle:
                          state.selected?.name ??
                          'Selecciona un local en Inicio',
                    ),
                    const AccountMoreRow(
                      icon: Icons.lock_outline,
                      title: 'Acceso a Electrolink',
                      subtitle: 'Correo y contraseña',
                    ),
                  ],
                  activity: [
                    AccountMoreRow(
                      icon: Icons.notifications_outlined,
                      title: 'Alertas activas',
                      subtitle: 'Consulta las incidencias del local',
                      onTap: () => _navigate(StaffDestination.alerts),
                    ),
                    if (state.selected != null) ...[
                      AccountMoreRow(
                        icon: Icons.show_chart,
                        title: 'Energía y mantenimiento',
                        subtitle: 'Consumo e inspecciones del local',
                        onTap: () => _navigate(StaffDestination.energy),
                      ),
                      AccountMoreRow(
                        icon: Icons.settings_outlined,
                        title: 'Gestión',
                        subtitle: 'Dispositivos, equipo y auditoría',
                        onTap: () => _navigate(StaffDestination.management),
                      ),
                    ],
                  ],
                  onSignOut: session.signOut,
                ),
              ),
            ),
      ),
    );
  }

  Future<void> _navigate(StaffDestination destination) async {
    if (destination == StaffDestination.more) {
      openMore();
      return;
    }
    final store = controller.state.selected;
    if ((destination == StaffDestination.energy ||
            destination == StaffDestination.management) &&
        store == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona un local en Inicio.')),
      );
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
    switch (destination) {
      case StaffDestination.home:
      case StaffDestination.alerts:
        setState(() => _dashboardDestination = destination);
        await _scrollToDashboardSection(destination);
      case StaffDestination.energy:
        _openEnergy(store!);
      case StaffDestination.management:
        _openManagement(store!);
      case StaffDestination.more:
        break;
    }
  }

  Future<void> _scrollToDashboardSection(StaffDestination destination) async {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240);
    if (destination == StaffDestination.home) {
      if (!_scroll.hasClients) return;
      if (duration == Duration.zero) {
        _scroll.jumpTo(0);
      } else {
        await _scroll.animateTo(0, duration: duration, curve: Curves.easeOut);
      }
      return;
    }

    if (_alerts.currentContext == null &&
        _scroll.hasClients &&
        controller.state.dashboard != null) {
      // Build the alerts section when it is outside the list cache.
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    if (_alerts.currentContext case final anchor? when anchor.mounted) {
      await Scrollable.ensureVisible(anchor, duration: duration);
    }
  }

  void _openTelemetry(StaffStore store, StaffEquipment equipment) {
    final navigator = Navigator.of(context);
    final repository = widget.repository;
    navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => EquipmentTelemetryScreen(
          name: equipment.name,
          area: '${equipment.areaName} · ${store.name}',
          load: () => repository.telemetry(store.id, equipment),
          openHistory: () => navigator.push<void>(
            MaterialPageRoute(
              builder: (_) => TelemetryHistoryScreen(
                name: equipment.name,
                area: equipment.areaName,
                load: (from, to) =>
                    repository.voltageHistory(store.id, equipment, from, to),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: _navigation(_dashboardDestination),
    appBar: AppBar(
      title: const Text('ElectroLink'),
      actions: [
        IconButton(
          tooltip: 'Actualizar dashboard',
          onPressed: controller.refresh,
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: 'Cerrar sesión',
          onPressed: () => context.read<StaffSession>().signOut(),
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: BlocBuilder<StaffDashboardController, StaffDashboardState>(
      bloc: controller,
      builder: (context, state) => RefreshIndicator(
        onRefresh: controller.refresh,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.darkNavy,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'OPERACIÓN DEL LOCAL',
                        style: TextStyle(
                          color: AppColors.accentYellow,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tu jornada, de un vistazo',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.email,
                        style: const TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Revisa equipos y alertas antes de comenzar.',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                if (state.stores.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  InputDecorator(
                    decoration: const InputDecoration(labelText: 'Local'),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: state.selected?.id,
                        items: state.stores
                            .map(
                              (s) => DropdownMenuItem(
                                value: s.id,
                                child: Text(
                                  s.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (id) {
                          if (id != null) {
                            controller.select(
                              state.stores.firstWhere((s) => s.id == id),
                            );
                          }
                        },
                      ),
                    ),
                  ),
                  if (state.selected != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(state.selected!.address),
                    ),
                ],
                if (state.loading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Consultando local',
                      ),
                    ),
                  ),
                if (state.error != null)
                  StaffMessage(
                    title: 'No pudimos actualizar el local',
                    message: state.error!,
                    retry: controller.refresh,
                  ),
                if (!state.loading &&
                    state.error == null &&
                    state.loadedStores &&
                    state.stores.isEmpty)
                  StaffMessage(
                    title: 'Sin locales disponibles',
                    message:
                        'Esta cuenta no tiene locales accesibles. Consulta con el responsable del local o ingresa con la cuenta de prueba autorizada.',
                    retry: controller.load,
                    action: 'Volver a consultar',
                  ),
                if (state.selected case final store?) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.show_chart_rounded),
                        label: const Text('Energía y mantenimiento'),
                        onPressed: () => _openEnergy(store),
                      ),
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.settings_outlined),
                        label: const Text('Gestión'),
                        onPressed: () => _openManagement(store),
                      ),
                    ],
                  ),
                ],
                if (state.dashboard != null && state.alerts != null)
                  StaffDashboardContent(
                    state: state,
                    saving: _saving,
                    alertsKey: _alerts,
                    onAcknowledge: _acknowledge,
                    onResolve: _openResolution,
                    onOpenTelemetry: (equipment) =>
                        _openTelemetry(state.selected!, equipment),
                    onOpenEquipment: (equipment) => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => StaffEquipmentScreen(
                          repository: widget.repository,
                          store: state.selected!,
                          equipment: equipment,
                        ),
                      ),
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

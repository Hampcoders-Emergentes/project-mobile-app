import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/widgets/account_more.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../data/staff_api.dart';
import '../data/staff_management_repository.dart';
import '../domain/staff_models.dart';
import 'staff_audit_screen.dart';
import 'staff_widgets.dart';

class StaffManagementScreen extends StatefulWidget {
  const StaffManagementScreen({
    super.key,
    required this.store,
    required this.repository,
    this.navigation,
  });

  final StaffStore store;
  final StaffManagementRepository repository;
  final Widget? navigation;

  @override
  State<StaffManagementScreen> createState() => _StaffManagementScreenState();
}

class _StaffManagementScreenState extends State<StaffManagementScreen> {
  late var _devices = widget.repository.devices();
  late var _roster = widget.repository.onDuty();

  Future<void> _refresh() async {
    setState(() {
      _devices = widget.repository.devices();
      _roster = widget.repository.onDuty();
    });
    try {
      await Future.wait<Object>([_devices, _roster], eagerError: false);
    } catch (_) {
      // Each section displays its own retry action.
    }
  }

  void _openDevice(StaffManagedDevice device) => _dialog(
    title: 'Detalle del dispositivo',
    load: () => widget.repository.device(device.id),
    content: (data) => [
      Text(data.serial, style: Theme.of(context).textTheme.titleMedium),
      Text(_connection(data)),
      Text(_lastPing(data)),
      Text('Firmware: ${data.firmware ?? 'Sin información'}'),
      if (data.registeredAt case final date?)
        Text('Registrado: ${staffTime(date)}'),
    ],
  );

  void _openRoster(StaffDutyRoster roster) => _dialog(
    title: 'Trabajadores en turno',
    load: () async => roster,
    content: (data) => [
      if (data.shifts.isEmpty)
        const Text('No hay trabajadores en turno en este local.'),
      for (final shift in data.shifts)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(shift.name),
          subtitle: Text(
            [
              _shiftRole(shift.role),
              '${staffTime(shift.startsAt)} – ${staffTime(shift.endsAt)}',
              if (shift.id == data.accountableId) 'Responsable en turno',
            ].join('\n'),
          ),
        ),
    ],
  );

  void _openInvite() => _dialog(
    title: 'Invitación al local',
    load: widget.repository.invite,
    content: (invite) => [_InviteContent(invite: invite)],
  );

  void _dialog<T>({
    required String title,
    required Future<T> Function() load,
    required List<Widget> Function(T) content,
  }) {
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) =>
          _ManagementDialog(title: title, load: load, content: content),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarBg,
        foregroundColor: AppColors.darkNavy,
        toolbarHeight: 68,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Gestión'),
            Text(
              widget.store.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar gestión',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      bottomNavigationBar: widget.navigation ?? AccountMoreBar.maybeOf(context),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(tokens.spacing),
                children: [
                  FutureBuilder<List<StaffManagedDevice>>(
                    future: _devices,
                    builder: (context, snapshot) {
                      final waiting =
                          snapshot.connectionState != ConnectionState.done;
                      final devices = waiting ? null : snapshot.data;
                      final online = devices?.where(_isOnline).length;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: tokens.gap,
                            children: [
                              Text(
                                'Dispositivos IoT',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (online != null)
                                StatusChip(
                                  '$online en línea',
                                  tone: online > 0
                                      ? WorkerNoticeTone.success
                                      : WorkerNoticeTone.neutral,
                                  icon: Icons.sensors,
                                ),
                            ],
                          ),
                          SizedBox(height: tokens.gap),
                          _ManagementCard(
                            children: [
                              if (waiting)
                                const LinearProgressIndicator(
                                  semanticsLabel: 'Consultando dispositivos',
                                )
                              else if (devices == null)
                                _ManagementRow(
                                  icon: Icons.sync_problem_outlined,
                                  title:
                                      'No se pudieron cargar los dispositivos',
                                  subtitle: 'Reintentar',
                                  onTap: () => setState(
                                    () =>
                                        _devices = widget.repository.devices(),
                                  ),
                                )
                              else if (devices.isEmpty)
                                const _ManagementRow(
                                  icon: Icons.sensors_off,
                                  title: 'Sin dispositivos registrados',
                                )
                              else
                                for (final device in devices)
                                  _ManagementRow(
                                    icon: Icons.sensors,
                                    title: device.serial,
                                    subtitle: [
                                      _connection(device),
                                      _lastPing(device, relative: true),
                                      if (device.firmware case final version?)
                                        'Firmware $version',
                                    ].join('\n'),
                                    subtitleColor: _isOnline(device)
                                        ? const Color(0xFF167055)
                                        : AppColors.idText,
                                    onTap: () => _openDevice(device),
                                  ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  SizedBox(height: tokens.sectionGap),
                  const SectionHeader('Equipo y auditoría'),
                  SizedBox(height: tokens.gap),
                  _ManagementCard(
                    children: [
                      FutureBuilder<StaffDutyRoster>(
                        future: _roster,
                        builder: (context, snapshot) {
                          final waiting =
                              snapshot.connectionState != ConnectionState.done;
                          final roster = waiting ? null : snapshot.data;
                          final people = roster?.shifts
                              .map((shift) => shift.workerCode)
                              .toSet()
                              .length;
                          return _ManagementRow(
                            icon: Icons.groups_outlined,
                            title: 'Trabajadores en turno',
                            subtitle: waiting
                                ? 'Consultando turnos…'
                                : people == null
                                ? 'No disponible. Toca para reintentar.'
                                : people == 1
                                ? '1 trabajador en turno'
                                : '$people trabajadores en turno',
                            onTap: waiting
                                ? null
                                : roster == null
                                ? () => setState(
                                    () => _roster = widget.repository.onDuty(),
                                  )
                                : () => _openRoster(roster),
                          );
                        },
                      ),
                      _ManagementRow(
                        icon: Icons.mail_outline,
                        title: 'Enviar invitación',
                        subtitle: 'Consulta el QR y el código de acceso',
                        onTap: _openInvite,
                      ),
                      _ManagementRow(
                        icon: Icons.description_outlined,
                        title: 'Registro de auditoría',
                        subtitle: 'Consulta cambios y accesos',
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                StaffAuditScreen(repository: widget.repository),
                          ),
                        ),
                      ),
                    ],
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

class _ManagementCard extends StatelessWidget {
  const _ManagementCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return Card(
      color: AppColors.surface,
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: const BorderSide(color: AppColors.lightGray),
      ),
      child: Column(
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0)
              Divider(
                height: 1,
                indent: tokens.spacing,
                endIndent: tokens.spacing,
                color: AppColors.lightGray,
              ),
            child,
          ],
        ],
      ),
    );
  }
}

class _ManagementRow extends StatelessWidget {
  const _ManagementRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleColor = AppColors.idText,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color subtitleColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    leading: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.drawerBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Icon(icon, color: AppColors.primaryBlue, size: 20),
      ),
    ),
    title: Text(
      title,
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        color: AppColors.darkNavy,
      ),
    ),
    subtitle: subtitle == null
        ? null
        : Text(subtitle!, style: TextStyle(color: subtitleColor)),
    trailing: onTap == null
        ? null
        : const Icon(Icons.chevron_right, color: AppColors.idText),
    onTap: onTap,
  );
}

class _ManagementDialog<T> extends StatefulWidget {
  const _ManagementDialog({
    required this.title,
    required this.load,
    required this.content,
  });

  final String title;
  final Future<T> Function() load;
  final List<Widget> Function(T) content;

  @override
  State<_ManagementDialog<T>> createState() => _ManagementDialogState<T>();
}

class _ManagementDialogState<T> extends State<_ManagementDialog<T>> {
  late var _data = widget.load();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: FutureBuilder<T>(
      future: _data,
      builder: (context, snapshot) => SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (snapshot.connectionState != ConnectionState.done)
              const LinearProgressIndicator(
                semanticsLabel: 'Consultando información',
              )
            else if (snapshot.hasError) ...[
              Text(staffError(snapshot.error!)),
              TextButton(
                onPressed: () => setState(() => _data = widget.load()),
                child: const Text('Reintentar'),
              ),
            ] else
              ...widget.content(snapshot.requireData),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cerrar'),
      ),
    ],
  );
}

class _InviteContent extends StatelessWidget {
  const _InviteContent({required this.invite});

  final StaffStoreInvite invite;

  @override
  Widget build(BuildContext context) {
    if (!invite.active || !invite.expiresAt.isAfter(DateTime.now())) {
      return const Text(
        'La invitación venció. Vuelve a abrirla para obtener el código vigente.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (invite.qrPayload case final payload? when payload.isNotEmpty)
          Center(
            child: QrImageView(
              data: payload,
              size: 184,
              backgroundColor: AppColors.surface,
              semanticsLabel: 'QR de invitación al local',
              errorStateBuilder: (_, _) =>
                  const Text('QR no disponible. Usa el código manual.'),
            ),
          ),
        const Text(
          'Escanea el QR o ingresa el código en la app del trabajador.',
        ),
        const SizedBox(height: 12),
        SelectableText(
          invite.code,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text('Vence: ${staffTime(invite.expiresAt)}'),
        TextButton.icon(
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Copiar código'),
          onPressed: () async {
            if (!invite.expiresAt.isAfter(DateTime.now())) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('La invitación venció. Vuelve a abrirla.'),
                ),
              );
              return;
            }
            try {
              await Clipboard.setData(ClipboardData(text: invite.code));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Código copiado.')),
                );
              }
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Selecciona y copia el código manualmente.'),
                  ),
                );
              }
            }
          },
        ),
      ],
    );
  }
}

bool _isOnline(StaffManagedDevice device) =>
    device.status == 'ACTIVE' && device.connection == 'ONLINE';

String _connection(StaffManagedDevice device) =>
    device.status == 'DECOMMISSIONED'
    ? 'Dado de baja'
    : switch (device.connection) {
        'ONLINE' => 'En línea',
        'OFFLINE' => 'Sin conexión',
        'NEVER_SEEN' => 'Sin primer ping',
        _ => 'Conexión sin información',
      };

String _lastPing(StaffManagedDevice device, {bool relative = false}) {
  final date = device.lastSeen;
  if (date == null) return 'Último ping sin registro';
  final age = DateTime.now().difference(date);
  if (!relative || age.isNegative || age.inHours >= 1) {
    return 'Último ping: ${staffTime(date)}';
  }
  return age.inMinutes >= 1
      ? 'Último ping hace ${age.inMinutes} min'
      : 'Último ping hace ${age.inSeconds} s';
}

String _shiftRole(String role) => switch (role) {
  'OPERATIONAL_STAFF' => 'Personal operativo',
  'STORE_MANAGER' => 'Encargado',
  'TECHNICIAN' => 'Técnico',
  _ => 'Rol sin información',
};

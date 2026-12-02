import 'package:flutter/material.dart';

import '../../../core/widgets/account_more.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_notice.dart';
import '../data/staff_api.dart';
import '../data/staff_management_repository.dart';
import '../domain/staff_models.dart';
import 'staff_widgets.dart';

class StaffAuditScreen extends StatefulWidget {
  const StaffAuditScreen({super.key, required this.repository});

  final StaffManagementRepository repository;

  @override
  State<StaffAuditScreen> createState() => _StaffAuditScreenState();
}

class _StaffAuditScreenState extends State<StaffAuditScreen> {
  final _items = <Json>[];
  int _page = 0;
  bool _loading = false;
  bool _hasMore = false;
  String? _error;
  bool _failedRefresh = false;

  @override
  void initState() {
    super.initState();
    _load(refresh: true);
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final page = refresh ? 1 : _page + 1;
    try {
      final result = await widget.repository.audit(page);
      if (!mounted) return;
      setState(() {
        if (refresh) _items.clear();
        final ids = {for (final item in _items) ?item['id']};
        _items.addAll(
          result.items.where((item) {
            final id = item['id'];
            return id == null || ids.add(id);
          }),
        );
        _page = page;
        _hasMore = result.hasMore;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _failedRefresh = refresh;
          _error = staffError(error);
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
      appBar: AppBar(
        backgroundColor: AppColors.appBarBg,
        foregroundColor: AppColors.darkNavy,
        title: const Text('Registro de auditoría'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _load(refresh: true),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(tokens.spacing),
                children: [
                  if (_loading)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Consultando auditoría',
                    )
                  else if (_items.isEmpty && _error == null)
                    const WorkerNotice(
                      icon: Icons.history,
                      title: 'Sin registros de auditoría',
                    ),
                  for (final row in _items) ...[
                    _AuditEntry(row: row),
                    SizedBox(height: tokens.gap),
                  ],
                  if (_error case final message?)
                    WorkerNotice(
                      icon: Icons.sync_problem_outlined,
                      title: 'No se pudo consultar la auditoría',
                      message: message,
                      live: true,
                      action: TextButton(
                        onPressed: () => _load(refresh: _failedRefresh),
                        child: const Text('Reintentar'),
                      ),
                    )
                  else if (_hasMore)
                    OutlinedButton(
                      onPressed: _loading ? null : _load,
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

class _AuditEntry extends StatelessWidget {
  const _AuditEntry({required this.row});

  final Json row;

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    final timestamp = DateTime.tryParse(row['timestampUtc']?.toString() ?? '');
    final title = _text(row['summary']) ?? _event(row);
    final actor = _text(row['actorName']);
    final status = switch (row['status']) {
      'SUCCESS' => 'Correcto',
      'UNAUTHORIZED' => 'Sin autorización',
      'FORBIDDEN' => 'Acceso denegado',
      'FAILED' => 'Fallido',
      _ => 'Resultado sin información',
    };
    return Card(
      color: AppColors.surface,
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: const BorderSide(color: AppColors.lightGray),
      ),
      child: ListTile(
        leading: Icon(
          Icons.description_outlined,
          color: row['status'] == 'SUCCESS'
              ? AppColors.primaryBlue
              : AppColors.idText,
        ),
        title: Text(title),
        subtitle: Text(
          [
            if (timestamp != null) staffTime(timestamp),
            ?actor,
            status,
            ?_text(row['targetName']),
          ].join(' · '),
        ),
      ),
    );
  }
}

String _event(Json row) {
  final action = switch (row['action']) {
    'AUTHENTICATE' => 'Acceso',
    'CREATE' => 'Creación',
    'READ' => 'Consulta',
    'UPDATE' => 'Actualización',
    'DELETE' => 'Eliminación',
    _ => 'Actividad del local',
  };
  final type = _text(row['eventType']);
  if (type != null) return type.replaceAll('_', ' ');
  final resource = _text(row['resource']);
  return resource == null ? action : '$action · $resource';
}

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

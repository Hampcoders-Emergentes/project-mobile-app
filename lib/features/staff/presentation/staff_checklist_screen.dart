import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/widgets/account_more.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/widgets/worker_visuals.dart';
import '../../telemetry/telemetry_screen.dart' show TelemetryCard;
import '../data/staff_api.dart';
import '../data/staff_energy_repository.dart';
import '../domain/staff_models.dart';
import 'staff_checklist_signature.dart';
import 'staff_widgets.dart';

const _results = {
  'PASS': 'Cumple',
  'FAIL': 'No cumple',
  'NOT_APPLICABLE': 'No aplica',
};

const _labels = {
  'PANEL_ACCESS_CLEAR': 'Tableros accesibles, cerrados y despejados',
  'PANEL_LABELS': 'Interruptores identificados por circuito o equipo',
  'RCD_TEST': 'Prueba de interruptores diferenciales',
  'NO_EXPOSED_WIRING':
      'Cableado sin daños, conexiones improvisadas ni conductores expuestos',
  'CABLES_AWAY_FROM_WATER_HEAT':
      'Cables alejados del agua, la grasa y el calor',
  'PLUGS_SOCKETS_OK': 'Enchufes y tomacorrientes en buen estado',
  'NO_DAISY_CHAINS': 'Sin regletas sobrecargadas ni extensiones encadenadas',
  'EQUIPMENT_GROUNDING': 'Puesta a tierra de los equipos metálicos',
  'PANEL_DRY': 'Tableros sin humedad, condensación ni fugas cercanas',
  'EMERGENCY_LIGHTING': 'Iluminación y señales de emergencia operativas',
  'EXTINGUISHER_CLASS_C': 'Extintor de CO₂ o clase C disponible y vigente',
  'LOCKOUT_KIT': 'Candados y etiquetas de bloqueo disponibles',
  'STAFF_BRIEFED': 'Personal informado sobre el corte eléctrico de emergencia',
};

class StaffChecklistScreen extends StatefulWidget {
  const StaffChecklistScreen({
    super.key,
    required this.repository,
    required this.inspectorId,
  });

  final StaffEnergyRepository repository;
  final String inspectorId;

  @override
  State<StaffChecklistScreen> createState() => _StaffChecklistScreenState();
}

class _StaffChecklistScreenState extends State<StaffChecklistScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _title = TextEditingController();
  final _signature = StaffSignatureController();
  final _answers = <String, String>{};
  final _notes = <String, String>{};

  late final DateTime _monday;
  late Future<List<Json>> _template;
  Json? _record;
  bool _saving = false;
  bool _signatureRegistered = false;
  String? _error;
  String? _attemptBody;
  String? _attemptKey;
  Set<String> _missing = {};

  String get _week => _monday.toIso8601String().split('T').first;
  bool get _submitted => _record?['status'] == 'SUBMITTED';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _monday = DateTime.utc(now.year, now.month, now.day - now.weekday + 1);
    _template = _load();
    _signature.addListener(_invalidateSignature);
  }

  @override
  void dispose() {
    _signature.dispose();
    _name.dispose();
    _title.dispose();
    super.dispose();
  }

  void _invalidateSignature() => _signatureRegistered = false;

  Future<List<Json>> _load() async {
    // Attach error handlers to both requests immediately.
    final results = await Future.wait<Object?>([
      widget.repository.checklistTemplate(),
      widget.repository.checklistForWeek(_week, widget.inspectorId),
    ]);
    final template = results[0] as List<Json>;
    if (template.isEmpty) {
      throw const FormatException('Empty checklist template');
    }
    if (!mounted) return template;
    _record = results[1] as Json?;
    _name.text = _record?['inspectorName'] as String? ?? '';
    for (final item in jsonItems(_record?['items'] ?? const [])) {
      final code = item['code'] as String;
      final result = item['result'] as String;
      if (_results.containsKey(result)) _answers[code] = result;
      if (item['notes'] case final String notes) _notes[code] = notes;
    }
    return template;
  }

  Future<void> _save(List<Json> template, {required bool submit}) async {
    if (_saving || _submitted) return;
    final validFields = _form.currentState?.validate() ?? false;
    final missing = {
      for (final item in template)
        if (item['code'] case final String code)
          if (!_answers.containsKey(code) ||
              (_answers[code] == 'FAIL' &&
                  (_notes[code]?.trim().isEmpty ?? true)))
            code,
    };
    if (!validFields ||
        (submit &&
            (missing.isNotEmpty ||
                !_signature.hasSignature ||
                _title.text.trim().isEmpty))) {
      setState(() {
        _missing = submit ? missing : {};
        _error = submit
            ? 'Completa los controles, las notas requeridas, el cargo y la firma.'
            : 'Revisa los datos del borrador.';
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
      _missing = {};
    });
    try {
      final name = _name.text.trim();
      final body = <String, dynamic>{
        if (_record?['id'] case final String id) 'checklistId': id,
        'inspectorStaffId': widget.inspectorId,
        'inspectorName': name,
        'weekOf': _week,
        if (_record?['observations'] case final String observations)
          'observations': observations,
        'status': submit ? 'SUBMITTED' : 'DRAFT',
        'items': [
          for (final item in template)
            if (item['code'] case final String code)
              if (_answers[code] case final String result)
                {
                  'code': code,
                  'result': result,
                  if (_notes[code]?.trim() case final String note
                      when note.isNotEmpty)
                    'notes': note,
                },
        ],
      };
      final encoded = jsonEncode(body);
      if (_attemptBody != encoded) {
        _attemptBody = encoded;
        final random = Random.secure();
        _attemptKey = List.generate(
          24,
          (_) => random.nextInt(256),
        ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
      }
      if (submit && !_signatureRegistered) {
        final png = await _signature.png();
        if (!mounted) return;
        if (png.length > 256 * 1024) {
          setState(
            () => _error =
                'La firma supera el tamaño permitido. Limpia el recuadro y vuelve a dibujarla.',
          );
          return;
        }
        await widget.repository.registerComplianceSignature(
          signerName: name,
          signerTitle: _title.text.trim(),
          imageBase64: base64Encode(png),
        );
        if (!mounted) return;
        _signatureRegistered = true;
      }
      final saved = await widget.repository.saveChecklist(body, _attemptKey!);
      if (!mounted) return;
      final status = saved['status'];
      if (saved['id'] is! String ||
          (status != 'SUBMITTED' && status != 'DRAFT')) {
        throw const FormatException('Checklist not confirmed');
      }
      final registered = status == 'SUBMITTED'
          ? jsonItems(saved['items']).length
          : 0;
      setState(() {
        _record = saved;
        _attemptBody = null;
        _attemptKey = null;
      });
      if (submit && status == 'SUBMITTED') {
        await showDialog<void>(
          context: context,
          useRootNavigator: false,
          barrierDismissible: false,
          builder: (context) => _ChecklistConfirmation(registered: registered),
        );
        if (mounted) Navigator.of(context).pop(true);
      } else if (submit) {
        setState(() {
          _missing = {
            for (final field in (saved['missingFields'] as List? ?? const []))
              if (field is String) field.split('.').first,
          };
          _error =
              'La firma quedó registrada. El checklist se guardó como borrador.';
        });
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Borrador guardado.')));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = submit && _signatureRegistered
              ? 'La firma quedó registrada. No se pudo confirmar el envío. ${staffError(error)}'
              : staffError(error);
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        bottomNavigationBar: AccountMoreBar.maybeOf(context, enabled: !_saving),
        appBar: AppBar(
          backgroundColor: AppColors.appBarBg,
          foregroundColor: AppColors.darkNavy,
          title: const Text('Checklist semanal'),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: FutureBuilder<List<Json>>(
                future: _template,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Consultando checklist',
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    return Padding(
                      padding: EdgeInsets.all(tokens.spacing),
                      child: StaffMessage(
                        title: 'No se pudo cargar el checklist.',
                        message: staffError(snapshot.error!),
                        retry: () => setState(() => _template = _load()),
                      ),
                    );
                  }
                  return _checklist(context, snapshot.requireData);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _checklist(BuildContext context, List<Json> template) {
    final tokens = ElectroTokens.of(context);
    final count = template
        .where((item) => _answers.containsKey(item['code']))
        .length;
    final percent = (count / template.length * 100).round();
    return Form(
      key: _form,
      child: ListView(
        padding: EdgeInsets.all(tokens.spacing),
        children: [
          Text(
            'Seguridad eléctrica · ${_weekLabel(_monday)}',
            style: const TextStyle(color: AppColors.idText),
          ),
          SizedBox(height: tokens.gap),
          TelemetryCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader('Inspección semanal'),
                SizedBox(height: tokens.gap),
                Wrap(
                  spacing: tokens.gap,
                  runSpacing: tokens.gap,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('$count de ${template.length} controles respondidos'),
                    StatusChip(
                      _submitted ? 'Enviado' : '$percent % completado',
                      tone: _submitted || count == template.length
                          ? WorkerNoticeTone.success
                          : WorkerNoticeTone.neutral,
                      icon: _submitted
                          ? Icons.check_circle_outline
                          : Icons.fact_check_outlined,
                    ),
                  ],
                ),
                for (final item in template) ...[
                  const Divider(),
                  _control(context, item),
                ],
              ],
            ),
          ),
          SizedBox(height: tokens.spacing),
          if (_submitted)
            Text('Inspección enviada por ${_name.text}.')
          else ...[
            _signatureSection(context),
            SizedBox(height: tokens.spacing),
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
              style: _primaryButton,
              onPressed: _saving ? null : () => _save(template, submit: true),
              child: Text(
                _saving ? 'Guardando…' : 'Registrar firma y enviar checklist',
              ),
            ),
            TextButton(
              onPressed: _saving ? null : () => _save(template, submit: false),
              child: const Text('Guardar borrador'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _control(BuildContext context, Json item) {
    final code = item['code'] as String;
    final label = _labels[code] ?? item['label'] as String;
    final result = _answers[code];
    final notes = _notes[code];
    final tokens = ElectroTokens.of(context);
    if (_submitted) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text(
          [
            _results[result] ?? 'Sin respuesta',
            if (notes != null && notes.isNotEmpty) notes,
          ].join('\n'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                result == 'PASS'
                    ? Icons.check_circle
                    : result == 'FAIL'
                    ? Icons.error_outline
                    : Icons.circle_outlined,
                size: 18,
                color: result == 'PASS'
                    ? const Color(0xFF167055)
                    : result == 'FAIL'
                    ? AppColors.errorRed
                    : AppColors.idText,
              ),
            ),
            SizedBox(width: tokens.gap),
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.titleSmall),
            ),
          ],
        ),
        SizedBox(height: tokens.gap / 2),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: result,
          decoration: InputDecoration(
            labelText: 'Resultado',
            errorText: _missing.contains(code) && result == null
                ? 'Selecciona un resultado.'
                : null,
          ),
          items: [
            for (final entry in _results.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: _saving
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _answers[code] = value;
                    _missing.remove(code);
                  });
                },
        ),
        if (result == 'FAIL') ...[
          SizedBox(height: tokens.gap),
          TextFormField(
            key: ValueKey('note:$code'),
            initialValue: notes,
            enabled: !_saving,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: 'Describe el hallazgo',
              errorText: _missing.contains(code)
                  ? 'Escribe una nota para este hallazgo.'
                  : null,
            ),
            onChanged: (value) {
              _notes[code] = value;
              if (_missing.contains(code) && value.trim().isNotEmpty) {
                setState(() => _missing.remove(code));
              }
            },
            validator: (value) => (value?.trim().length ?? 0) > 500
                ? 'Máximo 500 caracteres.'
                : null,
          ),
        ],
      ],
    );
  }

  Widget _signatureSection(BuildContext context) {
    final tokens = ElectroTokens.of(context);
    return TelemetryCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: SectionHeader('Firma digital')),
              TextButton(
                onPressed: _saving ? null : _signature.clear,
                child: const Text('Limpiar'),
              ),
            ],
          ),
          StaffChecklistSignaturePad(controller: _signature, enabled: !_saving),
          SizedBox(height: tokens.gap),
          const Text(
            'Dibuja tu firma. Quedará vigente para los documentos de cumplimiento del local.',
            style: TextStyle(color: AppColors.idText),
          ),
          SizedBox(height: tokens.spacing),
          TextFormField(
            controller: _name,
            onChanged: (_) => _invalidateSignature(),
            enabled: !_saving,
            decoration: const InputDecoration(
              labelText: 'Nombre del inspector',
            ),
            maxLength: 120,
            validator: (value) {
              final text = value?.trim() ?? '';
              return text.isEmpty || text.length > 120
                  ? 'Ingresa el nombre del inspector.'
                  : null;
            },
          ),
          TextFormField(
            controller: _title,
            onChanged: (_) => _invalidateSignature(),
            enabled: !_saving,
            decoration: const InputDecoration(labelText: 'Cargo para la firma'),
            maxLength: 120,
            validator: (value) => (value?.trim().length ?? 0) > 120
                ? 'Máximo 120 caracteres.'
                : null,
          ),
        ],
      ),
    );
  }
}

String _weekLabel(DateTime start) {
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
  final end = start.add(const Duration(days: 6));
  final startYear = start.year == end.year ? '' : ' ${start.year}';
  return '${start.day} ${months[start.month - 1]}$startYear – '
      '${end.day} ${months[end.month - 1]} ${end.year}';
}

final _primaryButton = FilledButton.styleFrom(
  backgroundColor: AppColors.primaryBlue,
  foregroundColor: AppColors.surface,
  minimumSize: const Size(48, 52),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
);

class _ChecklistConfirmation extends StatelessWidget {
  const _ChecklistConfirmation({required this.registered});

  final int registered;

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.surface,
    surfaceTintColor: Colors.transparent,
    constraints: const BoxConstraints.tightFor(width: 345),
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    scrollable: true,
    icon: const Center(
      child: CircleAvatar(
        foregroundColor: Color(0xFF167055),
        backgroundColor: AppColors.greenBg,
        child: Icon(Icons.check_rounded),
      ),
    ),
    title: const Text('Checklist enviado', textAlign: TextAlign.center),
    content: Text(
      'Se registraron $registered controles. La firma se guardó para los documentos de cumplimiento del local.',
      textAlign: TextAlign.center,
    ),
    actions: [
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: _primaryButton,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Volver a Energía'),
        ),
      ),
    ],
  );
}

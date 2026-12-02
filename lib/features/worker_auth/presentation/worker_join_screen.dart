import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/worker_notice.dart';
import '../domain/worker_onboarding.dart';
import 'worker_auth_controller.dart';
import 'worker_onboarding_notice.dart';

enum WorkerJoinResult { joined, signIn, changeCode }

class WorkerJoinScreen extends StatefulWidget {
  const WorkerJoinScreen({super.key, required this.invite, required this.code});

  final WorkerInvitePreview invite;
  final String code;

  @override
  State<WorkerJoinScreen> createState() => _WorkerJoinScreenState();
}

class _WorkerJoinScreenState extends State<WorkerJoinScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _dni = TextEditingController();
  final _pin = TextEditingController();
  final _confirmPin = TextEditingController();
  String _role = 'Personal operativo';
  bool _submitting = false;
  WorkerOnboardingFailure? _failure;
  Map<String, String> _fieldErrors = const {};

  static const _roles = [
    'Personal operativo',
    'Cocina',
    'Atención',
    'Limpieza',
  ];

  @override
  void dispose() {
    for (final controller in [_name, _email, _dni, _pin, _confirmPin]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_form.currentState!.validate()) return;
    final auth = context.read<WorkerAuthController>();
    FocusScope.of(context).unfocus();
    final request = WorkerJoinRequest(
      inviteCode: widget.code,
      fullName: _name.text.trim(),
      email: _email.text.trim().toLowerCase(),
      dni: _dni.text,
      pin: _pin.text,
      roleLabel: _role,
    );
    setState(() {
      _failure = null;
      _fieldErrors = const {};
      _submitting = true;
    });
    try {
      await auth.join(widget.invite, request);
      if (mounted) Navigator.of(context).pop(WorkerJoinResult.joined);
    } on WorkerOnboardingFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _failure = failure;
        _fieldErrors = failure.fieldErrors;
        _submitting = false;
      });
    }
  }

  String? _serverError(String field) => switch (_fieldErrors[field]) {
    'REQUIRED' => 'Completa este campo.',
    'TOO_SHORT' => 'El valor es demasiado corto.',
    'TOO_LONG' => 'El valor es demasiado largo.',
    'INVALID_EMAIL' => 'Ingresa un correo electrónico válido.',
    null => null,
    _ => 'El valor ingresado no es válido.',
  };

  void _clearFieldError(String field) {
    if (_fieldErrors.containsKey(field)) {
      setState(() => _fieldErrors = {..._fieldErrors}..remove(field));
    }
  }

  String? _validatePin(String? value) {
    final pin = value ?? '';
    if (!RegExp(r'^[0-9]{4}$').hasMatch(pin)) {
      return 'Ingresa un PIN de 4 dígitos.';
    }
    final digits = pin.codeUnits;
    final step = digits[1] - digits[0];
    if (step.abs() <= 1 &&
        digits[2] - digits[1] == step &&
        digits[3] - digits[2] == step) {
      return 'Evita repetir dígitos o usar secuencias.';
    }
    return null;
  }

  Widget _pinField({required bool confirm}) => TextFormField(
    controller: confirm ? _confirmPin : _pin,
    enabled: !_submitting,
    keyboardType: TextInputType.number,
    obscureText: true,
    autocorrect: false,
    enableSuggestions: false,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(4),
    ],
    decoration: InputDecoration(
      labelText: confirm ? 'Confirmar PIN' : 'Crear PIN de acceso',
      helperMaxLines: 2,
      helperText: confirm
          ? null
          : '4 dígitos, sin repeticiones ni secuencias simples',
    ),
    forceErrorText: confirm ? null : _serverError('pin'),
    onChanged: confirm ? null : (_) => _clearFieldError('pin'),
    validator: confirm
        ? (value) => value == _pin.text ? null : 'Los PIN no coinciden.'
        : _validatePin,
  );

  @override
  Widget build(BuildContext context) {
    final issue = _failure?.issue;
    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
        appBar: AppBar(title: const Text('Crear cuenta de operario')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    WorkerNotice(
                      icon: Icons.storefront_outlined,
                      title: 'Te estás uniendo a: ${widget.invite.storeName}',
                      tone: WorkerNoticeTone.success,
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _name,
                      enabled: !_submitting,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Nombre completo',
                      ),
                      forceErrorText: _serverError('fullName'),
                      onChanged: (_) => _clearFieldError('fullName'),
                      validator: (value) {
                        final length = value?.trim().length ?? 0;
                        return length >= 2 && length <= 120
                            ? null
                            : 'Escribe un nombre de 2 a 120 caracteres.';
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _email,
                      enabled: !_submitting,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Correo electrónico',
                      ),
                      forceErrorText: _serverError('email'),
                      onChanged: (_) => _clearFieldError('email'),
                      validator: (value) =>
                          RegExp(
                            r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                          ).hasMatch(value?.trim() ?? '')
                          ? null
                          : 'Ingresa un correo electrónico válido.',
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _dni,
                      enabled: !_submitting,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'DNI'),
                      forceErrorText: _serverError('dni'),
                      onChanged: (_) => _clearFieldError('dni'),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(8),
                      ],
                      validator: (value) => value?.length == 8
                          ? null
                          : 'Ingresa los 8 dígitos de tu DNI.',
                    ),
                    const SizedBox(height: 12),
                    _pinField(confirm: false),
                    const SizedBox(height: 12),
                    _pinField(confirm: true),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _role,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Rol operativo',
                      ),
                      forceErrorText: _serverError('roleLabel'),
                      items: [
                        for (final role in _roles)
                          DropdownMenuItem(value: role, child: Text(role)),
                      ],
                      onChanged: _submitting
                          ? null
                          : (role) {
                              if (role == null) return;
                              setState(() => _role = role);
                              _clearFieldError('roleLabel');
                            },
                    ),
                    if (_failure case final failure?) ...[
                      const SizedBox(height: 16),
                      WorkerOnboardingNotice(failure: failure),
                    ],
                    const SizedBox(height: 20),
                    if (issue == WorkerOnboardingIssue.workerExists ||
                        issue == WorkerOnboardingIssue.storage)
                      FilledButton(
                        onPressed: () =>
                            Navigator.of(context).pop(WorkerJoinResult.signIn),
                        child: const Text('Ir al inicio de sesión'),
                      )
                    else if (issue == WorkerOnboardingIssue.invalidInvite)
                      FilledButton(
                        onPressed: () => Navigator.of(
                          context,
                        ).pop(WorkerJoinResult.changeCode),
                        child: const Text('Usar otro código'),
                      )
                    else
                      FilledButton(
                        onPressed: _submitting ? null : _submit,
                        child: Text(
                          _submitting ? 'Creando cuenta…' : 'Unirme al equipo',
                        ),
                      ),
                    if (_submitting)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: LinearProgressIndicator(
                          semanticsLabel: 'Creando cuenta',
                        ),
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

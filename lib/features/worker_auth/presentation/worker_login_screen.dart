import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/theme/worker_theme.dart';
import '../../../core/widgets/loading_button.dart';
import '../../worker_emergency/presentation/worker_emergency_screen.dart';
import 'worker_auth_controller.dart';
import 'worker_invite_screen.dart';

class WorkerLoginScreen extends StatefulWidget {
  const WorkerLoginScreen({super.key});

  @override
  State<WorkerLoginScreen> createState() => _WorkerLoginScreenState();
}

class _WorkerLoginScreenState extends State<WorkerLoginScreen> {
  final _form = GlobalKey<FormState>();
  final _dni = TextEditingController();
  final _pin = TextEditingController();
  bool _showPin = false;

  bool get _valid => _dni.text.length == 8 && _pin.text.length == 4;

  @override
  void dispose() {
    _dni.dispose();
    _pin.dispose();
    super.dispose();
  }

  void _submit() {
    final auth = context.read<WorkerAuthController>();
    if (!_valid || auth.state.busy || auth.state.needsStorageCleanup) return;
    if (!_form.currentState!.validate()) return;
    final pin = _pin.text;
    _pin.clear();
    if (_showPin) setState(() => _showPin = false);
    FocusScope.of(context).unfocus();
    auth.signIn(_dni.text, pin);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<WorkerAuthController>().state;
    final enabled = !state.busy && !state.needsStorageCleanup;
    final theme = Theme.of(context);
    final horizontalPadding = MediaQuery.sizeOf(context).width < 360
        ? 12.0
        : 20.0;
    return BlocListener<WorkerAuthController, WorkerAuthState>(
      listenWhen: (previous, current) =>
          previous.busy && current.failure != null,
      listener: (context, state) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(_message(context, state.failure!))),
          );
      },
      child: Scaffold(
        floatingActionButton: const WorkerEmergencyButton(),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                24,
                horizontalPadding,
                WorkerEmergencyButton.scrollClearance,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 432),
                child: Card.outlined(
                  margin: EdgeInsets.zero,
                  color: theme.colorScheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _LoginHeader(),
                          const SizedBox(height: 22),
                          TextFormField(
                            controller: _dni,
                            enabled: enabled,
                            decoration: const InputDecoration(
                              labelText: 'DNI',
                              helperText: '8 dígitos',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(8),
                            ],
                            validator: (value) => value?.length == 8
                                ? null
                                : 'Ingresa los 8 dígitos de tu DNI.',
                            onTapOutside: (_) =>
                                FocusScope.of(context).unfocus(),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _pin,
                            enabled: enabled,
                            decoration: InputDecoration(
                              labelText: 'PIN',
                              helperText: '4 dígitos',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: _showPin
                                    ? 'Ocultar PIN'
                                    : 'Mostrar PIN',
                                icon: Icon(
                                  _showPin
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                                onPressed: enabled
                                    ? () => setState(() => _showPin = !_showPin)
                                    : null,
                              ),
                            ),
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.go,
                            obscureText: !_showPin,
                            enableSuggestions: false,
                            autocorrect: false,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            validator: (value) => value?.length == 4
                                ? null
                                : 'Ingresa los 4 dígitos de tu PIN.',
                            onFieldSubmitted: (_) {
                              if (enabled) _submit();
                            },
                            onTapOutside: (_) =>
                                FocusScope.of(context).unfocus(),
                          ),
                          if (state.failure case final failure?) ...[
                            const SizedBox(height: 16),
                            WorkerNotice(
                              icon: Icons.info_outline,
                              title: _message(context, failure),
                              tone: WorkerNoticeTone.caution,
                              live: true,
                            ),
                          ],
                          const SizedBox(height: 20),
                          ListenableBuilder(
                            listenable: Listenable.merge([_dni, _pin]),
                            builder: (context, _) => LoadingButton(
                              label: 'Ingresar',
                              enabled: enabled && _valid,
                              loading: state.busy,
                              onPressed: _submit,
                            ),
                          ),
                          if (state.needsStorageCleanup)
                            TextButton(
                              onPressed: () => context
                                  .read<WorkerAuthController>()
                                  .signOut(),
                              child: const Text('Reintentar cierre de sesión'),
                            ),
                          const SizedBox(height: 20),
                          OutlinedButton.icon(
                            onPressed: enabled
                                ? () => Navigator.of(context).push<void>(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const WorkerInviteScreen(),
                                    ),
                                  )
                                : null,
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            label: const Text(
                              'Unirse a un equipo (Escanear QR)',
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 20),
                          const Divider(height: 1),
                          const SizedBox(height: 16),
                          Text(
                            '¿Olvidaste tu PIN?',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Pide al encargado del local que lo restablezca.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _message(BuildContext context, AppFailure failure) {
    final lockedUntil = failure.lockedUntil?.toLocal();
    return switch (failure.kind) {
      FailureKind.invalidCredentials => 'DNI o PIN incorrectos.',
      FailureKind.accountInactive =>
        'Tu cuenta está inactiva. Avisa al encargado.',
      FailureKind.accountLocked when lockedUntil != null =>
        'Cuenta bloqueada. Vuelve a intentarlo después de las ${TimeOfDay.fromDateTime(lockedUntil).format(context)}.',
      FailureKind.accountLocked => 'Cuenta bloqueada temporalmente.',
      FailureKind.sessionExpired => 'Tu sesión venció. Ingresa de nuevo.',
      FailureKind.connection => 'Revisa tu conexión e inténtalo de nuevo.',
      FailureKind.rateLimited => 'Demasiados intentos. Espera un momento.',
      FailureKind.storage => 'No se pudo acceder a la sesión guardada.',
      FailureKind.unavailable ||
      FailureKind.invalidInput ||
      FailureKind.unconfirmed =>
        'No pudimos iniciar sesión. Inténtalo de nuevo.',
    };
  }
}

class _LoginHeader extends StatelessWidget {
  const _LoginHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Image.asset(
                  WorkerTheme.logoAsset,
                  width: 32,
                  height: 32,
                  excludeFromSemantics: true,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'ElectroLink',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: WorkerTheme.navy,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text('Acceso al local', style: theme.textTheme.headlineLarge),
        ),
        const SizedBox(height: 8),
        Text(
          'Ingresa con el DNI y PIN de tu cuenta de trabajador.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

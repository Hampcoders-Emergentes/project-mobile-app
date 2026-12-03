import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/theme/app_theme.dart';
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
  static final _dniPattern = RegExp(r'^[0-9]{8}$');
  static final _pinPattern = RegExp(r'^[0-9]{4}$');

  final _form = GlobalKey<FormState>();
  final _dni = TextEditingController();
  final _pin = TextEditingController();
  late final _credentials = Listenable.merge([_dni, _pin]);
  bool _showPin = false;

  bool get _valid =>
      _dniPattern.hasMatch(_dni.text) && _pinPattern.hasMatch(_pin.text);

  @override
  void dispose() {
    _dni.dispose();
    _pin.dispose();
    super.dispose();
  }

  void _submit() {
    HapticFeedback.lightImpact();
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
        ? 16.0
        : 24.0;
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: WorkerTheme.line),
    );
    final fieldTheme = theme.inputDecorationTheme.copyWith(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      enabledBorder: fieldBorder,
      disabledBorder: fieldBorder,
      prefixIconColor: AppColors.idText,
      suffixIconColor: AppColors.idText,
    );
    final valueStyle = theme.textTheme.bodyLarge?.copyWith(
      color: WorkerTheme.ink,
      fontSize: 15,
    );
    final labelStyle = theme.textTheme.labelLarge?.copyWith(
      color: WorkerTheme.navy,
      fontWeight: FontWeight.w600,
    );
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
        floatingActionButton: const WorkerEmergencyButton(outlined: true),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                24,
                horizontalPadding,
                WorkerEmergencyButton.scrollClearance,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 432),
                child: Theme(
                  data: theme.copyWith(inputDecorationTheme: fieldTheme),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _LoginHeader(),
                        const SizedBox(height: 32),
                        ExcludeSemantics(child: Text('DNI', style: labelStyle)),
                        const SizedBox(height: 8),
                        Semantics(
                          label: 'DNI',
                          child: TextFormField(
                            controller: _dni,
                            style: valueStyle,
                            enabled: enabled,
                            decoration: const InputDecoration(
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
                            validator: (value) =>
                                _dniPattern.hasMatch(value ?? '')
                                ? null
                                : 'Ingresa los 8 dígitos de tu DNI.',
                            onTapOutside: (_) =>
                                FocusScope.of(context).unfocus(),
                          ),
                        ),
                        const SizedBox(height: 16),
                        ExcludeSemantics(child: Text('PIN', style: labelStyle)),
                        const SizedBox(height: 8),
                        Semantics(
                          label: 'PIN',
                          child: TextFormField(
                            controller: _pin,
                            style: valueStyle,
                            enabled: enabled,
                            decoration: InputDecoration(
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
                            obscuringCharacter: '•',
                            enableSuggestions: false,
                            autocorrect: false,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            validator: (value) =>
                                _pinPattern.hasMatch(value ?? '')
                                ? null
                                : 'Ingresa los 4 dígitos de tu PIN.',
                            onFieldSubmitted: (_) {
                              if (enabled) _submit();
                            },
                            onTapOutside: (_) =>
                                FocusScope.of(context).unfocus(),
                          ),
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
                          listenable: _credentials,
                          builder: (context, _) => LoadingButton(
                            label: 'Ingresar',
                            enabled: enabled && _valid,
                            loading: state.busy,
                            onPressed: _submit,
                          ),
                        ),
                        if (state.needsStorageCleanup)
                          TextButton(
                            onPressed: () =>
                                context.read<WorkerAuthController>().signOut(),
                            child: const Text('Reintentar cierre de sesión'),
                          ),
                        const SizedBox(height: 20),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 52),
                            backgroundColor: AppColors.surface,
                            side: BorderSide(
                              color: enabled
                                  ? WorkerTheme.blue
                                  : WorkerTheme.line,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: enabled
                              ? () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => const WorkerInviteScreen(),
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
                        const Divider(height: 1, color: AppColors.lightGray),
                        const SizedBox(height: 16),
                        Text(
                          '¿Olvidaste tu PIN?',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: WorkerTheme.navy,
                            fontWeight: FontWeight.w700,
                          ),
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
                color: AppColors.drawerBg,
                borderRadius: BorderRadius.circular(14),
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
        const SizedBox(height: 36),
        Semantics(
          header: true,
          child: Text(
            'Acceso al local',
            style: theme.textTheme.headlineLarge?.copyWith(fontSize: 26),
          ),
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

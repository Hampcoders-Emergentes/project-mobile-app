import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../domain/worker_onboarding.dart';
import 'worker_auth_controller.dart';
import 'worker_join_screen.dart';
import 'worker_onboarding_notice.dart';

class WorkerInviteScreen extends StatefulWidget {
  const WorkerInviteScreen({super.key});

  @override
  State<WorkerInviteScreen> createState() => _WorkerInviteScreenState();
}

class _WorkerInviteScreenState extends State<WorkerInviteScreen> {
  final _code = TextEditingController();
  bool _manual = false;
  bool _scanning = true;
  bool _validating = false;
  WorkerOnboardingFailure? _failure;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _detect(BarcodeCapture capture) {
    if (!_scanning || _manual || _validating) return;
    String? code;
    var sawQr = false;
    for (final barcode in capture.barcodes) {
      if (barcode.format != BarcodeFormat.qrCode) continue;
      sawQr = true;
      if (barcode.rawValue case final payload?) {
        code = workerInviteCode(payload);
        if (code != null) break;
      }
    }
    if (sawQr) _validate(code);
  }

  Future<void> _validate(String? code) async {
    if (_validating) return;
    if (code == null) {
      setState(() {
        _scanning = false;
        _failure = const WorkerOnboardingFailure(
          WorkerOnboardingIssue.invalidInvite,
        );
      });
      return;
    }
    FocusScope.of(context).unfocus();
    final auth = context.read<WorkerAuthController>();
    setState(() {
      _code.text = code;
      _failure = null;
      _scanning = false;
      _validating = true;
    });

    try {
      final invite = await auth.previewInvite(code);
      if (!mounted) return;
      setState(() => _validating = false);
      final result = await Navigator.of(context).push<WorkerJoinResult>(
        MaterialPageRoute(
          builder: (_) => WorkerJoinScreen(invite: invite, code: code),
        ),
      );
      if (!mounted) return;
      switch (result) {
        case WorkerJoinResult.joined || WorkerJoinResult.signIn:
          Navigator.of(context).pop();
        case WorkerJoinResult.changeCode:
          setState(() {
            _code.clear();
            _scanning = !_manual;
          });
        case null:
          setState(() => _scanning = !_manual);
      }
    } on WorkerOnboardingFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _validating = false;
        _failure = failure;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Unirse a un equipo')),
      bottomNavigationBar: _manual
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: OutlinedButton(
                  onPressed: _validating
                      ? null
                      : () => setState(() {
                          _manual = true;
                          _scanning = false;
                          _failure = null;
                        }),
                  child: const Text('Ingresar código manualmente'),
                ),
              ),
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Código de invitación',
                  style: theme.textTheme.headlineLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Escanea el QR o ingresa el código que te dio el gerente del local.',
                ),
                const SizedBox(height: 20),
                if (_failure case final failure?) ...[
                  WorkerOnboardingNotice(failure: failure),
                  const SizedBox(height: 16),
                ],
                if (_manual) ...[
                  TextField(
                    controller: _code,
                    enabled: !_validating,
                    autocorrect: false,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.go,
                    decoration: const InputDecoration(
                      labelText: 'Código de invitación',
                      hintText: 'EL-XXXX-YYYY',
                    ),
                    onSubmitted: (_) => _validate(workerInviteCode(_code.text)),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _validating
                        ? null
                        : () => _validate(workerInviteCode(_code.text)),
                    child: const Text('Verificar código'),
                  ),
                  TextButton(
                    onPressed: _validating
                        ? null
                        : () => setState(() {
                            _manual = false;
                            _scanning = true;
                            _failure = null;
                          }),
                    child: const Text('Escanear QR'),
                  ),
                ] else ...[
                  if (_scanning && !_validating)
                    AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final size = constraints.biggest;
                            final edge =
                                math.min(size.width, size.height) * 0.66;
                            final frame = Rect.fromCenter(
                              center: size.center(Offset.zero),
                              width: edge,
                              height: edge,
                            );
                            return MobileScanner(
                              scanWindow: frame,
                              onDetect: _detect,
                              errorBuilder: (_, _) => ColoredBox(
                                color:
                                    theme.colorScheme.surfaceContainerHighest,
                                child: const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(20),
                                    child: Text(
                                      'No se pudo abrir la cámara. Puedes ingresar el código manualmente.',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ),
                              overlayBuilder: (_, _) => Center(
                                child: IgnorePointer(
                                  child: Container(
                                    width: edge,
                                    height: edge,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: theme.colorScheme.onPrimary,
                                        width: 3,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    )
                  else if (!_validating)
                    FilledButton.icon(
                      onPressed: () => setState(() {
                        _failure = null;
                        _scanning = true;
                      }),
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Escanear de nuevo'),
                    ),
                  const SizedBox(height: 12),
                ],
                if (_validating) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(
                    semanticsLabel: 'Verificando código',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

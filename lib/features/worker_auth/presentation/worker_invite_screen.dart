import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_theme.dart';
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

  void _submitCode() => _validate(workerInviteCode(_code.text));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final horizontalPadding = MediaQuery.sizeOf(context).width < 360
        ? 16.0
        : 24.0;
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.appBarBg,
        foregroundColor: WorkerTheme.navy,
        leadingWidth: 64,
        leading: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
          child: BackButton(
            style: IconButton.styleFrom(
              foregroundColor: WorkerTheme.blue,
              backgroundColor: AppColors.drawerBg,
              shape: controlShape,
            ),
          ),
        ),
        titleSpacing: 0,
        title: const Text('Unirse a un equipo'),
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
      ),
      bottomNavigationBar: _manual
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  8,
                  horizontalPadding,
                  12,
                ),
                child: Align(
                  alignment: Alignment.center,
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 432),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.surface,
                          minimumSize: const Size(48, 52),
                          side: BorderSide(
                            color: _validating
                                ? WorkerTheme.line
                                : WorkerTheme.blue,
                          ),
                          shape: controlShape,
                        ),
                        onPressed: _validating
                            ? null
                            : () => setState(() {
                                _manual = true;
                                _scanning = false;
                                _failure = null;
                              }),
                        child: const Text(
                          'Ingresar código manualmente',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                24,
                horizontalPadding,
                24,
              ),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
                  ExcludeSemantics(
                    child: Text(
                      'Código de invitación',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: WorkerTheme.navy,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    label: 'Código de invitación',
                    child: TextField(
                      controller: _code,
                      enabled: !_validating,
                      autocorrect: false,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.go,
                      decoration: InputDecoration(
                        hintText: 'EL-XXXX-YYYY',
                        hintStyle: const TextStyle(color: AppColors.idText),
                        prefixIcon: const Icon(Icons.key_outlined),
                        prefixIconColor: AppColors.idText,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: WorkerTheme.line),
                        ),
                      ),
                      onSubmitted: (_) => _submitCode(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 52),
                      shape: controlShape,
                    ),
                    onPressed: _validating ? null : _submitCode,
                    child: const Text('Verificar código'),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.drawerBg,
                      minimumSize: const Size(48, 48),
                      shape: controlShape,
                    ),
                    onPressed: _validating
                        ? null
                        : () => setState(() {
                            _manual = false;
                            _scanning = true;
                            _failure = null;
                          }),
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    label: const Text('Escanear QR'),
                  ),
                ] else ...[
                  if (_scanning && !_validating) ...[
                    _InviteScanner(onDetect: _detect),
                    const SizedBox(height: 12),
                    Text(
                      'Coloca el QR dentro del recuadro',
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ] else if (!_validating)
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

class _InviteScanner extends StatelessWidget {
  const _InviteScanner({required this.onDetect});

  final ValueChanged<BarcodeCapture> onDetect;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const radius = BorderRadius.all(Radius.circular(20));
            final size = constraints.biggest;
            final edge = size.shortestSide * 0.66;
            final scanWindow = Rect.fromCenter(
              center: size.center(Offset.zero),
              width: edge,
              height: edge,
            );

            Widget scanGuide() => Center(
              child: Container(
                width: edge,
                height: edge,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
              ),
            );

            return MobileScanner(
              scanWindow: scanWindow,
              onDetect: onDetect,
              placeholderBuilder: (_) => ColoredBox(
                color: WorkerTheme.navy,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    scanGuide(),
                    const Center(
                      child: Icon(
                        Icons.qr_code_scanner_rounded,
                        color: AppColors.lightBlueText,
                        size: 40,
                      ),
                    ),
                  ],
                ),
              ),
              errorBuilder: (_, _) => const ColoredBox(
                color: WorkerTheme.navy,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'No se pudo abrir la cámara. Puedes ingresar el código manualmente.',
                      style: TextStyle(color: AppColors.surface),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
              overlayBuilder: (_, _) => IgnorePointer(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipPath(
                      clipper: _ScanShade(scanWindow),
                      child: const ColoredBox(color: Color(0xA6182442)),
                    ),
                    scanGuide(),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ScanShade extends CustomClipper<Path> {
  const _ScanShade(this.window);

  final Rect window;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRRect(RRect.fromRectAndRadius(window, const Radius.circular(20)));

  @override
  bool shouldReclip(_ScanShade oldClipper) => window != oldClipper.window;
}

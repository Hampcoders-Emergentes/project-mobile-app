import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/account_more.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/worker_notice.dart';
import '../../../core/theme/worker_theme.dart';

class WorkerEmergencyButton extends StatelessWidget {
  const WorkerEmergencyButton({
    super.key,
    this.critical = false,
    this.outlined = false,
  });

  final bool critical;
  final bool outlined;

  static const scrollClearance = 96.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final button = FloatingActionButton.extended(
      heroTag: null,
      backgroundColor: outlined ? WorkerTheme.dangerSurface : WorkerTheme.navy,
      foregroundColor: outlined
          ? WorkerTheme.danger
          : theme.colorScheme.onPrimary,
      elevation: outlined ? 0 : 9,
      shape: outlined
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: AppColors.criticalBorder),
            )
          : StadiumBorder(
              side: BorderSide(color: theme.colorScheme.onPrimary, width: 2),
            ),
      icon: Icon(
        outlined ? Icons.warning_amber_rounded : Icons.headset_mic_outlined,
      ),
      label: const Text('Emergencia'),
      onPressed: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const WorkerEmergencyScreen(),
          ),
        );
      },
    );
    if (!critical || MediaQuery.disableAnimationsOf(context)) return button;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      child: button,
      builder: (context, progress, child) => Transform.scale(
        scale: 1 + math.sin(math.pi * progress) * 0.045,
        child: child,
      ),
    );
  }
}

class WorkerEmergencyScreen extends StatelessWidget {
  const WorkerEmergencyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: AccountMoreBar.maybeOf(context),
      appBar: AppBar(title: const Text('Emergencia')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: const [
                WorkerNotice(
                  icon: Icons.warning_amber_rounded,
                  title: 'No toques a la persona',
                  message: 'Puede seguir en contacto con la corriente.',
                  tone: WorkerNoticeTone.critical,
                ),
                SizedBox(height: 20),
                _EmergencySteps(
                  title: '1. Asegura la zona',
                  steps: [
                    'Mantén distancia mientras exista riesgo eléctrico.',
                    'Corta la alimentación solo si puedes hacerlo sin exponerte.',
                  ],
                ),
                SizedBox(height: 20),
                _EmergencySteps(
                  title: '2. Pide ayuda',
                  steps: [
                    'Llama al número local de emergencias e indica que es una lesión eléctrica.',
                    'Avisa al encargado del local.',
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmergencySteps extends StatelessWidget {
  const _EmergencySteps({required this.title, required this.steps});

  final String title;
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: textTheme.titleLarge),
        ),
        for (final (index, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: const ShapeDecoration(
                    color: WorkerTheme.navy,
                    shape: StadiumBorder(),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${index + 1}',
                    style: textTheme.labelLarge?.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(step, style: textTheme.bodyLarge)),
              ],
            ),
          ),
      ],
    );
  }
}

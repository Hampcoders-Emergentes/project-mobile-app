import 'package:flutter/material.dart';

import '../../../core/theme/worker_notice.dart';
import '../domain/worker_onboarding.dart';

class WorkerOnboardingNotice extends StatelessWidget {
  const WorkerOnboardingNotice({super.key, required this.failure});

  final WorkerOnboardingFailure failure;

  @override
  Widget build(BuildContext context) => WorkerNotice(
    icon: Icons.info_outline,
    title: switch (failure.issue) {
      WorkerOnboardingIssue.invalidInvite =>
        'El código QR expiró o no es válido. Pide al gerente que genere uno nuevo.',
      WorkerOnboardingIssue.workerExists =>
        'Este DNI ya tiene una cuenta. Ingresa con tu DNI y PIN.',
      WorkerOnboardingIssue.emailExists =>
        'Este correo ya está registrado. Usa otro correo.',
      WorkerOnboardingIssue.planLimitReached =>
        'El local alcanzó el límite de trabajadores de su plan. Avisa al gerente.',
      WorkerOnboardingIssue.invalidFields =>
        'Revisa los datos marcados e inténtalo de nuevo.',
      WorkerOnboardingIssue.connection =>
        'No hay conexión con el servicio. Revisa tu conexión e inténtalo de nuevo.',
      WorkerOnboardingIssue.rateLimited =>
        'Demasiados intentos. Espera un momento antes de volver a intentarlo.',
      WorkerOnboardingIssue.storage =>
        'No se pudo guardar la sesión. Intenta ingresar con tu DNI y PIN.',
      WorkerOnboardingIssue.unavailable =>
        'No se pudo completar la solicitud. Inténtalo de nuevo.',
    },
    tone: WorkerNoticeTone.caution,
    live: true,
  );
}

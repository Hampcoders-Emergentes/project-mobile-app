import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app_electrolink/core/domain/app_failure.dart';
import 'package:mobile_app_electrolink/core/widgets/mobile_nav_bar.dart';
import 'package:mobile_app_electrolink/core/widgets/loading_button.dart';
import 'package:mobile_app_electrolink/features/worker_auth/presentation/splash_page.dart';
import 'package:mobile_app_electrolink/features/worker_auth/domain/worker_auth_repository.dart';
import 'package:mobile_app_electrolink/features/worker_auth/domain/worker_onboarding.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/domain/worker_leakage_audio.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/domain/worker_monitoring_repository.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/presentation/worker_alerts_section.dart';
import 'package:mobile_app_electrolink/features/worker_reports/domain/worker_report_repository.dart';
import 'package:mobile_app_electrolink/features/worker_shifts/domain/worker_shift_repository.dart';
import 'package:mobile_app_electrolink/features/worker_emergency/presentation/worker_emergency_screen.dart';
import 'package:mobile_app_electrolink/main.dart';

void main() {
  testWidgets(
    'Reconnection sends the pending shift and updates the home and history',
    (tester) async {
      final changes = StreamController<WorkerAlertsEvent>();
      final shifts = _Shifts()..notes = 'Revisar el horno antes de abrir';
      final monitoring = _Monitoring()
        ..emptyAlerts = true
        ..changes = changes.stream;
      await tester.pumpElectroLink(
        ElectroLinkApp(
          auth: _Auth()..session = _worker,
          monitoring: monitoring,
          reports: _Reports(),
          shifts: (_) => shifts,
        ),
      );
      expect(shifts.returnedReceipt, isFalse);
      changes.add(const WorkerAlertsConnectionChanged(connected: false));
      await tester.pumpAndSettle();
      shifts.canRecover = true;
      changes.add(const WorkerAlertsConnectionChanged(connected: true));
      await tester.pumpAndSettle();
      expect(shifts.returnedReceipt, isTrue);
      expect(find.text('Cierre pendiente registrado'), findsOneWidget);
      final receipt = find.text('Ver comprobante');
      await tester.ensureVisible(receipt);
      await tester.tap(receipt);
      await tester.pumpAndSettle();
      expect(find.text('Cierre de turno registrado'), findsOneWidget);
      expect(find.text('Freidora demo'), findsOneWidget);
      final equipment = find.text('Ver equipos del cierre');
      await tester.ensureVisible(equipment);
      await tester.tap(equipment);
      await tester.pumpAndSettle();
      expect(find.text('Horno demo'), findsOneWidget);

      final returnToAlerts = find.text('Volver a alertas');
      await tester.scrollUntilVisible(
        returnToAlerts.hitTestable(),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(returnToAlerts);
      await tester.pumpAndSettle();
      expect(shifts.notes, isNull);

      final history = find.text('Ver historial de turnos');
      await tester.scrollUntilVisible(
        history.hitTestable(),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('Revisar el horno antes de abrir'),
        findsOneWidget,
      );
      await tester.tap(history);
      await tester.pumpAndSettle();
      expect(find.text('Historial de turnos'), findsOneWidget);
      expect(find.text('Ana Demo'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      unawaited(changes.close());
      await tester.pump();
    },
  );

  testWidgets(
    'Worker archives, undoes, and restores a resolved history alert',
    (tester) async {
      final monitoring = _Monitoring();
      await tester.pumpElectroLink(
        ElectroLinkApp(
          auth: _Auth()..session = _worker,
          monitoring: monitoring,
          reports: _Reports(),
          shifts: _shifts,
        ),
      );
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      final historyRow = find.text('Historial de alertas');
      await tester.scrollUntilVisible(
        historyRow.hitTestable(),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(historyRow);
      await tester.pumpAndSettle();
      expect(
        monitoring.historyFilters.first,
        WorkerAlertHistoryFilter.unarchived,
      );
      expect(find.text('Archivar'), findsOneWidget);

      await tester.tap(find.text('Archivar'));
      await tester.pumpAndSettle();
      expect(find.text('Alerta archivada'), findsOneWidget);
      expect(find.text('Archivar'), findsNothing);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(find.text('Alerta restaurada'), findsOneWidget);
      expect(find.text('Archivar'), findsOneWidget);

      await tester.tap(find.text('Archivar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archivadas'));
      await tester.pumpAndSettle();
      expect(monitoring.historyFilters.last, WorkerAlertHistoryFilter.archived);
      expect(find.text('Restaurar'), findsOneWidget);
      await tester.tap(find.text('Restaurar'));
      await tester.pumpAndSettle();
      expect(find.text('No hay alertas archivadas.'), findsOneWidget);

      await tester.tap(find.text('Historial'));
      await tester.pumpAndSettle();
      expect(find.text('Archivar'), findsOneWidget);
      expect(monitoring.archiveWrites, [
        ('history-resolved', true),
        ('history-resolved', false),
        ('history-resolved', true),
        ('history-resolved', false),
      ]);
      expect(monitoring.alertReads, 1);
    },
  );

  testWidgets(
    'Worker joins manually after camera denial and opens monitoring',
    (tester) async {
      const camera = MethodChannel(
        'dev.steenbakker.mobile_scanner/scanner/method',
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(camera, (call) async {
        return call.method == 'request' ? false : 0;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(camera, null));
      final auth = _Auth();
      final monitoring = _Monitoring()..emptyAlerts = true;
      await tester.pumpElectroLink(
        ElectroLinkApp(
          auth: auth,
          monitoring: monitoring,
          reports: _Reports(),
          shifts: _shifts,
        ),
      );

      final join = find.text('Unirse a un equipo (Escanear QR)');
      await tester.ensureVisible(join);
      await tester.tap(join);
      await tester.pumpAndSettle();
      expect(find.textContaining('No se pudo abrir la cámara'), findsOneWidget);
      final manual = find.text('Ingresar código manualmente');
      await tester.ensureVisible(manual);
      await tester.tap(manual);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'EL-DEAD-BEEF');
      await tester.tap(find.text('Verificar código'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('El código QR expiró o no es válido'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField).last, 'el-k7qm-4xpd');
      await tester.tap(find.text('Verificar código'));
      await tester.pumpAndSettle();
      expect(find.text('Te estás uniendo a: Local Demo'), findsOneWidget);

      final fields = find.byType(TextFormField);
      for (final (index, value) in [
        '  Persona Demo  ',
        '  DEMO@EXAMPLE.COM  ',
        '45678912',
        '2583',
        '2583',
      ].indexed) {
        final field = fields.at(index);
        await tester.scrollUntilVisible(
          field,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(field, value);
      }
      final submit = find.text('Unirme al equipo');
      await tester.scrollUntilVisible(
        submit.hitTestable(),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(auth.joined?.inviteCode, 'EL-K7QM-4XPD');
      expect(auth.joined?.fullName, 'Persona Demo');
      expect(auth.joined?.email, 'demo@example.com');
      expect(auth.signIns, 0);
      expect(monitoring.storeId, _worker.storeId);
      expect(find.byType(MobileNavBar), findsOneWidget);
    },
  );

  testWidgets(
    'All redesigned destinations remain usable at 360 points with large text',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpElectroLink(
        ElectroLinkApp(
          auth: _Auth()..session = _worker,
          monitoring: _Monitoring(),
          reports: _Reports(),
          shifts: _shifts,
        ),
      );
      expect(find.text('Fuga eléctrica crítica'), findsOneWidget);
      for (final (icon, heading) in [
        (Icons.inventory_2_outlined, 'Áreas y equipos'),
        (Icons.more_horiz, _worker.fullName),
      ]) {
        await tester.tap(
          find.descendant(
            of: find.byType(MobileNavBar),
            matching: find.byIcon(icon),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(heading),
          140,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Emergency panel: hold to alert, call buttons, no floating chips',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final reports = _Reports();
      await tester.pumpElectroLink(
        ElectroLinkApp(
          auth: _Auth()..session = _worker,
          monitoring: _Monitoring()..emptyAlerts = true,
          reports: reports,
          shifts: _shifts,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Emergencia'));
      await tester.pumpAndSettle();

      // No floating Emergencia or Más on the emergency screen itself.
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('Más'), findsNothing);
      expect(find.byType(MobileNavBar), findsNothing);

      // A plain tap must not trigger the alert.
      final panic = find.text('Activar Alerta de Emergencia en el Local');
      await tester.tap(panic);
      await tester.pump(const Duration(seconds: 2));
      expect(reports.lastReport, isNull);

      // Holding sends a critical manual report and shows the confirmation.
      final hold = await tester.startGesture(tester.getCenter(panic));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 1500));
      await hold.up();
      await tester.pumpAndSettle();
      expect(reports.lastReport?.$3, ReportCategory.sparks);
      expect(
        find.text('Alerta crítica enviada al encargado y al equipo en turno'),
        findsOneWidget,
      );

      // Main panel card falls back when nothing is labelled as a panel.
      await tester.scrollUntilVisible(
        find.text('Ubica el tablero general'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Corte de energía — Tablero principal'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Emergency call buttons dial the local numbers', (tester) async {
    final dialed = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: WorkerEmergencyScreen(
          managerPhone: '+51987654321',
          launcher: (uri) async {
            dialed.add(uri);
            return true;
          },
        ),
      ),
    );
    for (final label in const [
      'Bomberos · 116',
      'SAMU · Ambulancia · 106',
      'Policía · 105',
      'Llamar al encargado del local',
    ]) {
      final button = find.text(label);
      await tester.scrollUntilVisible(
        button,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .getSize(
              find.ancestor(of: button, matching: find.byType(FilledButton)),
            )
            .height,
        greaterThanOrEqualTo(52),
      );
      await tester.tap(button);
      await tester.pump();
    }
    expect(dialed.map((uri) => uri.toString()), [
      'tel:116',
      'tel:106',
      'tel:105',
      'tel:+51987654321',
    ]);
    // Without a repository the alert card is disabled.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Esperando los datos del local. Llama a emergencias si es urgente.',
      ),
      findsOneWidget,
    );
  });

  for (final size in const [Size(360, 800), Size(393, 852)]) {
    testWidgets('Navigation and Emergencia do not overlap or overflow at '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpElectroLink(
        ElectroLinkApp(
          auth: _Auth()..session = _worker,
          monitoring: _Monitoring(),
          reports: _Reports(),
          shifts: _shifts,
        ),
      );
      final bar = find.byType(MobileNavBar);
      expect(bar, findsOneWidget);
      final barRect = tester.getRect(bar);
      final emergency = tester.getRect(find.text('Emergencia'));
      expect(emergency.bottom, lessThanOrEqualTo(barRect.top));
      expect(barRect.bottom, lessThanOrEqualTo(size.height));
      for (final label in const [
        'Inicio',
        'Equipos',
        'Reportar',
        'Alertas',
        'Más',
      ]) {
        final rect = tester.getRect(
          find.descendant(of: bar, matching: find.byTooltip(label)),
        );
        expect(barRect.contains(rect.center), isTrue, reason: label);
      }
      final destinations = find.descendant(
        of: bar,
        matching: find.byType(InkWell),
      );
      for (var i = 0; i < 5; i++) {
        final box = tester.getSize(destinations.at(i));
        expect(box.width, greaterThanOrEqualTo(48));
        expect(box.height, greaterThanOrEqualTo(48));
      }
      expect(tester.takeException(), isNull);

      await tester.tap(
        find.descendant(of: bar, matching: find.byTooltip('Más')),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Cerrar sesión'), findsNothing);
      await tester.ensureVisible(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      final logout = tester.getRect(find.text('Cerrar sesión'));
      expect(logout.bottom, lessThanOrEqualTo(tester.getRect(bar).top));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Opening an alert only confirms it on explicit request', (
    tester,
  ) async {
    final monitoring = _Monitoring();
    await tester.pumpElectroLink(
      ElectroLinkApp(
        auth: _Auth()..session = _worker,
        monitoring: monitoring,
        reports: _Reports(),
        shifts: _shifts,
      ),
    );
    await tester.pumpAndSettle();
    final card = find.text('Fuga eléctrica · Crítica');
    await tester.scrollUntilVisible(
      card,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('Detalle de alerta'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Área: Cocina')), findsOneWidget);
    expect(monitoring.acknowledgedId, isNull);

    final confirm = find.text('Confirmar que la vi');
    await tester.scrollUntilVisible(
      confirm.hitTestable(),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(monitoring.acknowledgedId, 'alert-test');
    final active = find.text(
      'La alerta sigue activa hasta que el encargado la resuelva.',
    );
    await tester.scrollUntilVisible(
      active,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.bySemanticsLabel(RegExp('Estado: Reconocida')), findsOneWidget);

    // Acknowledging opens a "Lectura confirmada" dialog; dismiss it first.
    expect(find.text('Lectura confirmada'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Fuga eléctrica · Crítica'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Fuga eléctrica · Crítica'), findsOneWidget);
    expect(monitoring.emptyAlerts, isFalse);
  });

  testWidgets('Worker can register a handover and return to alerts', (
    tester,
  ) async {
    final shifts = _Shifts();
    await tester.pumpElectroLink(
      ElectroLinkApp(
        auth: _Auth()..session = _worker,
        monitoring: _Monitoring()..emptyAlerts = true,
        reports: _Reports(),
        shifts: (_) => shifts,
      ),
    );
    await tester.pumpAndSettle();
    final finishShift = find.text('Terminar mi turno');
    await tester.scrollUntilVisible(
      finishShift.hitTestable(),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(finishShift);
    await tester.pumpAndSettle();
    expect(find.text('Cierre de turno'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Revisar freidora');
    final submit = find.text('Registrar cierre');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(shifts.notes, 'Revisar freidora');
    expect(find.text('Cierre de turno registrado'), findsOneWidget);

    final backToAlerts = find.text('Volver a alertas');
    await tester.scrollUntilVisible(
      backToAlerts.hitTestable(),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(backToAlerts);
    await tester.pumpAndSettle();
    expect(shifts.notes, isNull);
    expect(find.text('Alertas activas'), findsOneWidget);
  });

  testWidgets('Live events refresh the worker alert list without a tap', (
    tester,
  ) async {
    final changes = StreamController<WorkerAlertsEvent>();
    final auth = _Auth()..session = _worker;
    final monitoring = _Monitoring()
      ..changes = changes.stream
      ..emptyAlerts = true;
    await tester.pumpElectroLink(
      ElectroLinkApp(
        auth: auth,
        monitoring: monitoring,
        reports: _Reports(),
        shifts: _shifts,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin alertas activas.'), findsOneWidget);

    changes.add(
      const WorkerAlertChanged(
        WorkerAlert(
          id: 'leakage',
          sequence: 10,
          equipmentId: 'equipment-1',
          kind: AlertKind.leakage,
          status: AlertStatus.open,
          isCritical: true,
          isCriticalLeakage: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fuga eléctrica crítica'), findsOneWidget);
    expect(monitoring.alertReads, 1);

    monitoring.snapshotSequence = 11;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Sin alertas activas.'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(MobileNavBar),
        matching: find.byTooltip('Más'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(changes.hasListener, isFalse);
    unawaited(changes.close());
    await tester.pump();
  });

  testWidgets('Critical leakage plays once until the last incident resolves', (
    tester,
  ) async {
    final changes = StreamController<WorkerAlertsEvent>();
    final audio = _LeakageAudio();
    final monitoring = _Monitoring()
      ..changes = changes.stream
      ..emptyAlerts = true;
    await tester.pumpElectroLink(
      ElectroLinkApp(
        auth: _Auth()..session = _worker,
        monitoring: monitoring,
        reports: _Reports(),
        shifts: _shifts,
        createLeakageAudio: () => audio,
      ),
    );
    await tester.pumpAndSettle();

    changes.add(
      const WorkerAlertChanged(
        WorkerAlert(
          id: 'manual',
          sequence: 10,
          equipmentId: 'equipment-1',
          kind: AlertKind.manualReport,
          status: AlertStatus.open,
          isCritical: true,
          isCriticalLeakage: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(audio.starts, 0);

    void emitLeakage(
      int sequence,
      AlertStatus status, {
      String id = 'leakage',
    }) {
      changes.add(
        WorkerAlertChanged(
          WorkerAlert(
            id: id,
            sequence: sequence,
            equipmentId: 'equipment-1',
            kind: AlertKind.leakage,
            status: status,
            isCritical: true,
            isCriticalLeakage: true,
          ),
        ),
      );
    }

    emitLeakage(11, AlertStatus.open);
    await tester.pumpAndSettle();
    final activate = find.text('Activar sonido');
    expect(activate, findsOneWidget);
    await tester.tap(activate);
    await tester.pumpAndSettle();
    expect(activate, findsNothing);
    expect(audio.starts, 2);

    emitLeakage(12, AlertStatus.open);
    emitLeakage(13, AlertStatus.open, id: 'other-leakage');
    changes.add(const WorkerAlertsConnectionChanged(connected: false));
    await tester.pumpAndSettle();
    expect(find.text('Conexión en vivo interrumpida'), findsOneWidget);
    expect(find.text('Fuga eléctrica crítica'), findsOneWidget);
    expect(audio.starts, 2);

    emitLeakage(14, AlertStatus.resolved);
    await tester.pumpAndSettle();
    expect(audio.stops, 0);
    emitLeakage(15, AlertStatus.resolved, id: 'other-leakage');
    await tester.pumpAndSettle();
    expect(audio.stops, 1);
    expect(find.text('Fuga eléctrica crítica'), findsNothing);

    changes.add(const WorkerAlertsConnectionChanged(connected: true));
    await tester.pumpAndSettle();
    expect(find.text('Conexión en vivo interrumpida'), findsNothing);
    expect(monitoring.alertReads, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(audio.disposed, isTrue);
    unawaited(changes.close());
    await tester.pump();
  });

  testWidgets(
    'Worker sees the origin and timings of separate leakage incidents',
    (tester) async {
      final incidents = [
        WorkerAlert(
          id: 'first',
          equipmentId: 'freidora',
          kind: AlertKind.leakage,
          isCritical: true,
          origin: AlertOrigin.sensor,
          status: AlertStatus.open,
          capturedAt: DateTime(2026, 11, 30, 12, 9, 18),
          lastDetectedAt: DateTime(2026, 11, 30, 12, 10, 15),
          repeatCount: 7,
        ),
        const WorkerAlert(
          id: 'second',
          equipmentId: 'freidora',
          kind: AlertKind.leakage,
          isCritical: true,
          origin: AlertOrigin.sensor,
          status: AlertStatus.open,
          repeatCount: 5,
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkerAlertsSection(
              result: (
                data: ActiveWorkerAlerts(
                  hasCriticalLeakage: true,
                  items: incidents,
                ),
                failure: null,
              ),
              equipmentNames: const {'freidora': 'Freidora demo'},
              loading: false,
              onRefresh: () {},
            ),
          ),
        ),
      );

      expect(find.text('Fuga eléctrica · Crítica'), findsNWidgets(2));
      final first = tester.widget<Text>(
        find.textContaining('7 detecciones adicionales'),
      );
      expect(first.data, contains('Sensor · Abierta'));
      // The card shows the most recent detection; the first one is only
      // shown when no last detection exists.
      expect(first.data, isNot(contains('Primera detección')));
      expect(first.data, contains('Última detección 30/11/2026 12:10:15'));
      expect(find.textContaining('5 detecciones adicionales'), findsOneWidget);
    },
  );

  testWidgets(
    'Worker signs in, sees the assigned store and restores the session',
    (tester) async {
      final signIn = Completer<void>();
      final auth = _Auth()..signInGate = signIn.future;
      final monitoring = _Monitoring();
      final app = ElectroLinkApp(
        auth: auth,
        monitoring: monitoring,
        reports: _Reports(),
        shifts: _shifts,
      );
      await tester.pumpElectroLink(app);
      await tester.pumpAndSettle();

      expect(find.text('DNI'), findsOneWidget);
      expect(find.text('PIN'), findsOneWidget);
      final loginButton = find.descendant(
        of: find.byType(LoadingButton),
        matching: find.byType(TextButton),
      );
      expect(tester.widget<TextButton>(loginButton).onPressed, isNull);
      await tester.enterText(find.byType(TextFormField).at(0), '01234567');
      await tester.enterText(find.byType(TextFormField).at(1), '0527');
      await tester.pump();
      expect(tester.widget<TextButton>(loginButton).onPressed, isNotNull);
      await tester.tap(find.text('Ingresar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.widget<TextButton>(loginButton).onPressed, isNull);
      expect(tester.getSize(loginButton).width, 56);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(MobileNavBar), findsNothing);

      signIn.complete();
      await tester.pump();
      final entrance = find.byWidgetPredicate(
        (widget) =>
            widget is TweenAnimationBuilder<double> &&
            widget.duration == const Duration(milliseconds: 220),
      );
      expect(entrance, findsOneWidget);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MobileNavBar>(find.byType(MobileNavBar)).items,
        hasLength(5),
      );
      expect(find.byType(MobileNavBar), findsOneWidget);

      expect(auth.input, ('01234567', '0527'));
      expect(monitoring.storeId, 'store-worker');
      expect(find.text('Local Demo'), findsOneWidget);
      expect(find.text('Fuga eléctrica crítica'), findsOneWidget);
      expect(find.textContaining('Freidora 1'), findsWidgets);
      expect(
        find.text('Aléjate de Freidora 1 y avisa al encargado.'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Seguridad para limpieza sin verificar.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Seguridad para limpieza sin verificar.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pumpElectroLink(app);
      await tester.pumpAndSettle();
      expect(find.text('Local Demo'), findsOneWidget);
      expect(auth.signIns, 1);

      await tester.tap(
        find.descendant(
          of: find.byType(MobileNavBar),
          matching: find.byTooltip('Más'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresar'), findsOneWidget);
      expect(auth.session, isNull);
    },
  );

  testWidgets('An alert request failure is distinct from an empty list', (
    tester,
  ) async {
    final auth = _Auth()..session = _worker;
    final monitoring = _Monitoring()..failAlerts = true;
    await tester.pumpElectroLink(
      ElectroLinkApp(
        auth: auth,
        monitoring: monitoring,
        reports: _Reports(),
        shifts: _shifts,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Local Demo'), findsOneWidget);
    expect(find.text('No se pudieron consultar las alertas.'), findsOneWidget);
    expect(find.text('Sin alertas activas.'), findsNothing);

    monitoring
      ..failAlerts = false
      ..emptyAlerts = true;
    await tester.tap(find.byTooltip('Actualizar datos'));
    await tester.pumpAndSettle();

    expect(find.text('Sin alertas activas.'), findsOneWidget);
    expect(find.text('Seguridad para limpieza sin verificar.'), findsOneWidget);
  });

  testWidgets('Equipment search opens a report for that equipment', (
    tester,
  ) async {
    final monitor = _Monitoring()..emptyAlerts = true;
    final reports = _Reports();
    await tester.pumpElectroLink(
      ElectroLinkApp(
        auth: _Auth()..session = _worker,
        monitoring: monitor,
        reports: reports,
        shifts: _shifts,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(MobileNavBar),
        matching: find.byIcon(Icons.inventory_2_outlined),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'horno');
    await tester.pumpAndSettle();
    expect(find.text('No encontramos coincidencias'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'freidora');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Freidora 1'));
    await tester.pumpAndSettle();

    expect(find.text('Freidora 1 · Cocina'), findsOneWidget);
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    await tester.tap(find.text('Olor a quemado'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField),
      'Se percibió olor cerca del equipo.',
    );
    final send = find.text('Enviar reporte');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(reports.lastReport, (
      'area-cocina',
      'equipment-1',
      ReportCategory.burningSmell,
      'Se percibió olor cerca del equipo.',
    ));
    expect(find.text('Reporte añadido a un incidente abierto'), findsOneWidget);
    await tester.tap(find.text('Volver a alertas'));
    await tester.pumpAndSettle();
    expect(find.text('Alertas activas'), findsOneWidget);
  });

  testWidgets('Reportar opens the full flow and keeps the draft on back', (
    tester,
  ) async {
    final reports = _Reports();
    await tester.pumpElectroLink(
      ElectroLinkApp(
        auth: _Auth()..session = _worker,
        monitoring: _Monitoring()..emptyAlerts = true,
        reports: reports,
        shifts: _shifts,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.flag_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Paso 1 de 3'), findsOneWidget);
    expect(find.text('Más'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(find.text('Freidora 1'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    await tester.tap(find.text('Ruido inusual'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Se escuchó un golpe.');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    await tester.tap(find.text('Otro'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 3 de 3'), findsOneWidget);
    expect(find.text('Se escuchó un golpe.'), findsOneWidget);
    expect(reports.lastReport, isNull);
  });

  testWidgets('Login and monitoring fit a narrow screen at 200% text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    try {
      final auth = _Auth();
      final app = ElectroLinkApp(
        auth: auth,
        monitoring: _Monitoring(),
        reports: _Reports(),
        shifts: _shifts,
      );
      await tester.pumpElectroLink(app);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Ingresar'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));

      final emergencyButton = find.widgetWithText(
        FloatingActionButton,
        'Emergencia',
      );
      await tester.tap(emergencyButton);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('1. No toques a la persona'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1. No toques a la persona'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('3. Separa con material aislante seco'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(emergencyButton, findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      auth.session = _worker;
      await tester.pumpElectroLink(app);
      await tester.pumpAndSettle();
      expect(find.text('Fuga eléctrica crítica'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(MobileNavBar),
          matching: find.byTooltip('Más'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Limpieza'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Limpieza'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limpieza'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Seguridad para limpieza sin verificar.'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.scrollUntilVisible(
        find.text('Cocina'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Cocina'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(MobileNavBar),
          matching: find.byIcon(Icons.inventory_2_outlined),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Freidora 1'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.tap(find.text('Freidora 1'));
      await tester.pumpAndSettle();
      final equipmentLabel = find.text('Freidora 1 · Cocina');
      await tester.scrollUntilVisible(
        equipmentLabel,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(equipmentLabel, findsOneWidget);
      final observation = find.text('Ruido inusual');
      await tester.scrollUntilVisible(
        observation,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(
        tester.element(observation),
        alignment: 0.45,
      );
      await tester.pumpAndSettle();
      await tester.tap(observation);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Enviar reporte'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    } finally {
      semantics.dispose();
    }
  });
}

WorkerShiftRepository _shifts(WorkerSession _) => _Shifts();

class _Shifts implements WorkerShiftRepository {
  String? notes;
  bool canRecover = false;
  bool returnedReceipt = false;
  ShiftHandoverReceipt? latest;

  @override
  Future<WorkerShiftPage> loadHistory({int page = 1, int pageSize = 20}) async {
    return (items: [?latest], nextPage: null);
  }

  @override
  Future<String?> pendingNotes() async => notes;

  @override
  Future<ShiftHandoverReceipt> submit(String notes) async {
    this.notes = notes;
    return latest = ShiftHandoverReceipt(
      id: 'handover-test',
      shiftDate: '2026-11-30',
      criticalAlerts: 0,
      otherAlerts: 0,
      managerNotified: false,
      workerName: 'Ana Demo',
      notes: notes,
      equipment: const [
        ShiftEquipmentSnapshot(
          name: 'Freidora demo',
          riskLevel: 'CRITICAL_RISK',
        ),
        ShiftEquipmentSnapshot(name: 'Horno demo', operationalState: 'NORMAL'),
      ],
    );
  }

  @override
  Future<ShiftHandoverReceipt?> retryPending() async {
    final pending = notes;
    if (!canRecover || returnedReceipt || pending == null) return null;
    returnedReceipt = true;
    return submit(pending);
  }

  @override
  Future<void> acknowledgeReceipt() async {
    notes = null;
  }
}

class _Reports implements WorkerReportRepository {
  (String, String, ReportCategory, String)? lastReport;

  @override
  Future<ReportReceipt> submit({
    required String areaId,
    required String equipmentId,
    required ReportCategory category,
    required String description,
  }) async {
    lastReport = (areaId, equipmentId, category, description);
    return (attachedToIncident: true, isCritical: true);
  }
}

const _worker = WorkerSession(
  userId: 'us-worker',
  fullName: 'Trabajador Demo',
  storeId: 'store-worker',
);

extension on WidgetTester {
  Future<void> pumpElectroLink(ElectroLinkApp app) async {
    await pumpWidget(app);
    expect(find.byType(SplashPage), findsOneWidget);
    await pumpAndSettle();
    await pump(const Duration(milliseconds: 400));
    await pumpAndSettle();
    expect(find.byType(SplashPage), findsNothing);
  }
}

class _Auth implements WorkerAuthRepository {
  WorkerSession? session;
  (String, String)? input;
  int signIns = 0;
  Future<void>? signInGate;

  @override
  Future<WorkerSession?> restore() async => session;

  @override
  Future<WorkerSession> signIn(String dni, String pin) async {
    input = (dni, pin);
    signIns++;
    await signInGate;
    return session = _worker;
  }

  WorkerJoinRequest? joined;

  @override
  Future<WorkerInvitePreview> previewInvite(String code) async {
    if (code != 'EL-K7QM-4XPD') {
      throw const WorkerOnboardingFailure(WorkerOnboardingIssue.invalidInvite);
    }
    return WorkerInvitePreview(
      storeId: _worker.storeId,
      storeName: 'Local Demo',
      expiresAtUtc: DateTime.utc(2099),
    );
  }

  @override
  Future<WorkerSession> join(
    WorkerInvitePreview invite,
    WorkerJoinRequest request,
  ) async {
    joined = request;
    return session = _worker;
  }

  @override
  Future<void> signOut() async => session = null;
}

class _LeakageAudio implements WorkerLeakageAudio {
  int starts = 0;
  int stops = 0;
  bool disposed = false;

  @override
  Future<void> start() async {
    if (++starts == 1) throw StateError('Audio is blocked');
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _Monitoring implements WorkerMonitoringRepository {
  Stream<WorkerAlertsEvent>? changes;
  int snapshotSequence = 1;
  int alertReads = 0;
  String? acknowledgedId;

  final historyFilters = <WorkerAlertHistoryFilter>[];
  final archiveWrites = <(String, bool)>[];
  bool _archived = false;

  @override
  Future<WorkerAlertHistoryPage> loadAlertHistory(
    WorkerAlertHistoryFilter filter, {
    int page = 1,
  }) async {
    historyFilters.add(filter);
    final items = [
      if (_archived == (filter == WorkerAlertHistoryFilter.archived))
        const WorkerAlert(
          id: 'history-resolved',
          equipmentId: 'equipment-1',
          kind: AlertKind.overvoltage,
          status: AlertStatus.resolved,
          isCritical: false,
        ),
      if (filter != WorkerAlertHistoryFilter.archived)
        for (final status in [
          AlertStatus.open,
          AlertStatus.acknowledged,
          AlertStatus.assigned,
        ])
          WorkerAlert(
            id: 'history-${status.name}',
            equipmentId: 'equipment-1',
            kind: AlertKind.manualReport,
            status: status,
            isCritical: false,
          ),
    ];
    return WorkerAlertHistoryPage(
      items: items,
      page: page,
      pageSize: 20,
      totalItems: items.length,
      totalPages: items.isEmpty ? 0 : 1,
    );
  }

  @override
  Future<WorkerAlertArchiveOutcome> archiveAlert(String alertId) async {
    archiveWrites.add((alertId, true));
    _archived = true;
    return WorkerAlertArchiveOutcome.updated;
  }

  @override
  Future<WorkerAlertArchiveOutcome> restoreAlert(String alertId) async {
    archiveWrites.add((alertId, false));
    _archived = false;
    return WorkerAlertArchiveOutcome.updated;
  }

  @override
  Future<bool> acknowledgeAlert(String alertId) async {
    acknowledgedId = alertId;
    return true;
  }

  @override
  Stream<WorkerAlertsEvent>? watchAlertChanges() => changes;

  String? storeId;
  bool failAlerts = false;
  bool emptyAlerts = false;

  @override
  Future<StoreLayout> loadLayout(String storeId) async {
    this.storeId = storeId;
    return const StoreLayout(
      name: 'Local Demo',
      areas: [
        StoreArea(
          id: 'area-cocina',
          name: 'Cocina',
          equipment: [StoreEquipment(id: 'equipment-1', name: 'Freidora 1')],
        ),
      ],
    );
  }

  @override
  Future<ActiveWorkerAlerts> loadActiveAlerts(String storeId) async {
    alertReads++;
    if (failAlerts) throw const AppFailure(FailureKind.connection);
    if (emptyAlerts) {
      return ActiveWorkerAlerts(
        hasCriticalLeakage: false,
        items: const [],
        latestSequence: snapshotSequence,
      );
    }
    return ActiveWorkerAlerts(
      hasCriticalLeakage: true,
      items: [
        WorkerAlert(
          id: 'alert-test',
          status: acknowledgedId == null
              ? AlertStatus.open
              : AlertStatus.acknowledged,
          equipmentId: 'equipment-1',
          kind: AlertKind.leakage,
          isCritical: true,
        ),
      ],
    );
  }
}

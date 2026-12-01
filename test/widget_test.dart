import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app_electrolink/core/domain/app_failure.dart';
import 'package:mobile_app_electrolink/features/worker_auth/domain/worker_auth_repository.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/domain/worker_leakage_audio.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/domain/worker_monitoring_repository.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/presentation/worker_alerts_section.dart';
import 'package:mobile_app_electrolink/features/worker_reports/domain/worker_report_repository.dart';
import 'package:mobile_app_electrolink/features/worker_shifts/domain/worker_shift_repository.dart';
import 'package:mobile_app_electrolink/main.dart';

void main() {
  testWidgets('Worker can register a handover and return to alerts', (
    tester,
  ) async {
    final shifts = _Shifts();
    await tester.pumpWidget(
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

    await tester.tap(find.text('Volver a alertas'));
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
    await tester.pumpWidget(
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

    await tester.tap(find.byTooltip('Cerrar sesión'));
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
    await tester.pumpWidget(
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
      expect(first.data, contains('Primera detección 30/11/2026 12:09:18'));
      expect(first.data, contains('Última detección 30/11/2026 12:10:15'));
      expect(find.textContaining('5 detecciones adicionales'), findsOneWidget);
    },
  );

  testWidgets(
    'Worker signs in, sees the assigned store and restores the session',
    (tester) async {
      final auth = _Auth();
      final monitoring = _Monitoring();
      final app = ElectroLinkApp(
        auth: auth,
        monitoring: monitoring,
        reports: _Reports(),
        shifts: _shifts,
      );
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();

      expect(find.text('DNI'), findsOneWidget);
      expect(find.text('PIN'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), '01234567');
      await tester.enterText(find.byType(TextFormField).at(1), '0527');
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pumpAndSettle();

      expect(auth.input, ('01234567', '0527'));
      expect(monitoring.storeId, 'store-worker');
      expect(find.text('Local Demo'), findsOneWidget);
      expect(find.text('Fuga eléctrica crítica'), findsOneWidget);
      expect(find.text('Freidora 1'), findsWidgets);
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
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(find.text('Local Demo'), findsOneWidget);
      expect(auth.signIns, 1);

      await tester.tap(find.byTooltip('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(auth.session, isNull);
    },
  );

  testWidgets('An alert request failure is distinct from an empty list', (
    tester,
  ) async {
    final auth = _Auth()..session = _worker;
    final monitoring = _Monitoring()..failAlerts = true;
    await tester.pumpWidget(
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
    await tester.pumpWidget(
      ElectroLinkApp(
        auth: _Auth()..session = _worker,
        monitoring: monitor,
        reports: reports,
        shifts: _shifts,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Equipos'));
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
    await tester.pumpWidget(
      ElectroLinkApp(
        auth: _Auth()..session = _worker,
        monitoring: _Monitoring()..emptyAlerts = true,
        reports: reports,
        shifts: _shifts,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reportar'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 1 de 3'), findsOneWidget);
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
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Iniciar sesión'),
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
      expect(find.text('No toques a la persona'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('2. Pide ayuda'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(emergencyButton, findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      auth.session = _worker;
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(find.text('Fuga eléctrica crítica'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.cleaning_services_outlined));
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
      await tester.tap(find.byIcon(Icons.inventory_2_outlined));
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
      await tester.ensureVisible(observation);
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

  @override
  Future<String?> pendingNotes() async => notes;

  @override
  Future<ShiftHandoverReceipt> submit(String notes) async {
    this.notes = notes;
    return (
      id: 'handover-test',
      shiftDate: '2026-11-30',
      criticalAlerts: 0,
      otherAlerts: 0,
      managerNotified: false,
    );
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

class _Auth implements WorkerAuthRepository {
  WorkerSession? session;
  (String, String)? input;
  int signIns = 0;

  @override
  Future<WorkerSession?> restore() async => session;

  @override
  Future<WorkerSession> signIn(String dni, String pin) async {
    input = (dni, pin);
    signIns++;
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
    return const ActiveWorkerAlerts(
      hasCriticalLeakage: true,
      items: [
        WorkerAlert(
          equipmentId: 'equipment-1',
          kind: AlertKind.leakage,
          isCritical: true,
        ),
      ],
    );
  }
}

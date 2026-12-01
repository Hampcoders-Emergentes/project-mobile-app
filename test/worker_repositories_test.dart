import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app_electrolink/core/domain/app_failure.dart';
import 'package:mobile_app_electrolink/features/worker_auth/data/http_worker_auth_repository.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/data/http_worker_monitoring_repository.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/domain/worker_monitoring_repository.dart';
import 'package:mobile_app_electrolink/features/worker_reports/data/http_worker_report_repository.dart';
import 'package:mobile_app_electrolink/features/worker_reports/domain/worker_report_repository.dart';
import 'package:mobile_app_electrolink/features/worker_shifts/data/http_worker_shift_repository.dart';

import 'support/http_stub.dart';

void main() {
  const storage = FlutterSecureStorage();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'An interrupted shift handover reuses its payload and key after reopening',
    () async {
      final sent = <({String? key, Map<String, Object?> body})>[];
      final options = RequestOptions(
        path: '/api/v1/workers/me/shift-handovers',
      );
      HttpWorkerShiftRepository repository(String worker) =>
          HttpWorkerShiftRepository(
            (path, body, {headers}) async {
              expect(path, options.path);
              sent.add((key: headers?['Idempotency-Key'], body: body));
              if (sent.length == 1) {
                throw DioException(
                  requestOptions: options,
                  type: DioExceptionType.receiveTimeout,
                );
              }
              return Response<Object?>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'id': 'handover-first',
                  'storeId': 'store-1',
                  'shiftDate': body['shiftDate'],
                  'activeCriticalAlerts': 2,
                  'activeNonCriticalAlerts': 1,
                  'managerNotified': true,
                },
              );
            },
            storage,
            environment: 'https://example.test',
            workerId: worker,
            storeId: 'store-1',
          );

      await expectLater(
        repository('worker-1').submit(' Revisar la freidora '),
        throwsA(
          isA<AppFailure>().having(
            (failure) => failure.kind,
            'kind',
            FailureKind.unconfirmed,
          ),
        ),
      );
      final reopened = repository('worker-1');
      expect(await reopened.pendingNotes(), 'Revisar la freidora');
      expect(await repository('worker-2').pendingNotes(), isNull);

      final receipt = await reopened.submit('Notas para otro cierre');
      expect(receipt.id, 'handover-first');
      expect(receipt.criticalAlerts, 2);
      expect(receipt.managerNotified, isTrue);
      expect(sent.first.key, isNotEmpty);
      expect(sent.last.key, sent.first.key);
      expect(sent.last.body, sent.first.body);
      expect(await reopened.pendingNotes(), 'Revisar la freidora');

      await reopened.acknowledgeReceipt();
      expect(await reopened.pendingNotes(), isNull);
    },
  );

  test(
    'Worker report uses the chosen equipment and the server receipt',
    () async {
      final reports = HttpWorkerReportRepository((path, body) async {
        expect(path, '/api/v1/workers/me/anomaly-reports');
        expect(body, {
          'areaId': 'area-1',
          'equipmentId': 'equipment-1',
          'category': 'SPARKS',
          'description': 'Se vieron chispas.',
        });
        return Response<Object?>(
          requestOptions: RequestOptions(path: path),
          statusCode: 200,
          data: {
            'attachedToExistingIncident': true,
            'alert': {'severity': 'CRITICAL'},
          },
        );
      });
      final receipt = await reports.submit(
        areaId: 'area-1',
        equipmentId: 'equipment-1',
        category: ReportCategory.sparks,
        description: 'Se vieron chispas.',
      );
      expect(receipt, (attachedToIncident: true, isCritical: true));
    },
  );

  test(
    'Worker credentials restore securely and concurrent 401s rotate tokens once',
    () async {
      final token = testToken(userId: 'us-worker');
      final renewed = testToken(
        userId: 'us-worker',
        expires: tokenExpiry(hours: 2),
      );
      var rotations = 0;
      final http = Dio(BaseOptions(baseUrl: 'https://example.test'));
      addTearDown(http.close);
      http.httpClientAdapter = HttpStub((request) async {
        switch (request.path) {
          case '/api/v1/auth/worker/sign-in':
            expect(request.data, {'dni': '01234567', 'pin': '0527'});
            return jsonResponse({
              'userId': 'us-worker',
              'fullName': 'Trabajador Demo',
              'storeId': 'store-1',
              'role': 'WORKER',
              'token': token,
              'refreshToken': 'first-refresh',
            });
          case '/api/v1/auth/refresh':
            rotations++;
            expect(request.data, {'refreshToken': 'first-refresh'});
            return jsonResponse({
              'userId': 'us-worker',
              'token': renewed,
              'refreshToken': 'rotated-refresh',
            });
          case '/api/v1/workers/me/areas':
          case '/api/v1/workers/me/alerts/active':
            return request.headers['Authorization'] == 'Bearer $renewed'
                ? jsonResponse({'storeId': 'store-1'})
                : jsonResponse({}, 401);
          default:
            fail('Unexpected path: ${request.path}');
        }
      });

      final auth = HttpWorkerAuthRepository(http, storage);
      await auth.signIn('01234567', '0527');

      final saved = jsonDecode((await storage.readAll()).values.single) as Map;
      expect(saved, isNot(contains('pin')));
      expect(saved['refreshToken'], 'first-refresh');

      final restored = HttpWorkerAuthRepository(http, storage);
      expect((await restored.restore())?.storeId, 'store-1');
      final hubToken = restored.bindAccessToken();
      expect(await hubToken(), token);
      final responses = await Future.wait([
        restored.authorizedGet('/api/v1/workers/me/areas'),
        restored.authorizedGet('/api/v1/workers/me/alerts/active'),
      ]);

      expect(responses.map((response) => response.statusCode), [200, 200]);
      expect(rotations, 1);
      expect(await hubToken(), renewed);
      expect(
        (await storage.readAll()).values.single,
        contains('rotated-refresh'),
      );
      await restored.signOut();
      expect(await storage.readAll(), isEmpty);
      await restored.signIn('01234567', '0527');
      await expectLater(hubToken(), throwsA(isA<AppFailure>()));
    },
  );

  test('Worker lockout exposes the time reported by the API', () async {
    final http = Dio(BaseOptions(baseUrl: 'https://example.test'));
    addTearDown(http.close);
    http.httpClientAdapter = HttpStub(
      (_) async =>
          jsonResponse({'lockedUntilUtc': '2026-11-30T18:15:00Z'}, 423),
    );

    final auth = HttpWorkerAuthRepository(http, storage);
    await expectLater(
      auth.signIn('01234567', '0527'),
      throwsA(
        isA<AppFailure>()
            .having(
              (failure) => failure.kind,
              'kind',
              FailureKind.accountLocked,
            )
            .having(
              (failure) => failure.lockedUntil,
              'lockedUntil',
              DateTime.utc(2026, 11, 30, 18, 15),
            ),
      ),
    );
    expect(await storage.readAll(), isEmpty);
  });

  test(
    'A refresh with an ambiguous result must not replay the old token',
    () async {
      await storage.write(
        key: 'worker_session_v1',
        value: jsonEncode({
          'userId': 'us-worker',
          'fullName': 'Trabajador Demo',
          'storeId': 'store-1',
          'role': 'WORKER',
          'token': testToken(
            userId: 'us-worker',
            expires: tokenExpiry(hours: -1),
          ),
          'refreshToken': 'first-refresh',
        }),
      );
      final http = Dio(BaseOptions(baseUrl: 'https://example.test'));
      addTearDown(http.close);
      http.httpClientAdapter = HttpStub((request) async {
        expect(request.path, '/api/v1/auth/refresh');
        return jsonResponse({}, 502);
      });

      final auth = HttpWorkerAuthRepository(http, storage);
      await expectLater(
        auth.restore(),
        throwsA(
          isA<AppFailure>().having(
            (failure) => failure.kind,
            'kind',
            FailureKind.sessionExpired,
          ),
        ),
      );
      expect(await auth.restore(), isNull);
      expect(await storage.readAll(), isEmpty);
    },
  );

  test(
    'Monitoring maps the worker alert and rejects a different store',
    () async {
      final monitoring = HttpWorkerMonitoringRepository(
        (path) async {
          expect(path, '/api/v1/workers/me/alerts/active');
          return Response<Object?>(
            requestOptions: RequestOptions(path: path),
            data: {
              'storeId': 'store-1',
              'hasCriticalLeakage': true,
              'items': [
                {
                  'id': 'alert-leakage',
                  'equipmentId': 'equipment-1',
                  'anomalyType': 'CURRENT_LEAKAGE',
                  'severity': 'CRITICAL',
                  'isCriticalLeakage': true,
                  'source': 'TELEMETRY',
                  'status': 'OPEN',
                  'capturedAtUtc': '2026-11-30T17:15:28Z',
                  'lastDetectedAtUtc': '2026-11-30T17:16:08Z',
                  'repeatCount': 5,
                },
                {
                  'equipmentId': 'equipment-1',
                  'anomalyType': 'OVERVOLTAGE',
                  'severity': 'NON_CRITICAL',
                  'isCriticalLeakage': false,
                },
              ],
            },
          );
        },
        authorizedPost: (path) async {
          expect(path, '/api/v1/workers/me/alerts/alert-leakage/acknowledge');
          return Response<Object?>(
            requestOptions: RequestOptions(path: path),
            statusCode: 200,
          );
        },
      );
      expect(await monitoring.acknowledgeAlert('alert-leakage'), isTrue);

      final alerts = await monitoring.loadActiveAlerts('store-1');
      expect(alerts.hasCriticalLeakage, isTrue);
      final leakage = alerts.items.first;
      expect(leakage.id, 'alert-leakage');
      expect(leakage.kind, AlertKind.leakage);
      expect(leakage.origin, AlertOrigin.sensor);
      expect(leakage.status, AlertStatus.open);
      expect(leakage.capturedAt, DateTime.utc(2026, 11, 30, 17, 15, 28));
      expect(leakage.lastDetectedAt, DateTime.utc(2026, 11, 30, 17, 16, 8));
      expect(leakage.repeatCount, 5);
      expect(alerts.items.last.kind, AlertKind.overvoltage);
      expect(alerts.items.last.lastDetectedAt, isNull);
      await expectLater(
        monitoring.loadActiveAlerts('store-2'),
        throwsA(isA<AppFailure>()),
      );
    },
  );
}

int tokenExpiry({required int hours}) =>
    DateTime.now().add(Duration(hours: hours)).millisecondsSinceEpoch ~/ 1000;

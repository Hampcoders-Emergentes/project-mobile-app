import 'package:dio/dio.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/network/api_payload.dart';
import '../domain/worker_monitoring_repository.dart';
import 'worker_alert_payload.dart';

final class HttpWorkerMonitoringRepository
    implements WorkerMonitoringRepository {
  const HttpWorkerMonitoringRepository(
    this._authorizedGet, {
    Stream<WorkerAlertsEvent> Function()? alertChanges,
  }) : _alertChanges = alertChanges;

  final Future<Response<Object?>> Function(String path) _authorizedGet;
  final Stream<WorkerAlertsEvent> Function()? _alertChanges;

  @override
  Stream<WorkerAlertsEvent>? watchAlertChanges() => _alertChanges?.call();

  @override
  Future<StoreLayout> loadLayout(String storeId) => _read(
    storeId,
    'areas',
    (payload) => StoreLayout(
      name: apiText(payload, 'storeName'),
      areas: apiList(
        payload,
        'areas',
        (area) => StoreArea(
          id: apiText(area, 'areaId'),
          name: apiText(area, 'name'),
          equipment: apiList(
            area,
            'equipment',
            (item) => StoreEquipment(
              id: apiText(item, 'equipmentId'),
              name: apiText(item, 'name'),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Future<ActiveWorkerAlerts> loadActiveAlerts(String storeId) =>
      _read(storeId, 'alerts/active', activeWorkerAlertsFromJson);

  Future<T> _read<T>(
    String storeId,
    String path,
    T Function(ApiObject) parse,
  ) async {
    try {
      final result = await _authorizedGet('/api/v1/workers/me/$path');
      final payload = apiObject(result.data);
      if (apiText(payload, 'storeId') != storeId) {
        throw const FormatException('Response belongs to a different store');
      }
      return parse(payload);
    } on DioException catch (error) {
      throw AppFailure(switch (error.response?.statusCode) {
        401 => FailureKind.sessionExpired,
        403 => FailureKind.accountInactive,
        429 => FailureKind.rateLimited,
        null => FailureKind.connection,
        _ => FailureKind.unavailable,
      });
    } on FormatException {
      throw const AppFailure(FailureKind.unavailable);
    }
  }
}

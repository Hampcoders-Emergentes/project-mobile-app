import 'package:dio/dio.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/network/api_payload.dart';
import '../domain/worker_monitoring_repository.dart';
import 'worker_alert_payload.dart';

final class HttpWorkerMonitoringRepository
    implements WorkerMonitoringRepository {
  const HttpWorkerMonitoringRepository(
    this._authorizedGet, {
    required Future<Response<Object?>> Function(String path) authorizedPost,
    Stream<WorkerAlertsEvent> Function()? alertChanges,
  }) : _authorizedPost = authorizedPost,
       _alertChanges = alertChanges;

  final Future<Response<Object?>> Function(String path) _authorizedGet;
  final Future<Response<Object?>> Function(String path) _authorizedPost;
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

  @override
  Future<bool> acknowledgeAlert(String alertId) async {
    try {
      await _authorizedPost(
        '/api/v1/workers/me/alerts/${Uri.encodeComponent(alertId)}/acknowledge',
      );
      return true;
    } on DioException catch (error) {
      if (error.response?.statusCode case 404 || 409) return false;
      throw _failure(error);
    }
  }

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
      throw _failure(error);
    } on FormatException {
      throw const AppFailure(FailureKind.unavailable);
    }
  }

  AppFailure _failure(DioException error) =>
      AppFailure(switch (error.response?.statusCode) {
        401 => FailureKind.sessionExpired,
        403 => FailureKind.accountInactive,
        429 => FailureKind.rateLimited,
        null => FailureKind.connection,
        _ => FailureKind.unavailable,
      });
}

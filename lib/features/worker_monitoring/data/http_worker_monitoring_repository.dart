import 'package:dio/dio.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/network/api_payload.dart';
import '../../telemetry/telemetry_data.dart';
import '../domain/worker_monitoring_repository.dart';
import '../domain/worker_telemetry_repository.dart';
import 'worker_alert_payload.dart';

final class HttpWorkerMonitoringRepository
    implements WorkerMonitoringRepository, WorkerTelemetryRepository {
  const HttpWorkerMonitoringRepository(
    this._authorizedGet, {
    required Future<Response<Object?>> Function(String path) authorizedPost,
    required Future<Response<Object?>> Function(String path) authorizedDelete,
    Stream<WorkerAlertsEvent> Function()? alertChanges,
  }) : _authorizedPost = authorizedPost,
       _authorizedDelete = authorizedDelete,
       _alertChanges = alertChanges;

  final Future<Response<Object?>> Function(String path) _authorizedGet;
  final Future<Response<Object?>> Function(String path) _authorizedPost;
  final Future<Response<Object?>> Function(String path) _authorizedDelete;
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
  Future<List<MonitoredEquipment>> loadMonitoredEquipment(String storeId) =>
      _read(
        storeId,
        'equipment',
        (payload) => apiList(payload, 'items', MonitoredEquipment.fromJson),
      );

  @override
  Future<EquipmentTelemetry> loadEquipmentTelemetry(String equipmentId) async {
    try {
      final response = await _authorizedGet(
        '/api/v1/workers/me/equipment/${Uri.encodeComponent(equipmentId)}/risk-level',
      );
      final data = EquipmentTelemetry.fromJson(apiObject(response.data));
      if (data.equipment.id != equipmentId) {
        throw const FormatException(
          'Response belongs to a different equipment',
        );
      }
      return data;
    } on DioException catch (error) {
      throw _failure(error);
    } on FormatException {
      throw const AppFailure(FailureKind.unavailable);
    }
  }

  @override
  Future<ActiveWorkerAlerts> loadActiveAlerts(String storeId) =>
      _read(storeId, 'alerts/active', activeWorkerAlertsFromJson);

  @override
  Future<WorkerAlertHistoryPage> loadAlertHistory(
    WorkerAlertHistoryFilter filter, {
    int page = 1,
  }) async {
    final path = Uri(
      path: '/api/v1/workers/me/alerts',
      queryParameters: {
        'archived': filter.queryValue,
        'page': '$page',
        'pageSize': '20',
      },
    );
    try {
      final response = await _authorizedGet(path.toString());
      return workerAlertHistoryPageFromJson(apiObject(response.data));
    } on DioException catch (error) {
      throw _failure(error);
    } on FormatException {
      throw const AppFailure(FailureKind.unavailable);
    }
  }

  @override
  Future<WorkerAlertArchiveOutcome> archiveAlert(String alertId) =>
      _changeArchive(alertId, _authorizedPost);

  @override
  Future<WorkerAlertArchiveOutcome> restoreAlert(String alertId) =>
      _changeArchive(alertId, _authorizedDelete);

  Future<WorkerAlertArchiveOutcome> _changeArchive(
    String alertId,
    Future<Response<Object?>> Function(String) send,
  ) async {
    try {
      final response = await send(
        '/api/v1/workers/me/alerts/${Uri.encodeComponent(alertId)}/archive',
      );
      if (response.statusCode != 200) {
        throw const AppFailure(FailureKind.unavailable);
      }
      return WorkerAlertArchiveOutcome.updated;
    } on DioException catch (error) {
      return switch (error.response?.statusCode) {
        404 => WorkerAlertArchiveOutcome.missing,
        409 => WorkerAlertArchiveOutcome.notResolved,
        _ => throw _failure(error),
      };
    }
  }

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

import 'package:dio/dio.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/network/api_payload.dart';
import '../domain/worker_report_repository.dart';

final class HttpWorkerReportRepository implements WorkerReportRepository {
  const HttpWorkerReportRepository(this._post);

  final Future<Response<Object?>> Function(
    String path,
    Map<String, Object?> body,
  )
  _post;

  @override
  Future<ReportReceipt> submit({
    required String areaId,
    required String equipmentId,
    required ReportCategory category,
    required String description,
  }) async {
    try {
      final response = await _post('/api/v1/workers/me/anomaly-reports', {
        'areaId': areaId,
        'equipmentId': equipmentId,
        'category': switch (category) {
          ReportCategory.noise => 'ABNORMAL_NOISE',
          ReportCategory.sparks => 'SPARKS',
          ReportCategory.burningSmell => 'BURNING_SMELL',
          ReportCategory.overheating => 'OVERHEATING',
          ReportCategory.flickering => 'FLICKERING_LIGHTS',
          ReportCategory.smoke => 'SMOKE',
          ReportCategory.other => 'OTHER',
        },
        'description': description,
      });
      final payload = apiObject(response.data);
      final attached = payload['attachedToExistingIncident'];
      final severity = apiText(apiObject(payload['alert']), 'severity');
      if (attached is! bool) {
        throw const FormatException('Invalid report receipt');
      }
      return (attachedToIncident: attached, isCritical: severity == 'CRITICAL');
    } on DioException catch (error) {
      throw AppFailure(switch (error.response?.statusCode) {
        401 => FailureKind.sessionExpired,
        403 => FailureKind.accountInactive,
        429 => FailureKind.rateLimited,
        404 => FailureKind.unavailable,
        400 => FailureKind.invalidInput,
        _ => FailureKind.unconfirmed,
      });
    } on FormatException {
      throw const AppFailure(FailureKind.unconfirmed);
    }
  }
}

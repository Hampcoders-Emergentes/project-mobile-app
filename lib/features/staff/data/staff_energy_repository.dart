import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../domain/staff_energy.dart';
import '../domain/staff_models.dart';
import 'staff_repository.dart';

final class StaffEnergyRepository {
  StaffEnergyRepository(StaffRepository repository, StaffStore store)
    : _dio = repository.api.dio,
      _store = repository.storePath(store.id);

  final Dio _dio;
  final String _store;

  Future<Json> _read(String path, {Json? query}) async {
    final result = await _dio.get<Json>(
      '$_store/$path',
      queryParameters: query,
    );
    return result.data ?? (throw const FormatException('Empty response'));
  }

  Future<StaffEnergyUsage> usage(
    StaffEnergyPeriod period,
    StaffEnergyRange range,
  ) async => StaffEnergyUsage.fromJson(
    await _read(
      'analytics/consumption',
      query: {..._dates(range), 'granularity': period.granularity},
    ),
    period,
    range.from,
  );

  Future<StaffEnergyProjection> projection() async =>
      StaffEnergyProjection.fromJson(await _read('analytics/cost-projection'));

  Future<double?> change(StaffEnergyRange range) async {
    if (range.to.difference(range.from) !=
        range.previousTo.difference(range.previousFrom)) {
      return null;
    }
    final json = await _read(
      'analytics/comparison',
      query: {
        'period1From': range.previousFrom.toIso8601String(),
        'period1To': range.previousTo.toIso8601String(),
        'period2From': range.from.toIso8601String(),
        'period2To': range.to.toIso8601String(),
      },
    );
    final change = json['kwhChangePercent'];
    return json['dataQuality'] == 'SUFFICIENT' &&
            change is num &&
            change.isFinite
        ? change.toDouble()
        : null;
  }

  Future<({double? coverage, List<Json> expirations})> certificates() async {
    final results = await Future.wait([
      _read('compliance/score'),
      _read('compliance/expirations'),
    ]);
    final component = jsonItems(
      results[0]['components'],
    ).where((item) => item['name'] == 'MAINTENANCE_CERTIFICATES').firstOrNull;
    return (
      coverage: (component?['score'] as num?)?.toDouble(),
      expirations: jsonItems(results[1]['items']),
    );
  }

  Future<({List<Json> predictions, bool insufficient})> preventive() async {
    final result = await _read('maintenance/predictions');
    return (
      predictions: jsonItems(result['predictions']),
      insufficient: result['dataQuality'] == 'INSUFFICIENT_DATA',
    );
  }

  Future<List<Json>> checklists() async => jsonItems(
    (await _read(
      'compliance/checklists',
      query: {'page': 1, 'pageSize': 12},
    ))['items'],
  );

  Future<List<Json>> checklistTemplate() async =>
      jsonItems((await _read('compliance/checklists/template'))['items']);

  Future<Json?> checklistForWeek(String weekOf, String inspectorId) async {
    var page = 1;
    while (true) {
      final data = await _read(
        'compliance/checklists',
        query: {
          'fromWeek': weekOf,
          'toWeek': weekOf,
          'page': page,
          'pageSize': 100,
        },
      );
      final matches = jsonItems(
        data['items'],
      ).where((item) => item['inspectorStaffId'] == inspectorId);
      final record =
          matches.where((item) => item['status'] == 'SUBMITTED').firstOrNull ??
          matches.firstOrNull;
      if (record != null || data['hasMore'] != true) return record;
      page++;
    }
  }

  Future<Json> saveChecklist(Json body, String idempotencyKey) async {
    final response = await _dio.post<Json>(
      '$_store/compliance/checklists',
      data: body,
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return response.data ?? (throw const FormatException('Missing checklist'));
  }

  Future<void> registerComplianceSignature({
    required String signerName,
    required String signerTitle,
    required String imageBase64,
  }) async {
    final response = await _dio.post<Json>(
      '$_store/compliance/signature',
      data: {
        'signerName': signerName,
        'signerTitle': signerTitle,
        'imageBase64': imageBase64,
      },
    );
    if (response.statusCode != 201 || response.data?['id'] is! String) {
      throw const FormatException('Signature not confirmed');
    }
  }

  Future<Uint8List> report(StaffEnergyRange range, String format) async {
    final generated = await _dio.post<Json>(
      '$_store/analytics/reports',
      data: {..._dates(range), 'format': format},
    );
    final id = generated.data?['reportId'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('Missing report');
    }
    final file = await _dio.get<List<int>>(
      '$_store/analytics/reports/${Uri.encodeComponent(id)}/download',
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = file.data;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('Empty report');
    }
    return Uint8List.fromList(bytes);
  }

  static Json _dates(StaffEnergyRange range) => {
    'from': range.from.toIso8601String(),
    'to': range.to.toIso8601String(),
  };
}

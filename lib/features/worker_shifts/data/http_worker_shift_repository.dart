import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/network/api_payload.dart';
import '../domain/worker_shift_repository.dart';

final class HttpWorkerShiftRepository implements WorkerShiftRepository {
  HttpWorkerShiftRepository(
    this._post,
    this._storage, {
    required Future<Response<Object?>> Function(String path) get,
    required String environment,
    required String workerId,
    required String storeId,
  }) : _get = get,
       _storeId = storeId,
       _key = [
         'worker_shift_pending_v1',
         Uri.encodeComponent(environment),
         Uri.encodeComponent(storeId),
         Uri.encodeComponent(workerId),
       ].join(':');

  final Future<Response<Object?>> Function(
    String path,
    Map<String, Object?> body, {
    Map<String, String>? headers,
  })
  _post;
  static const _path = '/api/v1/workers/me/shift-handovers';

  final Future<Response<Object?>> Function(String path) _get;
  final FlutterSecureStorage _storage;
  final String _storeId;
  final String _key;
  Future<ShiftHandoverReceipt>? _submitting;
  ShiftHandoverReceipt? _receipt;
  int _draftRevision = 0;

  @override
  Future<WorkerShiftPage> loadHistory({int page = 1, int pageSize = 20}) async {
    final uri = Uri(
      path: _path,
      queryParameters: {'page': '$page', 'pageSize': '$pageSize'},
    );
    try {
      final response = await _get(uri.toString());
      final payload = apiObject(response.data);
      final actualPage = _count(payload, 'page');
      final totalPages = _count(payload, 'totalPages');
      if (actualPage < 1) throw const FormatException('Invalid handover page');
      return (
        items: apiList(payload, 'items', _parseReceipt),
        nextPage: actualPage == page && actualPage < totalPages
            ? page + 1
            : null,
      );
    } on DioException catch (error) {
      throw _failure(error, writing: false);
    } on FormatException {
      throw const AppFailure(FailureKind.unavailable);
    }
  }

  @override
  Future<String?> pendingNotes() async {
    final draft = await _readPending();
    return draft == null ? null : draft['notes'] as String;
  }

  @override
  Future<ShiftHandoverReceipt> submit(String notes) {
    if (_receipt case final receipt?) return Future.value(receipt);
    return _submitting ??= _submit(
      notes,
    ).whenComplete(() => _submitting = null);
  }

  Future<ShiftHandoverReceipt> _submit(String notes) async {
    final draft = await _readPending() ?? await _savePending(notes.trim());
    return _send(draft);
  }

  @override
  Future<ShiftHandoverReceipt?> retryPending() async {
    if (_submitting != null || _receipt != null) return null;
    final revision = _draftRevision;
    final draft = await _readPending();
    if (draft == null ||
        revision != _draftRevision ||
        _submitting != null ||
        _receipt != null) {
      return null;
    }
    return _submitting = _send(draft).whenComplete(() => _submitting = null);
  }

  Future<ShiftHandoverReceipt> _send(ApiObject draft) async {
    try {
      final response = await _post(
        _path,
        {'notes': draft['notes'], 'shiftDate': draft['shiftDate']},
        headers: {'Idempotency-Key': apiText(draft, 'idempotencyKey')},
      );
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw const FormatException('Unexpected handover status');
      }
      return _receipt = _parseReceipt(apiObject(response.data));
    } on DioException catch (error) {
      throw _failure(error, writing: true);
    } on FormatException {
      throw const AppFailure(FailureKind.unconfirmed);
    }
  }

  ShiftHandoverReceipt _parseReceipt(ApiObject payload) {
    final notified = payload['managerNotified'];
    if (payload['storeId'] != _storeId || notified is! bool) {
      throw const FormatException('Unexpected handover receipt');
    }
    return ShiftHandoverReceipt(
      id: apiText(payload, 'id'),
      shiftDate: apiText(payload, 'shiftDate'),
      criticalAlerts: _count(payload, 'activeCriticalAlerts'),
      otherAlerts: _count(payload, 'activeNonCriticalAlerts'),
      managerNotified: notified,
      workerName: _optionalText(payload['workerName']),
      recordedAt: DateTime.tryParse(
        _optionalText(payload['recordedAtUtc']) ?? '',
      ),
      notes: _optionalText(payload['notes']),
      equipment: payload['equipment'] == null
          ? const []
          : apiList(
              payload,
              'equipment',
              (item) => ShiftEquipmentSnapshot(
                name: apiText(item, 'name'),
                areaName: _optionalText(item['areaName']),
                riskLevel: _optionalText(item['riskLevel']),
                operationalState: _optionalText(item['operationalState']),
              ),
            ),
    );
  }

  String? _optionalText(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  AppFailure _failure(DioException error, {required bool writing}) =>
      AppFailure(switch (error.response?.statusCode) {
        401 => FailureKind.sessionExpired,
        403 => FailureKind.accountInactive,
        400 => FailureKind.invalidInput,
        429 => FailureKind.rateLimited,
        404 || 422 => FailureKind.unavailable,
        null when !writing => FailureKind.connection,
        _ => writing ? FailureKind.unconfirmed : FailureKind.unavailable,
      });

  @override
  Future<void> acknowledgeReceipt() async {
    ++_draftRevision;
    await _inStorage(() => _storage.delete(key: _key));
    _receipt = null;
  }

  Future<ApiObject?> _readPending() => _inStorage(() async {
    final value = await _storage.read(key: _key);
    if (value == null) return null;
    final draft = apiObject(value);
    apiText(draft, 'idempotencyKey');
    apiText(draft, 'shiftDate');
    if (draft['notes'] is! String) throw const FormatException('Invalid notes');
    return draft;
  });

  Future<ApiObject> _savePending(String notes) async {
    if (notes.length > 2000) throw const AppFailure(FailureKind.invalidInput);

    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    final requestKey = [
      hex.substring(0, 8),
      hex.substring(8, 12),
      hex.substring(12, 16),
      hex.substring(16, 20),
      hex.substring(20),
    ].join('-');
    final draft = <String, Object?>{
      'notes': notes,
      'shiftDate': '${now.year}-$month-$day',
      'idempotencyKey': requestKey,
    };

    // Persist the exact request before the POST so a lost response can be retried.
    await _inStorage(() => _storage.write(key: _key, value: jsonEncode(draft)));
    return draft;
  }

  Future<T> _inStorage<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on Exception {
      throw const AppFailure(FailureKind.storage);
    }
  }

  int _count(ApiObject payload, String key) {
    final value = payload[key];
    if (value is int && value >= 0) return value;
    throw FormatException('Invalid count: $key');
  }
}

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
    required String environment,
    required String workerId,
    required String storeId,
  }) : _storeId = storeId,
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
  final FlutterSecureStorage _storage;
  final String _storeId;
  final String _key;
  Future<ShiftHandoverReceipt>? _submitting;

  @override
  Future<String?> pendingNotes() async {
    final draft = await _readPending();
    return draft == null ? null : draft['notes'] as String;
  }

  @override
  Future<ShiftHandoverReceipt> submit(String notes) =>
      _submitting ??= _submit(notes).whenComplete(() => _submitting = null);

  Future<ShiftHandoverReceipt> _submit(String notes) async {
    final draft = await _readPending() ?? await _savePending(notes.trim());

    try {
      final response = await _post(
        '/api/v1/workers/me/shift-handovers',
        {'notes': draft['notes'], 'shiftDate': draft['shiftDate']},
        headers: {'Idempotency-Key': apiText(draft, 'idempotencyKey')},
      );
      final payload = apiObject(response.data);
      final notified = payload['managerNotified'];
      if (payload['storeId'] != _storeId || notified is! bool) {
        throw const FormatException('Unexpected handover receipt');
      }
      return (
        id: apiText(payload, 'id'),
        shiftDate: apiText(payload, 'shiftDate'),
        criticalAlerts: _count(payload, 'activeCriticalAlerts'),
        otherAlerts: _count(payload, 'activeNonCriticalAlerts'),
        managerNotified: notified,
      );
    } on DioException catch (error) {
      throw AppFailure(switch (error.response?.statusCode) {
        401 => FailureKind.sessionExpired,
        403 => FailureKind.accountInactive,
        400 => FailureKind.invalidInput,
        429 => FailureKind.rateLimited,
        404 || 422 => FailureKind.unavailable,
        _ => FailureKind.unconfirmed,
      });
    } on FormatException {
      throw const AppFailure(FailureKind.unconfirmed);
    }
  }

  @override
  Future<void> acknowledgeReceipt() =>
      _inStorage(() => _storage.delete(key: _key));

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
    final requestKey = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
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

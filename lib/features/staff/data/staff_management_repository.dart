import 'package:dio/dio.dart';

import '../domain/staff_models.dart';
import 'staff_repository.dart';

typedef StaffManagedDevice = ({
  String id,
  String serial,
  String? firmware,
  String status,
  String connection,
  DateTime? lastSeen,
  DateTime? registeredAt,
});

typedef StaffDutyShift = ({
  String id,
  String name,
  String workerCode,
  String role,
  DateTime startsAt,
  DateTime endsAt,
});

typedef StaffDutyRoster = ({
  List<StaffDutyShift> shifts,
  String? accountableId,
});

typedef StaffStoreInvite = ({
  String code,
  String? qrPayload,
  DateTime expiresAt,
  bool active,
});

typedef StaffAuditPage = ({List<Json> items, bool hasMore});

final class StaffManagementRepository {
  StaffManagementRepository(StaffRepository repository, StaffStore store)
    : _dio = repository.api.dio,
      _store = repository.storePath(store.id),
      _storeId = store.id;

  final Dio _dio;
  final String _store;
  final String _storeId;

  Future<Json> _read(String path, {Json? query}) async {
    final result = await _dio.get<Json>(
      '$_store/$path',
      queryParameters: query,
    );
    return result.data ?? (throw const FormatException('Empty response'));
  }

  Future<List<StaffManagedDevice>> devices() async {
    final response = await _dio.get<List<dynamic>>('$_store/devices');
    return jsonItems(response.data).map(_device).toList();
  }

  Future<StaffManagedDevice> device(String id) async {
    final device = _device(await _read('devices/${Uri.encodeComponent(id)}'));
    if (device.id != id) throw const FormatException('Unexpected device');
    return device;
  }

  StaffManagedDevice _device(Json json) {
    if (json['storeId'] != _storeId) {
      throw const FormatException('Unexpected store');
    }
    return (
      id: json['id'] as String,
      serial: json['serialNumber'] as String,
      firmware: json['firmwareVersion'] as String?,
      status: json['status'] as String,
      connection: json['connectionState'] as String,
      lastSeen: _date(json['lastSeenAtUtc']),
      registeredAt: _date(json['registeredAtUtc']),
    );
  }

  Future<StaffDutyRoster> onDuty() async {
    final data = await _read('shifts/on-duty');
    final accountable = data['accountable'] as Map?;
    return (
      accountableId: accountable?['id'] as String?,
      shifts: [
        for (final shift in jsonItems(data['onDuty']))
          (
            id: shift['id'] as String,
            name: shift['workerName'] as String,
            workerCode: shift['workerCode'] as String,
            role: shift['role'] as String,
            startsAt: DateTime.parse(shift['startsAtUtc'] as String),
            endsAt: DateTime.parse(shift['endsAtUtc'] as String),
          ),
      ],
    );
  }

  Future<StaffStoreInvite> invite() async {
    final result = await _read('worker-invite');
    if (result['storeId'] != _storeId) {
      throw const FormatException('Unexpected store');
    }
    return (
      code: result['inviteCode'] as String,
      qrPayload: result['qrPayload'] as String?,
      expiresAt: DateTime.parse(result['expiresAtUtc'] as String),
      active: result['isActive'] == true,
    );
  }

  Future<StaffAuditPage> audit(int page) async {
    final result = await _read(
      'audit-logs',
      query: {'page': page, 'pageSize': 20},
    );
    final data = jsonItems(result['items']);
    final totalPages = result['totalPages'];
    return (
      items: data,
      hasMore:
          data.isNotEmpty &&
          (result['hasMore'] == true ||
              (totalPages is int && page < totalPages)),
    );
  }
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

import 'dart:convert';

import '../../../core/network/api_payload.dart';
import '../domain/worker_auth_repository.dart';

final class WorkerCredentials {
  factory WorkerCredentials(WorkerSession worker, ApiObject payload) {
    final token = apiText(payload, 'token');
    return WorkerCredentials._(
      worker,
      token,
      apiText(payload, 'refreshToken'),
      _tokenExpiry(token),
    );
  }

  const WorkerCredentials._(
    this.worker,
    this.token,
    this.refreshToken,
    this.expiresAt,
  );

  factory WorkerCredentials.fromSignIn(ApiObject payload) {
    final role = payload['role'];
    if (role is! String || role.toUpperCase() != 'WORKER') {
      throw const FormatException('Expected a worker session');
    }
    return WorkerCredentials(
      WorkerSession(
        userId: apiText(payload, 'userId'),
        fullName: apiText(payload, 'fullName'),
        storeId: apiText(payload, 'storeId'),
      ),
      payload,
    );
  }

  final WorkerSession worker;
  final String token;
  final String refreshToken;

  // The access token is decoded only for scheduling. The API authorizes requests.
  final DateTime expiresAt;

  String encode() => jsonEncode({
    'role': 'WORKER',
    'userId': worker.userId,
    'fullName': worker.fullName,
    'storeId': worker.storeId,
    'token': token,
    'refreshToken': refreshToken,
  });

  static DateTime _tokenExpiry(String token) {
    final parts = token.split('.');
    if (parts.length != 3) throw const FormatException('Invalid access token');
    final claims = apiObject(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    final seconds = claims['exp'];
    if (seconds is! int) throw const FormatException('Missing token expiry');
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }
}

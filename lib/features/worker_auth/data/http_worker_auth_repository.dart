import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/network/api_payload.dart';
import '../domain/worker_auth_repository.dart';
import 'worker_credentials.dart';

final class HttpWorkerAuthRepository implements WorkerAuthRepository {
  HttpWorkerAuthRepository(this._http, this._storage);

  static const _storageKey = 'worker_session_v1';
  static const _authPath = '/api/v1/auth';

  final Dio _http;
  final FlutterSecureStorage _storage;
  WorkerCredentials? _credentials;
  Future<void> _pending = Future.value();

  @override
  Future<WorkerSession?> restore() => _serialize(() async {
    final saved = await _withStorage(() => _storage.read(key: _storageKey));
    if (saved == null) return null;

    late final WorkerCredentials credentials;
    try {
      credentials = WorkerCredentials.fromSignIn(apiObject(saved));
    } on FormatException {
      await _clear();
      return null;
    }

    _credentials = credentials;
    await _validCredentials(credentials.worker);
    return credentials.worker;
  });

  @override
  Future<WorkerSession> signIn(String dni, String pin) => _serialize(() async {
    try {
      final response = await _http.post<Object?>(
        '$_authPath/worker/sign-in',
        data: {'dni': dni, 'pin': pin},
      );
      final credentials = WorkerCredentials.fromSignIn(
        apiObject(response.data),
      );
      if (!credentials.expiresAt.isAfter(DateTime.now().toUtc())) {
        throw const AppFailure(FailureKind.sessionExpired);
      }

      await _save(credentials);
      _credentials = credentials;
      return credentials.worker;
    } on DioException catch (error) {
      throw _authFailure(error, signingIn: true);
    }
  });

  @override
  Future<void> signOut() => _serialize(_clear);

  /// Binds reconnections to this login, even if another worker signs in later.
  Future<String> Function() bindAccessToken() {
    final worker = _credentials?.worker;
    return () async {
      if (worker == null) throw const AppFailure(FailureKind.sessionExpired);
      final credentials = await _serialize(() => _validCredentials(worker));
      return credentials.token;
    };
  }

  Future<Response<Object?>> authorizedGet(String path) async {
    final worker = _credentials?.worker;
    if (worker == null) throw const AppFailure(FailureKind.sessionExpired);

    final credentials = await _serialize(() => _validCredentials(worker));
    try {
      return await _get(path, credentials.token);
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) rethrow;
      final renewed = await _serialize(
        () => _validCredentials(worker, rejected: credentials),
      );
      return _get(path, renewed.token);
    }
  }

  Future<Response<Object?>> authorizedPost(
    String path,
    Map<String, Object?>? body,
  ) => bindAuthorizedPost()(path, body);

  Future<Response<Object?>> Function(
    String path,
    Map<String, Object?>? body, {
    Map<String, String>? headers,
  })
  bindAuthorizedPost() {
    final accessToken = bindAccessToken();
    return (path, body, {headers}) async {
      final token = await accessToken();
      return _http.post<Object?>(
        path,
        data: body,
        options: Options(
          headers: {...?headers, 'Authorization': 'Bearer $token'},
        ),
      );
    };
  }

  Future<Response<Object?>> _get(String path, String token) =>
      _http.get<Object?>(
        path,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );

  Future<WorkerCredentials> _validCredentials(
    WorkerSession worker, {
    WorkerCredentials? rejected,
  }) async {
    final current = _credentials;
    if (current == null || !identical(current.worker, worker)) {
      throw const AppFailure(FailureKind.sessionExpired);
    }
    if (!identical(current, rejected) &&
        current.expiresAt.isAfter(
          DateTime.now().toUtc().add(const Duration(seconds: 20)),
        )) {
      return current;
    }

    try {
      final response = await _http.post<Object?>(
        '$_authPath/refresh',
        data: {'refreshToken': current.refreshToken},
      );
      final payload = apiObject(response.data);
      if (payload['userId'] != worker.userId) {
        throw const FormatException('Refresh changed worker identity');
      }
      final renewed = WorkerCredentials(worker, payload);
      if (!renewed.expiresAt.isAfter(DateTime.now().toUtc())) {
        throw const FormatException('Expired renewal token');
      }

      // The previous refresh token has been revoked even if secure storage fails.
      _credentials = renewed;
      await _save(renewed);
      return renewed;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == null || status >= 500) {
        // An interrupted response may follow rotation. Reusing the old token
        // can revoke all of this worker's sessions.
        await _clear();
        throw const AppFailure(FailureKind.sessionExpired);
      }
      final failure = _authFailure(error);
      if (failure.kind == FailureKind.sessionExpired ||
          failure.kind == FailureKind.accountInactive) {
        await _clear();
      }
      throw failure;
    } on FormatException {
      await _clear();
      throw const AppFailure(FailureKind.sessionExpired);
    }
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> _save(WorkerCredentials credentials) => _withStorage(
    () => _storage.write(key: _storageKey, value: credentials.encode()),
  );

  Future<void> _clear() async {
    _credentials = null;
    await _withStorage(() => _storage.delete(key: _storageKey));
  }

  Future<T> _withStorage<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on Exception {
      throw const AppFailure(FailureKind.storage);
    }
  }

  AppFailure _authFailure(DioException error, {bool signingIn = false}) {
    final status = error.response?.statusCode;
    if (status == 423) {
      final payload = error.response?.data;
      final expiry = payload is ApiObject ? payload['lockedUntilUtc'] : null;
      return AppFailure(
        FailureKind.accountLocked,
        lockedUntil: expiry is String ? DateTime.tryParse(expiry) : null,
      );
    }
    return AppFailure(switch (status) {
      401 when signingIn => FailureKind.invalidCredentials,
      401 => FailureKind.sessionExpired,
      403 => FailureKind.accountInactive,
      429 => FailureKind.rateLimited,
      null => FailureKind.connection,
      _ => FailureKind.unavailable,
    });
  }
}

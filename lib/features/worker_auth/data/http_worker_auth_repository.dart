import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/domain/app_failure.dart';
import '../../../core/network/api_payload.dart';
import '../domain/worker_auth_repository.dart';
import '../domain/worker_onboarding.dart';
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
      return await _persistSession(credentials);
    } on DioException catch (error) {
      throw _authFailure(error, signingIn: true);
    }
  });

  @override
  Future<WorkerInvitePreview> previewInvite(
    String code,
  ) => _onboarding(() async {
    final normalized = workerInviteCode(code);
    if (normalized == null) {
      throw const WorkerOnboardingFailure(WorkerOnboardingIssue.invalidInvite);
    }
    final response = await _http.get<Object?>(
      '$_authPath/workers/invite/${Uri.encodeComponent(normalized)}',
    );
    final payload = apiObject(response.data);
    if (payload['valid'] != true) {
      throw const WorkerOnboardingFailure(WorkerOnboardingIssue.invalidInvite);
    }
    return WorkerInvitePreview(
      storeId: apiText(payload, 'storeId'),
      storeName: apiText(payload, 'storeName'),
      expiresAtUtc: DateTime.parse(apiText(payload, 'expiresAtUtc')).toUtc(),
    );
  });

  @override
  Future<WorkerSession> join(
    WorkerInvitePreview invite,
    WorkerJoinRequest request,
  ) => _serialize(
    () => _onboarding(() async {
      final normalized = workerInviteCode(request.inviteCode);
      if (normalized == null) {
        throw const WorkerOnboardingFailure(
          WorkerOnboardingIssue.invalidInvite,
        );
      }
      final role = request.roleLabel?.trim();
      final response = await _http.post<Object?>(
        '$_authPath/workers/join',
        data: {
          'inviteCode': normalized,
          'fullName': request.fullName.trim(),
          'email': request.email.trim().toLowerCase(),
          'dni': request.dni,
          'pin': request.pin,
          if (role != null && role.isNotEmpty) 'roleLabel': role,
        },
      );
      final payload = apiObject(response.data);
      final expiresIn = payload['expiresIn'];
      final credentials = WorkerCredentials.fromSignIn(payload);
      if (response.statusCode != 201 ||
          expiresIn is! int ||
          expiresIn <= 0 ||
          credentials.worker.storeId != invite.storeId ||
          payload['accessToken'] != credentials.token) {
        throw const FormatException('Invalid worker join session');
      }
      return _persistSession(credentials);
    }),
  );

  Future<WorkerSession> _persistSession(WorkerCredentials credentials) async {
    if (!credentials.expiresAt.isAfter(DateTime.now().toUtc())) {
      throw const AppFailure(FailureKind.sessionExpired);
    }
    await _save(credentials);
    _credentials = credentials;
    return credentials.worker;
  }

  Future<T> _onboarding<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final payload = error.response?.data;
      final problem = payload is ApiObject
          ? payload
          : const <String, Object?>{};
      final fields = problem['errors'];
      final issue = switch ((status, problem['errorCode'])) {
        (404 || 410, _) => WorkerOnboardingIssue.invalidInvite,
        (400, 'VALIDATION_FAILED') => WorkerOnboardingIssue.invalidFields,
        (409, 'WORKER_ALREADY_EXISTS') => WorkerOnboardingIssue.workerExists,
        (409, 'EMAIL_ALREADY_REGISTERED') => WorkerOnboardingIssue.emailExists,
        (409, 'PLAN_LIMIT_REACHED') => WorkerOnboardingIssue.planLimitReached,
        (429, _) => WorkerOnboardingIssue.rateLimited,
        (null, _) => WorkerOnboardingIssue.connection,
        _ => WorkerOnboardingIssue.unavailable,
      };
      throw WorkerOnboardingFailure(
        issue,
        fieldErrors: {
          if (fields is ApiObject)
            for (final entry in fields.entries)
              if (entry.value case final String code) entry.key: code,
        },
      );
    } on AppFailure catch (failure) {
      throw WorkerOnboardingFailure(
        failure.kind == FailureKind.storage
            ? WorkerOnboardingIssue.storage
            : WorkerOnboardingIssue.unavailable,
      );
    } on FormatException {
      throw const WorkerOnboardingFailure(WorkerOnboardingIssue.unavailable);
    }
  }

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

  Future<Response<Object?>> Function(String path) bindAuthorizedGet() {
    final worker = _credentials?.worker;
    return (path) => _authorizedGet(path, worker);
  }

  Future<Response<Object?>> authorizedGet(String path) =>
      _authorizedGet(path, _credentials?.worker);

  Future<Response<Object?>> _authorizedGet(
    String path,
    WorkerSession? worker,
  ) async {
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

  Future<Response<Object?>> authorizedDelete(String path) async {
    final token = await bindAccessToken()();
    return _http.delete<Object?>(
      path,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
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

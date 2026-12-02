import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/domain/app_failure.dart';
import '../domain/worker_auth_repository.dart';
import '../domain/worker_onboarding.dart';

final class WorkerAuthState {
  const WorkerAuthState({
    this.session,
    this.busy = false,
    this.failure,
    this.needsStorageCleanup = false,
    this.signedInInteractively = false,
  });

  final WorkerSession? session;
  final bool busy;
  final AppFailure? failure;
  final bool needsStorageCleanup;
  final bool signedInInteractively;
}

final class WorkerAuthController extends Cubit<WorkerAuthState> {
  WorkerAuthController(this._repository)
    : super(const WorkerAuthState(busy: true));

  final WorkerAuthRepository _repository;

  Future<void> restore() => _load(_repository.restore);

  Future<void> signIn(String dni, String pin) async {
    if (state.busy || state.needsStorageCleanup || state.session != null) {
      return;
    }
    await _load(() => _repository.signIn(dni, pin), interactive: true);
  }

  Future<WorkerInvitePreview> previewInvite(String code) =>
      _repository.previewInvite(code);

  Future<void> join(
    WorkerInvitePreview invite,
    WorkerJoinRequest request,
  ) async {
    if (state.busy || state.needsStorageCleanup || state.session != null) {
      throw const WorkerOnboardingFailure(WorkerOnboardingIssue.unavailable);
    }
    emit(const WorkerAuthState(busy: true));
    try {
      final session = await _repository.join(invite, request);
      if (!isClosed) {
        emit(WorkerAuthState(session: session, signedInInteractively: true));
      }
    } on WorkerOnboardingFailure {
      if (!isClosed) emit(const WorkerAuthState());
      rethrow;
    }
  }

  Future<void> signOut({AppFailure? reason}) async {
    if (state.busy) return;
    emit(const WorkerAuthState(busy: true));

    try {
      await _repository.signOut();
      if (!isClosed) emit(WorkerAuthState(failure: reason));
    } on Exception {
      if (!isClosed) {
        emit(
          const WorkerAuthState(
            failure: AppFailure(FailureKind.storage),
            needsStorageCleanup: true,
          ),
        );
      }
    }
  }

  Future<void> _load(
    Future<WorkerSession?> Function() action, {
    bool interactive = false,
  }) async {
    emit(const WorkerAuthState(busy: true));
    try {
      final session = await action();
      if (!isClosed) {
        emit(
          WorkerAuthState(
            session: session,
            signedInInteractively: interactive && session != null,
          ),
        );
      }
    } on AppFailure catch (failure) {
      if (!isClosed) emit(WorkerAuthState(failure: failure));
    } on FormatException {
      if (!isClosed) {
        emit(
          const WorkerAuthState(failure: AppFailure(FailureKind.unavailable)),
        );
      }
    }
  }
}

enum FailureKind {
  invalidCredentials,
  accountLocked,
  accountInactive,
  sessionExpired,
  connection,
  rateLimited,
  storage,
  unavailable,
  invalidInput,
  unconfirmed,
}

final class AppFailure implements Exception {
  const AppFailure(this.kind, {this.lockedUntil});

  final FailureKind kind;
  final DateTime? lockedUntil;
}

final class WorkerSession {
  const WorkerSession({
    required this.userId,
    required this.fullName,
    required this.storeId,
  });

  final String userId;
  final String fullName;
  final String storeId;
}

abstract interface class WorkerAuthRepository {
  Future<WorkerSession?> restore();
  Future<WorkerSession> signIn(String dni, String pin);
  Future<void> signOut();
}

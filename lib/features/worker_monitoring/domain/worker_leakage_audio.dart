abstract interface class WorkerLeakageAudio {
  Future<void> start();
  Future<void> stop();
  Future<void> dispose();
}

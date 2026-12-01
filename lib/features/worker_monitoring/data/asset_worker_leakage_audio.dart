import 'package:audioplayers/audioplayers.dart';

import '../domain/worker_leakage_audio.dart';

final class AssetWorkerLeakageAudio implements WorkerLeakageAudio {
  final _player = AudioPlayer();

  @override
  Future<void> start() async {
    await _player.setReleaseMode(ReleaseMode.loop);
    await _player.play(AssetSource('audio/critical-leakage.wav'));
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

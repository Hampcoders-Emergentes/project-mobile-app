import 'package:flutter/foundation.dart';

import '../domain/worker_leakage_audio.dart';

final class WorkerLeakageAlarm extends ChangeNotifier {
  WorkerLeakageAlarm(this._audio, {required bool requiresActivation})
    : _enabled = !requiresActivation;

  final WorkerLeakageAudio _audio;
  Future<void> _operations = Future.value();
  bool _enabled;
  bool _active = false;
  bool _playing = false;
  bool _unavailable = false;
  bool _disposed = false;

  bool get soundUnavailable => _unavailable;

  Future<void> setActive(bool active) {
    if (_active == active) return _operations;
    _active = active;
    return _synchronize();
  }

  Future<void> retry() {
    _enabled = true;
    return _synchronize();
  }

  Future<void> _synchronize() => _operations = _operations.then((_) async {
    if (_disposed) return;
    try {
      if (_active && !_playing) {
        if (!_enabled) {
          _setUnavailable(true);
          return;
        }
        await _audio.start();
        _playing = true;
      } else if (!_active && _playing) {
        await _audio.stop();
        _playing = false;
      }
      _setUnavailable(false);
    } catch (_) {
      _setUnavailable(_active);
    }
  });

  void _setUnavailable(bool value) {
    if (_disposed || _unavailable == value) return;
    _unavailable = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _operations = _operations.then((_) async {
      try {
        await _audio.dispose();
      } catch (_) {
        // Platform resources can already be gone when this session is closed.
      }
    });
    super.dispose();
  }
}

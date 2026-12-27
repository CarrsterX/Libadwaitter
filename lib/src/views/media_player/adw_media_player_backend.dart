import 'dart:async';

import 'adw_media_track.dart';

/// Pluggable audio/video engine interface consumed by [AdwMediaPlayerController].
abstract class AdwMediaPlayerBackend {
  Future<void> loadTrack(AdwMediaTrack track);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> setRate(double rate);

  Stream<Duration> get positionStream;
  Stream<void> get completedStream;

  Future<void> dispose();
}

/// Built-in simulated playback backend using a 1-second timer ticker.
class AdwSimulatedMediaPlayerBackend implements AdwMediaPlayerBackend {
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<void> _completedController =
      StreamController<void>.broadcast();

  Timer? _ticker;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _rate = 1.0;
  bool _isPlaying = false;
  bool _disposed = false;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<void> get completedStream => _completedController.stream;

  @override
  Future<void> loadTrack(AdwMediaTrack track) async {
    _duration = track.duration;
    _position = Duration.zero;
    if (!_disposed) {
      _positionController.add(_position);
    }
  }

  @override
  Future<void> play() async {
    if (_disposed || _isPlaying) return;
    _isPlaying = true;
    _startTicker();
  }

  @override
  Future<void> pause() async {
    _isPlaying = false;
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  Future<void> stop() async {
    _isPlaying = false;
    _ticker?.cancel();
    _ticker = null;
    _position = Duration.zero;
    if (!_disposed) {
      _positionController.add(_position);
    }
  }

  @override
  Future<void> seek(Duration position) async {
    final maxMs = _duration.inMilliseconds;
    final clampedMs = maxMs > 0
        ? position.inMilliseconds.clamp(0, maxMs)
        : (position.inMilliseconds < 0 ? 0 : position.inMilliseconds);
    _position = Duration(milliseconds: clampedMs);
    if (!_disposed) {
      _positionController.add(_position);
    }
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setRate(double rate) async {
    if (!rate.isFinite || rate <= 0) return;
    _rate = rate.clamp(0.25, 4.0);
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || !_isPlaying) return;
      final stepMs = (1000 * _rate).round();
      _position += Duration(milliseconds: stepMs);
      if (_duration > Duration.zero && _position >= _duration) {
        _position = _duration;
        _isPlaying = false;
        _ticker?.cancel();
        _ticker = null;
        _positionController.add(_position);
        _completedController.add(null);
      } else {
        _positionController.add(_position);
      }
    });
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _ticker?.cancel();
    _ticker = null;
    await _positionController.close();
    await _completedController.close();
  }
}

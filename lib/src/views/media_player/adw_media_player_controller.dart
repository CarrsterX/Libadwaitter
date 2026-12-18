import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../adw_media_session.dart';
import 'adw_media_player_backend.dart';
import 'adw_media_player_config.dart';
import 'adw_media_track.dart';

/// Controller managing playlist state, playback, volume, loop/shuffle modes,
/// queue visibility, and bidirectional [AdwMediaSession] synchronization.
class AdwMediaPlayerController extends ChangeNotifier {
  final AdwMediaPlayerBackend backend;
  AdwMediaPlayerConfig _config;

  final List<AdwMediaTrack> _tracks = [];
  int _currentIndex = 0;
  AdwPlaybackStatus _status = AdwPlaybackStatus.paused;
  AdwLoopMode _loopMode = AdwLoopMode.none;
  bool _shuffle = false;
  Duration _position = Duration.zero;
  double _volume = 1.0;
  bool _isMuted = false;
  double _rate = 1.0;
  bool _showQueue = false;
  bool _disposed = false;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<void>? _completedSub;
  StreamSubscription<AdwMediaCommand>? _commandSub;
  final math.Random _random = math.Random();

  void Function(AdwMediaCommand command)? onSystemCommand;
  void Function(String message)? onToast;

  AdwMediaPlayerController({
    AdwMediaPlayerBackend? backend,
    AdwMediaPlayerConfig config = const AdwMediaPlayerConfig(),
    List<AdwMediaTrack> initialTracks = const [],
    int initialIndex = 0,
    Duration initialPosition = Duration.zero,
    AdwPlaybackStatus initialStatus = AdwPlaybackStatus.paused,
  })  : backend = backend ?? AdwSimulatedMediaPlayerBackend(),
        _config = config,
        _position = initialPosition,
        _status = initialStatus {
    _positionSub = this.backend.positionStream.listen((pos) {
      if (_disposed) return;
      _position = pos;
      notifyListeners();
    });
    _completedSub = this.backend.completedStream.listen((_) {
      if (_disposed) return;
      _handleTrackCompleted();
    });
    if (_config.syncSystemMediaSession) {
      _commandSub = AdwMediaSession.commands.listen(_handleSystemCommand);
    }
    if (initialTracks.isNotEmpty) {
      _tracks.addAll(initialTracks);
      _currentIndex = initialIndex.clamp(0, _tracks.length - 1);
      final current = currentTrack;
      if (current != null) {
        this.backend.loadTrack(current);
        if (initialPosition > Duration.zero) {
          this.backend.seek(initialPosition);
        }
      }
      _syncSystemSession(includeMetadata: true);
    }
  }

  AdwMediaPlayerConfig get config => _config;

  void updateConfig(AdwMediaPlayerConfig config) {
    final syncChanged =
        _config.syncSystemMediaSession != config.syncSystemMediaSession;
    _config = config;
    if (syncChanged) {
      _commandSub?.cancel();
      _commandSub = null;
      if (_config.syncSystemMediaSession) {
        _commandSub = AdwMediaSession.commands.listen(_handleSystemCommand);
        _syncSystemSession(includeMetadata: true);
      } else {
        AdwMediaSession.dispose();
      }
    }
  }

  UnmodifiableListView<AdwMediaTrack> get tracks =>
      UnmodifiableListView(_tracks);
  bool get isEmpty => _tracks.isEmpty;
  int get currentIndex => _currentIndex;
  AdwMediaTrack? get currentTrack =>
      (_tracks.isEmpty || _currentIndex < 0 || _currentIndex >= _tracks.length)
          ? null
          : _tracks[_currentIndex];

  AdwPlaybackStatus get status => _status;
  bool get isPlaying => _status == AdwPlaybackStatus.playing;
  Duration get position => _position;
  Duration get duration => currentTrack?.duration ?? Duration.zero;
  double get progress {
    final totalMs = duration.inMilliseconds;
    if (totalMs <= 0) return 0.0;
    return (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);
  }

  double get volume => _volume;
  bool get isMuted => _isMuted;
  double get effectiveVolume => _isMuted ? 0.0 : _volume;
  double get rate => _rate;
  AdwLoopMode get loopMode => _loopMode;
  bool get shuffle => _shuffle;
  bool get showQueue => _showQueue;

  bool get hasNext =>
      _tracks.isNotEmpty &&
      (_currentIndex < _tracks.length - 1 ||
          _loopMode == AdwLoopMode.playlist ||
          _shuffle);

  bool get hasPrevious =>
      _tracks.isNotEmpty &&
      (_currentIndex > 0 || _loopMode == AdwLoopMode.playlist);

  Future<void> setTracks(
    List<AdwMediaTrack> items, {
    int initialIndex = 0,
    bool autoPlay = false,
  }) async {
    _tracks
      ..clear()
      ..addAll(items);
    _position = Duration.zero;
    _currentIndex =
        _tracks.isEmpty ? 0 : initialIndex.clamp(0, _tracks.length - 1);
    final current = currentTrack;
    if (current != null) {
      await backend.loadTrack(current);
      if (autoPlay) {
        await play();
      } else {
        _status = AdwPlaybackStatus.paused;
        await backend.pause();
      }
    } else {
      _status = AdwPlaybackStatus.stopped;
      await backend.stop();
    }
    await _syncSystemSession(includeMetadata: true);
    notifyListeners();
  }

  void addTracks(List<AdwMediaTrack> items) {
    if (items.isEmpty) return;
    final wasEmpty = _tracks.isEmpty;
    _tracks.addAll(items);
    if (wasEmpty) {
      _currentIndex = 0;
      final current = currentTrack;
      if (current != null) {
        backend.loadTrack(current);
      }
      _syncSystemSession(includeMetadata: true);
    }
    notifyListeners();
  }

  Future<void> selectTrack(int index, {bool autoPlay = true}) async {
    if (_tracks.isEmpty) return;
    final clamped = index.clamp(0, _tracks.length - 1);
    _currentIndex = clamped;
    _position = Duration.zero;
    final current = currentTrack;
    if (current != null) {
      await backend.loadTrack(current);
      if (autoPlay) {
        _status = AdwPlaybackStatus.playing;
        await backend.play();
      }
    }
    await _syncSystemSession(includeMetadata: true);
    notifyListeners();
  }

  Future<void> play() async {
    if (_tracks.isEmpty) return;
    _status = AdwPlaybackStatus.playing;
    await backend.play();
    await _syncSystemSession();
    notifyListeners();
  }

  Future<void> pause() async {
    _status = AdwPlaybackStatus.paused;
    await backend.pause();
    await _syncSystemSession();
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    if (isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> stop() async {
    _status = AdwPlaybackStatus.stopped;
    _position = Duration.zero;
    await backend.stop();
    await _syncSystemSession();
    notifyListeners();
  }

  Future<void> next() async {
    if (_tracks.isEmpty) return;
    int nextIndex;
    if (_shuffle && _tracks.length > 1) {
      do {
        nextIndex = _random.nextInt(_tracks.length);
      } while (nextIndex == _currentIndex);
    } else {
      nextIndex = (_currentIndex + 1) % _tracks.length;
    }
    await selectTrack(nextIndex, autoPlay: isPlaying);
  }

  Future<void> previous() async {
    if (_tracks.isEmpty) return;
    if (_position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final prevIndex = (_currentIndex - 1 + _tracks.length) % _tracks.length;
    await selectTrack(prevIndex, autoPlay: isPlaying);
  }

  Future<void> seek(Duration target) async {
    final maxMs = duration.inMilliseconds;
    final clampedMs = maxMs > 0
        ? target.inMilliseconds.clamp(0, maxMs)
        : (target.inMilliseconds < 0 ? 0 : target.inMilliseconds);
    _position = Duration(milliseconds: clampedMs);
    await backend.seek(_position);
    if (_config.syncSystemMediaSession) {
      await AdwMediaSession.setPosition(_position);
      await _syncSystemSession();
    }
    notifyListeners();
  }

  Future<void> seekRelative(Duration offset) {
    return seek(_position + offset);
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    if (_volume > 0 && _isMuted) {
      _isMuted = false;
    }
    await backend.setVolume(effectiveVolume);
    notifyListeners();
  }

  Future<void> toggleMute() async {
    _isMuted = !_isMuted;
    await backend.setVolume(effectiveVolume);
    notifyListeners();
  }

  Future<void> setRate(double value) async {
    _rate = value.clamp(0.25, 4.0);
    await backend.setRate(_rate);
    await _syncSystemSession();
    notifyListeners();
  }

  Future<void> toggleShuffle() async {
    _shuffle = !_shuffle;
    await _syncSystemSession();
    notifyListeners();
  }

  Future<void> setLoopMode(AdwLoopMode mode) async {
    if (_loopMode == mode) return;
    _loopMode = mode;
    await _syncSystemSession();
    notifyListeners();
  }

  Future<void> cycleLoopMode() {
    final nextMode = switch (_loopMode) {
      AdwLoopMode.none => AdwLoopMode.playlist,
      AdwLoopMode.playlist => AdwLoopMode.track,
      AdwLoopMode.track => AdwLoopMode.none,
    };
    return setLoopMode(nextMode);
  }

  void toggleQueue() => setShowQueue(!_showQueue);

  void setShowQueue(bool visible) {
    if (_showQueue == visible) return;
    _showQueue = visible;
    notifyListeners();
  }

  Future<void> _handleTrackCompleted() async {
    if (_tracks.isEmpty) return;
    if (_loopMode == AdwLoopMode.track) {
      await seek(Duration.zero);
      await play();
      return;
    }
    if (_currentIndex < _tracks.length - 1 ||
        _loopMode == AdwLoopMode.playlist ||
        _shuffle) {
      await next();
    } else {
      await stop();
    }
  }

  void _handleSystemCommand(AdwMediaCommand command) {
    if (_disposed) return;
    onSystemCommand?.call(command);
    switch (command.type) {
      case AdwMediaCommandType.play:
        play();
      case AdwMediaCommandType.pause:
        pause();
      case AdwMediaCommandType.playPause:
        togglePlayPause();
      case AdwMediaCommandType.stop:
        stop();
      case AdwMediaCommandType.next:
        next();
      case AdwMediaCommandType.previous:
        previous();
      case AdwMediaCommandType.seek:
        seekRelative(command.offset ?? Duration.zero);
      case AdwMediaCommandType.setPosition:
        if (command.position != null) {
          seek(command.position!);
        }
      case AdwMediaCommandType.setLoopMode:
        if (command.loopMode != null) {
          setLoopMode(command.loopMode!);
        }
      case AdwMediaCommandType.setShuffle:
        if (command.shuffle != null && _shuffle != command.shuffle!) {
          toggleShuffle();
        }
      case AdwMediaCommandType.raise:
      case AdwMediaCommandType.quit:
        break;
    }
  }

  Future<void> _syncSystemSession({bool includeMetadata = false}) async {
    if (!_config.syncSystemMediaSession) return;
    final track = currentTrack;
    if (includeMetadata && track != null) {
      await AdwMediaSession.setMetadata(track.toMediaMetadata());
    }
    await AdwMediaSession.setPlaybackState(
      status: _status,
      position: _position,
      rate: _rate,
      loopMode: _loopMode,
      shuffle: _shuffle,
      canGoNext: hasNext,
      canGoPrevious: hasPrevious,
      canPlay: _tracks.isNotEmpty,
      canPause: _tracks.isNotEmpty,
      canSeek: duration > Duration.zero,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _positionSub?.cancel();
    _completedSub?.cancel();
    _commandSub?.cancel();
    if (_config.syncSystemMediaSession) {
      AdwMediaSession.dispose();
    }
    backend.dispose();
    super.dispose();
  }
}

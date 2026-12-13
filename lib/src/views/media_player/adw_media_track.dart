import 'package:flutter/widgets.dart';

import '../../adw_media_session.dart';

/// Immutable media track model used by [AdwMediaPlayerController],
/// [AdwMediaPlayerBar], and [AdwNowPlayingView].
@immutable
class AdwMediaTrack {
  final String id;
  final String title;
  final String? artist;
  final String? album;
  final Duration duration;
  final String? artUrl;
  final ImageProvider? artwork;
  final String? path;
  final List<double>? waveformSamples;
  final Map<String, String> metadata;

  const AdwMediaTrack({
    required this.id,
    required this.title,
    this.artist,
    this.album,
    this.duration = Duration.zero,
    this.artUrl,
    this.artwork,
    this.path,
    this.waveformSamples,
    this.metadata = const {},
  });

  AdwMediaMetadata toMediaMetadata() {
    return AdwMediaMetadata(
      title: title,
      artist: artist,
      album: album,
      artUrl: artUrl,
      duration: duration > Duration.zero ? duration : null,
      trackId: id,
    );
  }

  AdwMediaTrack copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    Duration? duration,
    String? artUrl,
    ImageProvider? artwork,
    String? path,
    List<double>? waveformSamples,
    Map<String, String>? metadata,
  }) {
    return AdwMediaTrack(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      duration: duration ?? this.duration,
      artUrl: artUrl ?? this.artUrl,
      artwork: artwork ?? this.artwork,
      path: path ?? this.path,
      waveformSamples: waveformSamples ?? this.waveformSamples,
      metadata: metadata ?? this.metadata,
    );
  }
}

/// Formats a [Duration] as `m:ss` or `h:mm:ss`.
String formatAdwDuration(Duration d) {
  final totalSeconds = d.inSeconds < 0 ? 0 : d.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

import 'dart:math' as math;

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_icon_bridge.dart';
import '../../adw_media_session.dart';

/// Icon-agnostic overrides for [AdwMediaPlayerBar] and [AdwNowPlayingView]
/// with built-in vector fallbacks.
@immutable
class AdwMediaPlayerIcons {
  final Widget? playIcon;
  final Widget? pauseIcon;
  final Widget? stopIcon;
  final Widget? nextIcon;
  final Widget? previousIcon;
  final Widget? shuffleIcon;
  final Widget? repeatNoneIcon;
  final Widget? repeatPlaylistIcon;
  final Widget? repeatTrackIcon;
  final Widget? volumeHighIcon;
  final Widget? volumeMutedIcon;
  final Widget? queueIcon;
  final Widget? backIcon;
  final Widget? closeIcon;
  final Widget? menuIcon;
  final Widget? artworkPlaceholderIcon;

  const AdwMediaPlayerIcons({
    this.playIcon,
    this.pauseIcon,
    this.stopIcon,
    this.nextIcon,
    this.previousIcon,
    this.shuffleIcon,
    this.repeatNoneIcon,
    this.repeatPlaylistIcon,
    this.repeatTrackIcon,
    this.volumeHighIcon,
    this.volumeMutedIcon,
    this.queueIcon,
    this.backIcon,
    this.closeIcon,
    this.menuIcon,
    this.artworkPlaceholderIcon,
  });

  AdwMediaPlayerIcons copyWith({
    Widget? playIcon,
    Widget? pauseIcon,
    Widget? stopIcon,
    Widget? nextIcon,
    Widget? previousIcon,
    Widget? shuffleIcon,
    Widget? repeatNoneIcon,
    Widget? repeatPlaylistIcon,
    Widget? repeatTrackIcon,
    Widget? volumeHighIcon,
    Widget? volumeMutedIcon,
    Widget? queueIcon,
    Widget? backIcon,
    Widget? closeIcon,
    Widget? menuIcon,
    Widget? artworkPlaceholderIcon,
  }) {
    return AdwMediaPlayerIcons(
      playIcon: playIcon ?? this.playIcon,
      pauseIcon: pauseIcon ?? this.pauseIcon,
      stopIcon: stopIcon ?? this.stopIcon,
      nextIcon: nextIcon ?? this.nextIcon,
      previousIcon: previousIcon ?? this.previousIcon,
      shuffleIcon: shuffleIcon ?? this.shuffleIcon,
      repeatNoneIcon: repeatNoneIcon ?? this.repeatNoneIcon,
      repeatPlaylistIcon: repeatPlaylistIcon ?? this.repeatPlaylistIcon,
      repeatTrackIcon: repeatTrackIcon ?? this.repeatTrackIcon,
      volumeHighIcon: volumeHighIcon ?? this.volumeHighIcon,
      volumeMutedIcon: volumeMutedIcon ?? this.volumeMutedIcon,
      queueIcon: queueIcon ?? this.queueIcon,
      backIcon: backIcon ?? this.backIcon,
      closeIcon: closeIcon ?? this.closeIcon,
      menuIcon: menuIcon ?? this.menuIcon,
      artworkPlaceholderIcon:
          artworkPlaceholderIcon ?? this.artworkPlaceholderIcon,
    );
  }

  Widget resolvePlay(BuildContext context, {double size = 18}) =>
      playIcon ?? _fallback(context, _MediaIconKind.play, size: size);

  Widget resolvePause(BuildContext context, {double size = 18}) =>
      pauseIcon ?? _fallback(context, _MediaIconKind.pause, size: size);

  Widget resolveStop(BuildContext context, {double size = 16}) =>
      stopIcon ?? _fallback(context, _MediaIconKind.stop, size: size);

  Widget resolveNext(BuildContext context, {double size = 16}) =>
      nextIcon ?? _fallback(context, _MediaIconKind.next, size: size);

  Widget resolvePrevious(BuildContext context, {double size = 16}) =>
      previousIcon ?? _fallback(context, _MediaIconKind.previous, size: size);

  Widget resolveShuffle(BuildContext context, {double size = 16}) =>
      shuffleIcon ?? _fallback(context, _MediaIconKind.shuffle, size: size);

  Widget resolveRepeat(
    BuildContext context,
    AdwLoopMode mode, {
    double size = 16,
  }) {
    return switch (mode) {
      AdwLoopMode.none => repeatNoneIcon ??
          repeatPlaylistIcon ??
          _fallback(context, _MediaIconKind.repeat, size: size),
      AdwLoopMode.playlist => repeatPlaylistIcon ??
          _fallback(context, _MediaIconKind.repeat, size: size),
      AdwLoopMode.track => repeatTrackIcon ??
          repeatPlaylistIcon ??
          _fallback(context, _MediaIconKind.repeatOne, size: size),
    };
  }

  Widget resolveVolume(BuildContext context, bool muted, {double size = 16}) {
    if (muted) {
      return volumeMutedIcon ??
          _fallback(context, _MediaIconKind.volumeMuted, size: size);
    }
    return volumeHighIcon ??
        _fallback(context, _MediaIconKind.volumeHigh, size: size);
  }

  Widget resolveQueue(BuildContext context, {double size = 16}) =>
      queueIcon ?? _fallback(context, _MediaIconKind.queue, size: size);

  Widget resolveBack(BuildContext context, {double size = 16}) =>
      backIcon ?? _fallback(context, _MediaIconKind.back, size: size);

  Widget resolveClose(BuildContext context, {double size = 16}) =>
      closeIcon ?? _fallback(context, _MediaIconKind.close, size: size);

  Widget resolveMenu(BuildContext context, {double size = 16}) =>
      menuIcon ?? _fallback(context, _MediaIconKind.menu, size: size);

  Widget resolveArtworkPlaceholder(
    BuildContext context, {
    double size = 48,
    Color? color,
  }) =>
      artworkPlaceholderIcon ??
      _fallback(
        context,
        _MediaIconKind.musicNote,
        size: size,
        color: color ?? AdwTheme.of(context).colors.accentColor,
      );

  Widget _fallback(
    BuildContext context,
    _MediaIconKind kind, {
    double size = 16,
    Color? color,
  }) {
    final resolvedColor = color ??
        IconTheme.of(context).color ??
        AdwTheme.of(context).colors.foreground;
    final fallback = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MediaFallbackIconPainter(kind: kind, color: resolvedColor),
      ),
    );
    final xdgName = switch (kind) {
      _MediaIconKind.play => 'media-playback-start-symbolic',
      _MediaIconKind.pause => 'media-playback-pause-symbolic',
      _MediaIconKind.stop => 'media-playback-stop-symbolic',
      _MediaIconKind.next => 'media-skip-forward-symbolic',
      _MediaIconKind.previous => 'media-skip-backward-symbolic',
      _MediaIconKind.shuffle => 'media-playlist-shuffle-symbolic',
      _MediaIconKind.repeat => 'media-playlist-repeat-symbolic',
      _MediaIconKind.repeatOne => 'media-playlist-repeat-song-symbolic',
      _MediaIconKind.volumeHigh => 'audio-volume-high-symbolic',
      _MediaIconKind.volumeMuted => 'audio-volume-muted-symbolic',
      _MediaIconKind.queue => 'view-list-symbolic',
      _MediaIconKind.back => 'go-previous-symbolic',
      _MediaIconKind.close => 'window-close-symbolic',
      _MediaIconKind.menu => 'open-menu-symbolic',
      _MediaIconKind.musicNote => 'audio-x-generic-symbolic',
    };
    return AdwIconBridge.resolveByXdgName(
      context,
      xdgName,
      size: size,
      color: resolvedColor,
      fallback: fallback,
    );
  }
}

/// Localizable UI labels for [AdwMediaPlayerBar], [AdwNowPlayingView],
/// and [AdwMediaQueuePanel].
@immutable
class AdwMediaPlayerLabels {
  final String defaultTitle;
  final String noTrackPlaying;
  final String emptyTitle;
  final String emptyDescription;
  final String queueTitle;
  final String queueEmpty;

  const AdwMediaPlayerLabels({
    this.defaultTitle = 'Media Player',
    this.noTrackPlaying = 'No Track Playing',
    this.emptyTitle = 'No Media Loaded',
    this.emptyDescription = 'Add tracks to the queue to start playback',
    this.queueTitle = 'Up Next',
    this.queueEmpty = 'Queue is empty',
  });

  AdwMediaPlayerLabels copyWith({
    String? defaultTitle,
    String? noTrackPlaying,
    String? emptyTitle,
    String? emptyDescription,
    String? queueTitle,
    String? queueEmpty,
  }) {
    return AdwMediaPlayerLabels(
      defaultTitle: defaultTitle ?? this.defaultTitle,
      noTrackPlaying: noTrackPlaying ?? this.noTrackPlaying,
      emptyTitle: emptyTitle ?? this.emptyTitle,
      emptyDescription: emptyDescription ?? this.emptyDescription,
      queueTitle: queueTitle ?? this.queueTitle,
      queueEmpty: queueEmpty ?? this.queueEmpty,
    );
  }
}

/// Configuration for [AdwMediaPlayerBar] and [AdwNowPlayingView].
@immutable
class AdwMediaPlayerConfig {
  final AdwMediaPlayerIcons icons;
  final AdwMediaPlayerLabels labels;
  final bool syncSystemMediaSession;
  final bool showHeaderBar;
  final bool elevatedHeaderBar;
  final bool showVolumeControl;
  final bool useWaveformSeekBar;
  final double waveformHeight;
  final bool showTimestamps;
  final double compactBarBreakpoint;
  final double volumeSliderWidth;
  final bool volumePopoverAbove;
  final bool showQueueButton;
  final bool showShuffleButton;
  final bool showRepeatButton;
  final bool showWindowControls;
  final bool enableKeyboardShortcuts;
  final double queueCollapseBreakpoint;
  final double queuePanelWidth;
  final bool elevatedQueuePanel;
  final double queueBottomHeightFraction;
  final Duration seekStep;
  final List<AdwPopoverMenuItem> extraMenuItems;

  const AdwMediaPlayerConfig({
    this.icons = const AdwMediaPlayerIcons(),
    this.labels = const AdwMediaPlayerLabels(),
    this.syncSystemMediaSession = true,
    this.showHeaderBar = true,
    this.elevatedHeaderBar = false,
    this.showVolumeControl = true,
    this.useWaveformSeekBar = true,
    this.waveformHeight = 120.0,
    this.showTimestamps = true,
    this.compactBarBreakpoint = 560.0,
    this.volumeSliderWidth = 160.0,
    this.volumePopoverAbove = true,
    this.showQueueButton = true,
    this.showShuffleButton = true,
    this.showRepeatButton = true,
    this.showWindowControls = true,
    this.enableKeyboardShortcuts = true,
    this.queueCollapseBreakpoint = 640.0,
    this.queuePanelWidth = 300.0,
    this.elevatedQueuePanel = true,
    this.queueBottomHeightFraction = 0.45,
    this.seekStep = const Duration(seconds: 10),
    this.extraMenuItems = const [],
  });

  AdwMediaPlayerConfig copyWith({
    AdwMediaPlayerIcons? icons,
    AdwMediaPlayerLabels? labels,
    bool? syncSystemMediaSession,
    bool? showHeaderBar,
    bool? elevatedHeaderBar,
    bool? showVolumeControl,
    bool? useWaveformSeekBar,
    double? waveformHeight,
    bool? showTimestamps,
    double? compactBarBreakpoint,
    double? volumeSliderWidth,
    bool? volumePopoverAbove,
    bool? showQueueButton,
    bool? showShuffleButton,
    bool? showRepeatButton,
    bool? showWindowControls,
    bool? enableKeyboardShortcuts,
    double? queueCollapseBreakpoint,
    double? queuePanelWidth,
    bool? elevatedQueuePanel,
    double? queueBottomHeightFraction,
    Duration? seekStep,
    List<AdwPopoverMenuItem>? extraMenuItems,
  }) {
    return AdwMediaPlayerConfig(
      icons: icons ?? this.icons,
      labels: labels ?? this.labels,
      syncSystemMediaSession:
          syncSystemMediaSession ?? this.syncSystemMediaSession,
      showHeaderBar: showHeaderBar ?? this.showHeaderBar,
      elevatedHeaderBar: elevatedHeaderBar ?? this.elevatedHeaderBar,
      showVolumeControl: showVolumeControl ?? this.showVolumeControl,
      useWaveformSeekBar: useWaveformSeekBar ?? this.useWaveformSeekBar,
      waveformHeight: waveformHeight ?? this.waveformHeight,
      showTimestamps: showTimestamps ?? this.showTimestamps,
      compactBarBreakpoint: compactBarBreakpoint ?? this.compactBarBreakpoint,
      volumeSliderWidth: volumeSliderWidth ?? this.volumeSliderWidth,
      volumePopoverAbove: volumePopoverAbove ?? this.volumePopoverAbove,
      showQueueButton: showQueueButton ?? this.showQueueButton,
      showShuffleButton: showShuffleButton ?? this.showShuffleButton,
      showRepeatButton: showRepeatButton ?? this.showRepeatButton,
      showWindowControls: showWindowControls ?? this.showWindowControls,
      enableKeyboardShortcuts:
          enableKeyboardShortcuts ?? this.enableKeyboardShortcuts,
      queueCollapseBreakpoint:
          queueCollapseBreakpoint ?? this.queueCollapseBreakpoint,
      queuePanelWidth: queuePanelWidth ?? this.queuePanelWidth,
      elevatedQueuePanel: elevatedQueuePanel ?? this.elevatedQueuePanel,
      queueBottomHeightFraction:
          queueBottomHeightFraction ?? this.queueBottomHeightFraction,
      seekStep: seekStep ?? this.seekStep,
      extraMenuItems: extraMenuItems ?? this.extraMenuItems,
    );
  }
}

enum _MediaIconKind {
  play,
  pause,
  stop,
  next,
  previous,
  shuffle,
  repeat,
  repeatOne,
  volumeHigh,
  volumeMuted,
  queue,
  back,
  close,
  menu,
  musicNote,
}

class _MediaFallbackIconPainter extends CustomPainter {
  final _MediaIconKind kind;
  final Color color;

  const _MediaFallbackIconPainter({
    required this.kind,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, w * 0.1)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (kind) {
      case _MediaIconKind.play:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.28, h * 0.2)
            ..lineTo(w * 0.8, h * 0.5)
            ..lineTo(w * 0.28, h * 0.8)
            ..close(),
          fill,
        );
      case _MediaIconKind.pause:
        canvas.drawRect(
          Rect.fromLTWH(w * 0.24, h * 0.22, w * 0.18, h * 0.56),
          fill,
        );
        canvas.drawRect(
          Rect.fromLTWH(w * 0.58, h * 0.22, w * 0.18, h * 0.56),
          fill,
        );
      case _MediaIconKind.stop:
        canvas.drawRect(
          Rect.fromLTWH(w * 0.24, h * 0.24, w * 0.52, h * 0.52),
          fill,
        );
      case _MediaIconKind.next:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.2, h * 0.24)
            ..lineTo(w * 0.62, h * 0.5)
            ..lineTo(w * 0.2, h * 0.76)
            ..close(),
          fill,
        );
        canvas.drawRect(
          Rect.fromLTWH(w * 0.68, h * 0.24, w * 0.12, h * 0.52),
          fill,
        );
      case _MediaIconKind.previous:
        canvas.drawRect(
          Rect.fromLTWH(w * 0.2, h * 0.24, w * 0.12, h * 0.52),
          fill,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.8, h * 0.24)
            ..lineTo(w * 0.38, h * 0.5)
            ..lineTo(w * 0.8, h * 0.76)
            ..close(),
          fill,
        );
      case _MediaIconKind.shuffle:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.18, h * 0.32)
            ..lineTo(w * 0.42, h * 0.32)
            ..lineTo(w * 0.62, h * 0.68)
            ..lineTo(w * 0.82, h * 0.68),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.18, h * 0.68)
            ..lineTo(w * 0.42, h * 0.68)
            ..lineTo(w * 0.62, h * 0.32)
            ..lineTo(w * 0.82, h * 0.32),
          stroke,
        );
      case _MediaIconKind.repeat:
      case _MediaIconKind.repeatOne:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.18, h * 0.28, w * 0.64, h * 0.44),
            Radius.circular(w * 0.14),
          ),
          stroke,
        );
        if (kind == _MediaIconKind.repeatOne) {
          canvas.drawLine(
            Offset(w * 0.5, h * 0.4),
            Offset(w * 0.5, h * 0.6),
            stroke,
          );
        }
      case _MediaIconKind.volumeHigh:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.18, h * 0.4)
            ..lineTo(w * 0.36, h * 0.4)
            ..lineTo(w * 0.56, h * 0.24)
            ..lineTo(w * 0.56, h * 0.76)
            ..lineTo(w * 0.36, h * 0.6)
            ..lineTo(w * 0.18, h * 0.6)
            ..close(),
          fill,
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w * 0.58, h * 0.5), radius: w * 0.22),
          -math.pi * 0.3,
          math.pi * 0.6,
          false,
          stroke,
        );
      case _MediaIconKind.volumeMuted:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.18, h * 0.4)
            ..lineTo(w * 0.36, h * 0.4)
            ..lineTo(w * 0.56, h * 0.24)
            ..lineTo(w * 0.56, h * 0.76)
            ..lineTo(w * 0.36, h * 0.6)
            ..lineTo(w * 0.18, h * 0.6)
            ..close(),
          fill,
        );
        canvas.drawLine(
          Offset(w * 0.68, h * 0.38),
          Offset(w * 0.86, h * 0.62),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.86, h * 0.38),
          Offset(w * 0.68, h * 0.62),
          stroke,
        );
      case _MediaIconKind.queue:
      case _MediaIconKind.menu:
        for (final y in const [0.28, 0.5, 0.72]) {
          canvas.drawLine(
              Offset(w * 0.2, h * y), Offset(w * 0.8, h * y), stroke);
        }
      case _MediaIconKind.back:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.65, h * 0.22)
            ..lineTo(w * 0.35, h * 0.5)
            ..lineTo(w * 0.65, h * 0.78),
          stroke,
        );
      case _MediaIconKind.close:
        canvas.drawLine(
          Offset(w * 0.25, h * 0.25),
          Offset(w * 0.75, h * 0.75),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.75, h * 0.25),
          Offset(w * 0.25, h * 0.75),
          stroke,
        );
      case _MediaIconKind.musicNote:
        canvas.drawCircle(Offset(w * 0.36, h * 0.72), w * 0.12, fill);
        canvas.drawLine(
          Offset(w * 0.46, h * 0.72),
          Offset(w * 0.46, h * 0.24),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.46, h * 0.24),
          Offset(w * 0.72, h * 0.32),
          stroke,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _MediaFallbackIconPainter oldDelegate) {
    return oldDelegate.kind != kind || oldDelegate.color != color;
  }
}
